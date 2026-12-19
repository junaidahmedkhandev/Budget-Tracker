import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/entitlements/entitlements.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/app_startup.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:kitaab/features/app_start/presentation/restore_from_account_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_analytics.dart';
import '../../helpers/map_auth_secret_store.dart';
import '../../helpers/map_key_store.dart';
import '../../helpers/test_app.dart';

/// Every failure before the first frame ends on a screen and in a crash
/// report that carries only a code (ADR-0002, ADR-0003): never an endless
/// splash.
class RecordingCrashBackend implements CrashBackend {
  final captured = <Object>[];

  @override
  bool get available => true;

  @override
  bool running = false;

  @override
  Future<void> start() async => running = true;

  @override
  Future<void> stop() async => running = false;

  @override
  Future<void> report(Object error, StackTrace? stackTrace) async =>
      captured.add(error);
}

/// Records whether the database was closed.
final class CloseWatcher extends QueryInterceptor {
  bool closed = false;

  @override
  Future<void> close(QueryExecutor inner) {
    closed = true;
    return inner.close();
  }
}

const secret = 'note: rent for Ali, Rs 5,000';

void main() {
  late Directory files;
  late MapKeyStore keys;
  late RecordingCrashBackend crash;

  setUp(() {
    files = Directory.systemTemp.createTempSync('kitaab_startup');
    keys = MapKeyStore();
    crash = RecordingCrashBackend();
  });
  tearDown(() => files.deleteSync(recursive: true));

  StartupServices services({
    Future<Directory> Function()? filesDirectory,
    Future<AppInfo> Function()? appInfo,
    DatabaseOpener? openDatabase,
    DatabaseOpener? startFresh,
    AppConfig? config,
    List<Override> overrides = const [],
    AuthSecretStore? authStore,
    FakeHttpAdapter? api,
  }) => StartupServices(
    filesDirectory: filesDirectory ?? () async => files,
    keys: keys,
    authStore: authStore ?? MapAuthSecretStore(),
    crashBackend: () => crash,
    appInfo:
        appInfo ??
        () async => AppInfo(
          version: AppVersion.parse('1.0.0'),
          packageName: 'com.example.kitaab.test',
        ),
    openDatabase: openDatabase ?? openEncryptedDatabase,
    startFresh: startFresh ?? startFreshDatabase,
    overrides: [
      appConfigProvider.overrideWithValue(config ?? testAppConfig),
      // The remote config, answered at once (no network in tests).
      apiClientProvider.overrideWithValue(
        Dio()
          ..httpClientAdapter =
              api ??
              FakeHttpAdapter((_) => FakeHttpAdapter.json(remoteConfigJson())),
      ),
      ...overrides,
    ],
  );

  final retry = find.byKey(const Key('databaseError.retry'));
  final startFreshButton = find.byKey(const Key('databaseError.startFresh'));

  /// The single report so far: an [ErrorWithCode] whose text holds nothing
  /// but its code.
  String reportedCode() {
    final error = crash.captured.single;
    expect(error, isA<ErrorWithCode>());
    expect('$error', isNot(contains('rent')));
    return (error as ErrorWithCode).code;
  }

  Future<void> start(WidgetTester tester, StartupServices services) async {
    await tester.runAsync<void>(() => startApp(services));
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  testWidgets('a key that cannot be saved on the first run shows the error '
      'screen and creates no database', (tester) async {
    keys.writeFailureCode = 'KeyStoreError';

    await start(tester, services());

    expect(find.byType(DatabaseErrorScreen), findsOneWidget);
    expect(find.text("Your data can't be opened right now"), findsOneWidget);
    expect(
      reportedCode(),
      'database_unavailable:keyUnreadable:write:KeyStoreError',
    );
    expect(File('${files.path}/db/kitaab.db').existsSync(), isFalse);
  });

  testWidgets('a file-system error while setting the data aside shows the '
      'temporary screen', (tester) async {
    await start(
      tester,
      services(
        openDatabase: ({required filesDirectory, required keys}) async =>
            throw const FileSystemException(
              secret,
              'C:/data/kitaab.db',
              OSError(secret, 13),
            ),
      ),
    );

    expect(find.byType(DatabaseErrorScreen), findsOneWidget);
    expect(find.textContaining('restart the phone'), findsOneWidget);
    expect(reportedCode(), 'database_unavailable:temporary:fs:13');
  });

  testWidgets('a full disk says to free up space, and never offers start '
      'fresh, which needs space too', (tester) async {
    await start(
      tester,
      services(
        openDatabase: ({required filesDirectory, required keys}) async =>
            throw const FileSystemException(
              secret,
              'C:/data/kitaab.db',
              OSError(secret, 28),
            ),
      ),
    );

    expect(find.textContaining('Free up some space'), findsOneWidget);
    expect(reportedCode(), 'database_unavailable:diskFull:fs:28');
    for (var i = 0; i < 5; i++) {
      await tapAndSettle(tester, retry);
    }
    expect(startFreshButton, findsNothing);
  });

  testWidgets('an SQLite error from the background isolate while reading the '
      'settings shows the screen, and the database is closed', (tester) async {
    final watcher = CloseWatcher();
    await start(
      tester,
      services(
        openDatabase: ({required filesDirectory, required keys}) async =>
            OpenedDatabase(
              executor: NativeDatabase.createInBackground(
                File('${files.path}/broken.db'),
                setup: (_) => throw SqliteException(
                  extendedResultCode: 266, // SQLITE_IOERR_READ
                  message: secret,
                ),
              ).interceptWith(watcher),
            ),
      ),
    );

    expect(find.byType(DatabaseErrorScreen), findsOneWidget);
    expect(reportedCode(), 'database_unavailable:temporary:sqlite:266');
    expect(watcher.closed, isTrue);
  });

  testWidgets('an unexpected error on Retry keeps the screen, is reported by '
      'type, says to update the app, and never offers start fresh', (
    tester,
  ) async {
    var calls = 0;
    await start(
      tester,
      services(
        openDatabase: ({required filesDirectory, required keys}) async {
          if (calls++ == 0) {
            throw const DatabaseUnavailable(
              DatabaseUnavailableReason.keyUnreadable,
              'Exception encountered',
            );
          }
          throw StateError(secret);
        },
      ),
    );
    expect(startFreshButton, findsNothing);

    await tapAndSettle(tester, retry);

    expect(find.byType(DatabaseErrorScreen), findsOneWidget);
    expect(find.text("Still can't open it."), findsOneWidget);
    expect(crash.captured, hasLength(2));
    expect(
      (crash.captured.last as ErrorWithCode).code,
      'database_unavailable:unexpected:StateError',
    );
    expect(find.textContaining('from Google Play'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tapAndSettle(tester, retry);
    }
    expect(startFreshButton, findsNothing);
  });

  testWidgets('no files folder is an app start failure: Retry only, never '
      'start fresh', (tester) async {
    await start(
      tester,
      services(
        filesDirectory: () async =>
            throw PlatformException(code: 'channel-error', message: secret),
      ),
    );

    expect(find.text("The app couldn't start"), findsOneWidget);
    expect(reportedCode(), 'startup_failed:files:platform:channel-error');
    for (var i = 0; i < 5; i++) {
      await tapAndSettle(tester, retry);
    }
    expect(startFreshButton, findsNothing);
    expect(crash.captured, hasLength(6));
  });

  testWidgets('an invalid app version is an app start failure, and the '
      'opened database is closed', (tester) async {
    final watcher = CloseWatcher();
    await start(
      tester,
      services(
        openDatabase: ({required filesDirectory, required keys}) async =>
            OpenedDatabase(
              executor: NativeDatabase.memory().interceptWith(watcher),
            ),
        appInfo: () async =>
            AppInfo(version: AppVersion.parse('1.2'), packageName: 'x'),
      ),
    );

    expect(find.text("The app couldn't start"), findsOneWidget);
    expect(reportedCode(), 'startup_failed:appInfo:format');
    expect(watcher.closed, isTrue);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('a crash backend that cannot be built still ends on the '
      'screen', (tester) async {
    await tester.runAsync<void>(
      () => startApp(
        StartupServices(
          filesDirectory: () async => files,
          keys: keys,
          authStore: MapAuthSecretStore(),
          crashBackend: () => throw StateError(secret),
          appInfo: () async =>
              AppInfo(version: AppVersion.parse('1.0.0'), packageName: 'x'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("The app couldn't start"), findsOneWidget);
  });

  test('a reported failure keeps only its code through the crash '
      'scrubber', () {
    final failure = StartupFailure.of(
      const FileSystemException(secret, 'C:/x', OSError(secret, 28)),
      StartupStage.database,
    );
    final event = SentryEvent(
      exceptions: [
        SentryException(
          type: 'StartupFailure',
          value: '$failure',
          throwable: failure,
        ),
      ],
    );

    final scrubbed = scrubEvent(event, Hint());

    expect(
      scrubbed.exceptions!.single.value,
      'database_unavailable:diskFull:fs:28',
    );
  });

  test('when start fresh is offered, by reason', () {
    StartupFailure database(DatabaseUnavailableReason reason) =>
        StartupFailure.of(DatabaseUnavailable(reason), StartupStage.database);

    expect(
      {
        for (final reason in DatabaseUnavailableReason.values)
          reason: database(reason).startFreshAfterFailedRetries,
      },
      {
        DatabaseUnavailableReason.keyUnreadable: 2,
        DatabaseUnavailableReason.keyDamaged: 2,
        DatabaseUnavailableReason.keyMismatch: 2,
        DatabaseUnavailableReason.temporary: 3,
        DatabaseUnavailableReason.diskFull: null,
        DatabaseUnavailableReason.fileDamaged: 0,
        DatabaseUnavailableReason.unexpected: null,
      },
    );
    expect(
      StartupFailure.of(
        const FormatException(secret),
        StartupStage.appInfo,
      ).startFreshAfterFailedRetries,
      isNull,
    );
  });

  group('recovery (2C)', () {
    /// Lets real file and database work run between frames until [done]. No
    /// settling: the app's first screens may show a spinner.
    Future<void> settle(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(done(), isTrue);
    }

    /// A database on disk with the app language saved as schema 1 saved it
    /// (startup moves it into `user_settings`).
    Future<void> makeDatabase(WidgetTester tester, String language) async {
      await tester.runAsync(() async {
        final opened = await openEncryptedDatabase(
          filesDirectory: files,
          keys: keys,
        );
        final database = AppDatabase(opened.executor);
        await LocalSettingsStore(database)
            .write(SettingsKeys.legacyLanguage, language);
        await database.close();
      });
    }

    /// Sets the database aside and leaves a new one with [language].
    Future<void> startFreshWith(WidgetTester tester, String language) async {
      await tester.runAsync(() async {
        final opened = await startFreshDatabase(
          filesDirectory: files,
          keys: keys,
        );
        final database = AppDatabase(opened.executor);
        await LocalSettingsStore(database)
            .write(SettingsKeys.legacyLanguage, language);
        await database.close();
      });
    }

    TextDirection direction(WidgetTester tester) =>
        Directionality.of(tester.element(find.byType(Scaffold).first));

    /// Stops the running app and closes its database, so the folder can go.
    Future<void> stopApp(WidgetTester tester) async {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(KitaabApp)),
      );
      final database = container.read(appDatabaseProvider);
      // The work after the first frame (the remote config) finishes first.
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(database.close);
    }

    StartupServices failingOpen() => services(
      openDatabase: ({required filesDirectory, required keys}) async =>
          throw const DatabaseUnavailable(
            DatabaseUnavailableReason.keyMismatch,
          ),
    );

    testWidgets('Set aside and sign in sets the data aside, and the app opens '
        'where it offers Sign in', (tester) async {
      await makeDatabase(tester, 'en');
      await start(tester, failingOpen());

      await tapAndSettle(
        tester,
        find.byKey(const Key('databaseError.signInToRestore')),
      );
      await tester.tap(
        find.byKey(const Key('databaseError.confirmSignInToRestore')),
      );
      await settle(
        tester,
        () => find.byType(RestoreFromAccountScreen).evaluate().isNotEmpty,
      );

      final setAside = await tester.runAsync(
        () => listSetAsideDatabases(filesDirectory: files),
      );
      expect(setAside!.single.reason, SetAsideReason.startFresh);
      expect(setAside.single.hasKey, isTrue);
      await stopApp(tester);
    });

    testWidgets('a set-aside file restored from the error screen becomes the '
        'data, and the app starts on it', (tester) async {
      await makeDatabase(tester, 'ur');
      await startFreshWith(tester, 'en');
      await start(tester, failingOpen());

      final setAsideButton = find.byKey(const Key('databaseError.setAside'));
      await settle(tester, () => setAsideButton.evaluate().isNotEmpty);
      await tester.tap(setAsideButton);
      await settle(
        tester,
        () => find.byKey(const Key('setAside.0')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      await tapAndSettle(tester, find.byKey(const Key('setAside.0.restore')));
      await tester.tap(find.byKey(const Key('setAside.confirmRestore')));
      await settle(tester, () => find.byType(KitaabApp).evaluate().isNotEmpty);

      // The restored data's own setting: Urdu.
      expect(direction(tester), TextDirection.rtl);
      final setAside = await tester.runAsync(
        () => listSetAsideDatabases(filesDirectory: files),
      );
      expect(setAside!.single.reason, SetAsideReason.replaced);
      await stopApp(tester);
    });

    testWidgets('a restore from the running app closes its database, then '
        'starts again on the restored data, even while the work after its '
        'first frame still runs', (tester) async {
      await makeDatabase(tester, 'ur');
      await startFreshWith(tester, 'en');
      await start(tester, services());
      expect(direction(tester), TextDirection.ltr);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(KitaabApp)),
      );
      final data = container.read(setAsideDataProvider);
      final files = (await tester.runAsync(data.list))!;
      RestoreOutcome? outcome;
      await tester.runAsync(() async {
        unawaited(data.restore(files.single.file).then((o) => outcome = o));
      });
      await settle(tester, () => outcome != null);

      expect(outcome, isA<RestoreStarted>());
      expect(find.byType(KitaabApp), findsOneWidget);
      expect(direction(tester), TextDirection.rtl);
      await stopApp(tester);
    });

    testWidgets('a restore whose file is gone is refused, and nothing '
        'restarts', (tester) async {
      await makeDatabase(tester, 'ur');
      await startFreshWith(tester, 'en');
      await start(tester, services());
      final data = ProviderScope.containerOf(
        tester.element(find.byType(KitaabApp)),
      ).read(setAsideDataProvider);

      final outcome = await tester.runAsync(
        () => data.restore('kitaab.db.set-aside-missing'),
      );

      expect(
        outcome,
        isA<RestoreRefused>().having(
          (refused) => refused.problem,
          'problem',
          SetAsideRestoreProblem.gone,
        ),
      );
      expect(find.byType(KitaabApp), findsOneWidget);
      expect(direction(tester), TextDirection.ltr);
      await stopApp(tester);
    });

    // Entitlements, step 5 (PLAN §19 Phase 2 item 8): a signed-in start
    // fetches them after the remote config; a guest's fetches nothing.
    for (final signedIn in [true, false]) {
      testWidgets('entitlements at startup, signed in: $signedIn', (
        tester,
      ) async {
        final store = MapAuthSecretStore();
        if (signedIn) {
          store.values[AuthSession.sessionKey] = storedSession();
        }
        final api = FakeHttpAdapter(
          (request) => request.path == '/v1/entitlements'
              ? FakeHttpAdapter.json({
                  'plan': 'plus',
                  'features': <String, Object?>{},
                  'quotas': <String, Object?>{},
                })
              : FakeHttpAdapter.json(remoteConfigJson()),
        );
        await start(tester, services(authStore: store, api: api));
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KitaabApp)),
        );
        final plan = signedIn ? 'plus' : 'free';
        // The deferred work runs in the app's zone; its timers need fake time
        // to pass as well as real time.
        for (
          var i = 0;
          i < 100 &&
              (api.requests.length < (signedIn ? 2 : 1) ||
                  container.read(entitlementsProvider).plan != plan);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        final result = container.read(entitlementsProvider).plan;
        await stopApp(tester);

        expect([
          for (final request in api.requests) request.path,
        ], signedIn ? ['/v1/config', '/v1/entitlements'] : ['/v1/config']);
        expect(result, plan);
      });
    }

    // Analytics, step 3 after the first frame (PLAN §3.4, 2D push 4): with
    // the consent saved, it starts after the session and sends the cold
    // start; without it, nothing is built.
    for (final consented in [true, false]) {
      testWidgets('analytics at startup, consent saved: $consented', (
        tester,
      ) async {
        await tester.runAsync(() async {
          final opened = await openEncryptedDatabase(
            filesDirectory: files,
            keys: keys,
          );
          final database = AppDatabase(opened.executor);
          await LocalSettingsStore(database)
              .write(SettingsKeys.analytics, '$consented');
          await database.close();
        });
        final spy = TransportFactorySpy(FakeAnalyticsTransport());
        await start(
          tester,
          services(
            config: analyticsTestConfig,
            overrides: analyticsOverrides(spy),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KitaabApp)),
        );
        final analytics = container.read(analyticsProvider);

        if (consented) {
          // Flushed in the app's zone, which also finishes the startup
          // work still holding the database.
          var flushed = false;
          await settle(tester, () => analytics.isRunning);
          unawaited(analytics.flush().then((_) => flushed = true));
          await settle(tester, () => flushed);
          final opened = spy.transport.named('app_opened').single;
          expect(opened.properties['cold_start'], true);
          expect(spy.keys, [testPosthogKey]);
        } else {
          await stopApp(tester);
          expect(spy.keys, isEmpty);
          expect(analytics.isRunning, isFalse);
          return;
        }
        analytics.dispose();
        await stopApp(tester);
      });
    }
  });
}
