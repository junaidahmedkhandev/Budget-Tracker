import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/features/app_start/application/app_startup.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../helpers/map_auth_secret_store.dart';
import '../../helpers/map_key_store.dart';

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
  Future<void> capture(Object error, StackTrace? stackTrace) async =>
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
  }) => StartupServices(
    filesDirectory: filesDirectory ?? () async => files,
    keys: keys,
    authStore: MapAuthSecretStore(),
    crashBackend: () => crash,
    appInfo:
        appInfo ??
        () async => AppInfo(
          version: AppVersion.parse('1.0.0'),
          packageName: 'com.example.kitaab.test',
        ),
    openDatabase: openDatabase ?? openEncryptedDatabase,
    startFresh: startFresh ?? startFreshDatabase,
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
    expect(find.textContaining('Play Store'), findsOneWidget);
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
}
