import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/crash/error_handlers.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/design_system/font_licenses.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  registerFontLicenses();
  applyDefaultMemoryLimits();
  binding.addObserver(MemoryPressureObserver());

  final files = await getApplicationSupportDirectory();
  final keys = SecureKeyStore();
  final crashBackend = SentryCrashBackend(AppConfig.fromEnvironment());

  // Before the first frame, only: open the encrypted database, read the local
  // settings and the app's own version (PLAN §3.4). Everything else waits.
  try {
    await _launch(
      await openEncryptedDatabase(filesDirectory: files, keys: keys),
      crashBackend,
    );
  } on DatabaseUnavailable catch (error, stackTrace) {
    // The data can't be opened right now (ADR-0002). The crash setting is in
    // that database, so the default applies (on, ADR-0003); the report holds
    // only the error code. The app turns it off again if the setting says so.
    unawaited(_report(crashBackend, error, stackTrace));
    runApp(
      ProviderScope(
        child: DatabaseErrorApp(
          onRetry: () => _tryLaunch(
            () => openEncryptedDatabase(filesDirectory: files, keys: keys),
            crashBackend,
          ),
          onStartFresh: () => _tryLaunch(
            () => startFreshDatabase(filesDirectory: files, keys: keys),
            crashBackend,
          ),
        ),
      ),
    );
  }
}

Future<bool> _tryLaunch(
  Future<OpenedDatabase> Function() open,
  CrashBackend crashBackend,
) async {
  try {
    await _launch(await open(), crashBackend);
    return true;
  } on DatabaseUnavailable catch (error, stackTrace) {
    await _report(crashBackend, error, stackTrace);
    return false;
  } on FileSystemException catch (error, stackTrace) {
    await _report(crashBackend, error, stackTrace);
    return false;
  }
}

Future<void> _report(
  CrashBackend crashBackend,
  Object error,
  StackTrace stackTrace,
) async {
  await crashBackend.start();
  await crashBackend.capture(error, stackTrace);
}

/// Starts the app on an opened database.
Future<void> _launch(OpenedDatabase opened, CrashBackend crashBackend) async {
  final database = AppDatabase(opened.executor);
  final store = LocalSettingsStore(database);
  final movedAside = opened.movedAside;
  if (movedAside != null) {
    // Kept for the recovery choice that arrives in Phase 2 (ADR-0002).
    await store.write(
      SettingsKeys.unreadableDatabase,
      movedAside.uri.pathSegments.last,
    );
  }
  final settings = await store.readAll();
  final package = await PackageInfo.fromPlatform();

  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(database),
      initialSettingsProvider.overrideWithValue(settings),
      crashBackendProvider.overrideWithValue(crashBackend),
      appInfoProvider.overrideWithValue(
        AppInfo(
          version: AppVersion.parse(package.version),
          packageName: package.packageName,
        ),
      ),
    ],
  );
  runApp(
    UncontrolledProviderScope(container: container, child: const KitaabApp()),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_afterFirstFrame(container));
  });
}

/// The deferred startup work, in order (PLAN §3.4).
Future<void> _afterFirstFrame(ProviderContainer container) async {
  final crash = container.read(crashReportingProvider.notifier);
  // 1. Crash reporting, if it's on. Then the low-RAM limits (PLAN §3.4).
  await crash.start();
  try {
    await applyDeviceMemoryLimits();
  } on Object catch (error, stackTrace) {
    await crash.record(error, stackTrace);
  }
  // 2. Analytics (Phase 2). 3. Remote config: offline keeps the cached
  // forced-update decision; anything else unexpected is reported.
  try {
    await container.read(forcedUpdateProvider.notifier).refresh();
  } on DioException {
    // Offline or the server is unreachable: try again on the next start.
  } on Object catch (error, stackTrace) {
    await crash.record(error, stackTrace);
  }
}
