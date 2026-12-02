import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/crash/error_handlers.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  applyDefaultMemoryLimits();
  binding.addObserver(MemoryPressureObserver());

  // Before the first frame, only: open the database, read the local settings
  // and the app's own version (PLAN §3.4). Everything else waits.
  final database = AppDatabase(openAppDatabase());
  final settings = await LocalSettingsStore(database).readAll();
  final package = await PackageInfo.fromPlatform();

  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(database),
      initialSettingsProvider.overrideWithValue(settings),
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
