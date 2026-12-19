import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' as widgets show runApp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/analytics/analytics_providers.dart';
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
import 'package:kitaab/core/entitlements/entitlements.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:kitaab/core/settings/local_data.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:kitaab/features/app_start/presentation/restarting_app.dart';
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
    @visibleForTesting this.overrides = const [],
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

  /// Added last to the running app's providers: tests give it the build
  /// configuration, which the app otherwise reads from `--dart-define`.
  final List<Override> overrides;
}

Future<AppInfo> _packageAppInfo() async {
  final package = await PackageInfo.fromPlatform();
  return AppInfo(
    version: AppVersion.parse(package.version),
    packageName: package.packageName,
  );
}

/// Starts the app (PLAN §3.4). Before the first frame it only opens the
/// encrypted database, prepares and reads the local data (`LocalData`) and
/// reads the app's own version.
/// Any failure on the way ends on the error screen (Try again, start fresh
/// as ADR-0002 says, the set-aside data and "Set aside and sign in", 2C) and in
/// a crash report with a code only: never an endless splash screen.
Future<void> startApp(StartupServices services) async {
  await _Startup(services).run(services.openDatabase);
}

/// The set-aside data on this phone ([SetAsideData]). A restore runs the
/// startup again on the restored data through [restartOn].
final class DeviceSetAsideData implements SetAsideData {
  const new({
    required this.filesDirectory,
    required this.keys,
    required this.restartOn,
  });

  final Future<Directory> Function() filesDirectory;
  final KeyStore keys;

  /// Starts the app again with the opener: null once it runs, or why it
  /// couldn't.
  final Future<StartupFailure?> Function(DatabaseOpener open) restartOn;

  @override
  Future<List<SetAsideFile>> list() async =>
      await listSetAsideDatabases(filesDirectory: await filesDirectory());

  @override
  Future<void> delete(String file) async {
    await deleteSetAsideDatabase(
      filesDirectory: await filesDirectory(),
      keys: keys,
      file: file,
    );
  }

  @override
  Future<RestoreOutcome> restore(String file) async {
    final problem = await checkSetAsideRestorable(
      filesDirectory: await filesDirectory(),
      keys: keys,
      file: file,
    );
    if (problem != null) {
      return RestoreRefused(problem);
    }
    final failure = await restartOn(
      ({required filesDirectory, required keys}) => restoreSetAsideDatabase(
        filesDirectory: filesDirectory,
        keys: keys,
        file: file,
      ),
    );
    return failure == null ? const RestoreStarted() : RestoreFailed(failure);
  }
}

final class _Startup {
  new(this.services);

  final StartupServices services;
  CrashBackend? _crash;

  /// The running app's container and database, for a restart.
  ({ProviderContainer container, AppDatabase database})? _running;

  /// Runs the startup with [open], and shows the error screen if it fails.
  Future<StartupFailure?> run(DatabaseOpener open) async {
    final failure = await attempt(open);
    if (failure != null) {
      _showError(failure);
    }
    return failure;
  }

  void _showError(StartupFailure failure) {
    services.runApp(
      ProviderScope(
        child: DatabaseErrorApp(
          failure: failure,
          onRetry: () => attempt(services.openDatabase),
          onStartFresh: () => attempt(services.startFresh),
          onSignInToRestore: () => attempt(
            services.startFresh,
            launchLocation: Routes.restoreFromAccount,
          ),
          setAside: _setAsideData(restartOn: attempt),
        ),
      ),
    );
  }

  SetAsideData _setAsideData({
    required Future<StartupFailure?> Function(DatabaseOpener open) restartOn,
  }) => DeviceSetAsideData(
    filesDirectory: services.filesDirectory,
    keys: services.keys,
    restartOn: restartOn,
  );

  /// Stops the running app and closes its database, then runs the startup
  /// again with [open] (a restore from Settings): the app restarts on the
  /// result, or the error screen shows why it couldn't.
  Future<StartupFailure?> restart(DatabaseOpener open) async {
    final running = _running;
    _running = null;
    services.runApp(const RestartingApp());
    await WidgetsBinding.instance.endOfFrame;
    running?.container.dispose();
    await _close(running?.database);
    return await run(open);
  }

  /// One run of the startup sequence. Returns null once the app runs, or
  /// why it couldn't start. The app opens at [launchLocation].
  Future<StartupFailure?> attempt(
    DatabaseOpener open, {
    String launchLocation = Routes.home,
  }) async {
    var stage = StartupStage.config;
    AppDatabase? database;
    try {
      final crash = _crash ??= services.crashBackend();
      stage = StartupStage.files;
      final files = await services.filesDirectory();
      stage = StartupStage.database;
      final opened = await open(filesDirectory: files, keys: services.keys);
      database = AppDatabase(opened.executor);
      final local = await LocalData(database).prepare();
      stage = StartupStage.appInfo;
      final info = await services.appInfo();
      _launch(database, local, info, crash, launchLocation);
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
      await crash.report(failure, stackTrace);
    } on Object {
      // Nothing more can be done; the screen still shows.
    }
  }

  void _launch(
    AppDatabase database,
    LocalDataSnapshot local,
    AppInfo info,
    CrashBackend crash,
    String launchLocation,
  ) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        setAsideDataProvider.overrideWithValue(
          _setAsideData(restartOn: restart),
        ),
        launchLocationProvider.overrideWithValue(launchLocation),
        initialSettingsProvider.overrideWithValue(local.settings),
        initialUserSettingsProvider.overrideWithValue(local.userSettings),
        crashBackendProvider.overrideWithValue(crash),
        appInfoProvider.overrideWithValue(info),
        authSecretStoreProvider.overrideWithValue(services.authStore),
        ...services.overrides,
      ],
    );
    _running = (container: container, database: database);
    services.runApp(
      UncontrolledProviderScope(container: container, child: const KitaabApp()),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        _afterFirstFrame(
          container,
          isCurrent: () => identical(_running?.container, container),
        ),
      );
    });
  }
}

/// The deferred startup work, in order (PLAN §3.4). A restore can replace
/// the app while this runs ([isCurrent] turns false once [container] is
/// disposed and its database closed): the remaining steps are skipped, and
/// an error that the shutdown caused is not reported.
Future<void> _afterFirstFrame(
  ProviderContainer container, {
  required bool Function() isCurrent,
}) async {
  final crash = container.read(crashReportingProvider.notifier);
  Future<void> report(Object error, StackTrace stackTrace) async {
    if (isCurrent()) {
      await crash.record(error, stackTrace);
    }
  }

  // 1. Crash reporting, if it's on. Then the low-RAM limits (PLAN §3.4).
  await crash.start();
  try {
    await applyDeviceMemoryLimits();
  } on Object catch (error, stackTrace) {
    await report(error, stackTrace);
  }
  if (!isCurrent()) {
    return;
  }
  // 2. The sign-in session: the device ID and the stored session from secure
  // storage (never throws; a failure is reported and counts as signed out).
  await container.read(authSessionProvider).load();
  if (!isCurrent()) {
    return;
  }
  // 3. Analytics, only with consent (PLAN §14.1): `app_opened` is the cold
  // start. Without it, an install ID left by an unfinished opt-out is deleted.
  try {
    await container
        .read(analyticsProvider)
        .launch(consented: container.read(analyticsConsentProvider));
  } on Object catch (error, stackTrace) {
    await report(error, stackTrace);
  }
  if (!isCurrent()) {
    return;
  }
  // 4. Remote config: offline keeps the cached forced-update decision;
  // anything else unexpected is reported.
  try {
    await container.read(forcedUpdateProvider.notifier).refresh();
  } on DioException {
    // Offline or the server is unreachable: try again on the next start.
  } on Object catch (error, stackTrace) {
    await report(error, stackTrace);
  }
  if (!isCurrent()) {
    return;
  }
  // 5. Entitlements (PLAN §19 Phase 2 item 8): built here, so a signed-in
  // start fetches them after the config; it also follows every sign-in and
  // sign-out from now on. A guest has the free plan and fetches nothing.
  container.read(entitlementsProvider);
}
