import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' as widgets show runApp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// Opens the database: `openEncryptedDatabase`, or `startFreshDatabase`
/// after the user confirmed it.
typedef DatabaseOpener = Future<OpenedDatabase> Function({
  required Directory filesDirectory,
  required KeyStore keys,
});

/// What the startup sequence uses, so tests can make each part fail.
final class StartupServices {
  const new({
    required this.filesDirectory,
    required this.keys,
    required this.authStore,
    required this.crashBackend,
    required this.appInfo,
    this.openDatabase = openEncryptedDatabase,
    this.startFresh = startFreshDatabase,
    this.runApp = widgets.runApp,
  });

  /// The app's real services.
  factory production() => StartupServices(
    filesDirectory: getApplicationSupportDirectory,
    keys: SecureKeyStore(),
    authStore: SecureAuthSecretStore(),
    crashBackend: () => SentryCrashBackend(AppConfig.fromEnvironment()),
    appInfo: _packageAppInfo,
  );

  final Future<Directory> Function() filesDirectory;
  final KeyStore keys;

  /// The sign-in secrets (device ID, session), kept apart from the keys.
  final AuthSecretStore authStore;

  /// Builds the crash backend; it reads the build's configuration.
  final CrashBackend Function() crashBackend;
  final Future<AppInfo> Function() appInfo;
  final DatabaseOpener openDatabase;
  final DatabaseOpener startFresh;
  final void Function(Widget app) runApp;
}

Future<AppInfo> _packageAppInfo() async {
  final package = await PackageInfo.fromPlatform();
  return AppInfo(
    version: AppVersion.parse(package.version),
    packageName: package.packageName,
  );
}

/// Starts the app (PLAN §3.4). Before the first frame it only opens the
/// encrypted database, reads the local settings and the app's own version.
/// Any failure on the way ends on the error screen (Try again, and start
/// fresh as ADR-0002 says) and in a crash report with a code only: never an
/// endless splash screen.
Future<void> startApp(StartupServices services) async {
  final startup = _Startup(services);
  final failure = await startup.attempt(services.openDatabase);
  if (failure == null) {
    return;
  }
  services.runApp(
    ProviderScope(
      child: DatabaseErrorApp(
        failure: failure,
        onRetry: () => startup.attempt(services.openDatabase),
        onStartFresh: () => startup.attempt(services.startFresh),
      ),
    ),
  );
}

final class _Startup {
  new(this.services);

  final StartupServices services;
  CrashBackend? _crash;

  /// One run of the startup sequence. Returns null once the app runs, or
  /// why it couldn't start.
  Future<StartupFailure?> attempt(DatabaseOpener open) async {
    var stage = StartupStage.config;
    AppDatabase? database;
    try {
      final crash = _crash ??= services.crashBackend();
      stage = StartupStage.files;
      final files = await services.filesDirectory();
      stage = StartupStage.database;
      final opened = await open(filesDirectory: files, keys: services.keys);
      database = AppDatabase(opened.executor);
      final settings = await LocalSettingsStore(database).readAll();
      stage = StartupStage.appInfo;
      final info = await services.appInfo();
      _launch(database, settings, info, crash);
      return null;
    } on Object catch (error, stackTrace) {
      final failure = StartupFailure.of(error, stage);
      // Closed, so Try again and start fresh can open or move the file.
      await _close(database);
      await _report(failure, stackTrace);
      return failure;
    }
  }

  static Future<void> _close(AppDatabase? database) async {
    try {
      await database?.close();
    } on Object {
      // Already failing: the report carries the cause.
    }
  }

  /// The crash setting lives in the database that may not open, so the
  /// default applies (on, ADR-0003); the app turns reporting off again once
  /// it can read the setting. Reporting never stops the error screen.
  Future<void> _report(StartupFailure failure, StackTrace stackTrace) async {
    final crash = _crash;
    if (crash == null) {
      return;
    }
    try {
      await crash.start();
      await crash.capture(failure, stackTrace);
    } on Object {
      // Nothing more can be done; the screen still shows.
    }
  }

  void _launch(
    AppDatabase database,
    Map<String, String> settings,
    AppInfo info,
    CrashBackend crash,
  ) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        initialSettingsProvider.overrideWithValue(settings),
        crashBackendProvider.overrideWithValue(crash),
        appInfoProvider.overrideWithValue(info),
        authSecretStoreProvider.overrideWithValue(services.authStore),
      ],
    );
    services.runApp(
      UncontrolledProviderScope(container: container, child: const KitaabApp()),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_afterFirstFrame(container));
    });
  }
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
  // 2. The sign-in session: the device ID and the stored session from secure
  // storage (never throws; a failure is reported and counts as signed out).
  await container.read(authSessionProvider).load();
  // 3. Analytics (2D). 4. Remote config: offline keeps the cached
  // forced-update decision; anything else unexpected is reported.
  try {
    await container.read(forcedUpdateProvider.notifier).refresh();
  } on DioException {
    // Offline or the server is unreachable: try again on the next start.
  } on Object catch (error, stackTrace) {
    await crash.record(error, stackTrace);
  }
}
