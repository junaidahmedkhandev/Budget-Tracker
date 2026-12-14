import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../helpers/map_key_store.dart';

/// The encrypted database (ADR-0002): SQLite3MultipleCiphers from the
/// `sqlite3` build hook, run here on Windows x64, and the key record that
/// keeps every key entry linked to its file.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory files;
  late MapKeyStore keys;

  setUp(() {
    files = Directory.systemTemp.createTempSync('kitaab_files');
    keys = MapKeyStore();
  });
  tearDown(() => files.deleteSync(recursive: true));

  Directory folder() => Directory('${files.path}/db');
  File databaseFile() => File('${folder().path}/$databaseFileName');
  DatabaseKeyRecord? record() => DatabaseKeyRecordFile(folder()).read();
  File inFolder(String name) => File('${folder().path}/$name');

  Future<AppDatabase> openApp() async {
    final opened = await openEncryptedDatabase(
      filesDirectory: files,
      keys: keys,
    );
    return AppDatabase(opened.executor);
  }

  Future<AppDatabase> startFresh({DatabaseStepHook? hook}) async {
    final opened = await startFreshDatabase(
      filesDirectory: files,
      keys: keys,
      debugAfterStep: hook,
    );
    return AppDatabase(opened.executor);
  }

  AppDatabase openWith(File file, DatabaseKey key) => AppDatabase(
    NativeDatabase(
      file,
      setup: (database) {
        unlockConnection(database, key);
        configureConnection(database);
      },
    ),
  );

  /// An install from before the key record: `db.key.v1` and `kitaab.db`
  /// holding [probe], and no record.
  Future<void> createLegacyInstall({String probe = 'old'}) async {
    final key = DatabaseKey.generate();
    keys.values[legacyDatabaseKeyName] = key.hex;
    folder().createSync(recursive: true);
    final database = openWith(databaseFile(), key);
    await LocalSettingsStore(database).write('probe', probe);
    await database.close();
  }

  /// The `probe` setting in [file], opened with the key stored in [entry].
  Future<String?> probeIn(File file, String entry) async {
    final key = DatabaseKey.tryParse(keys.values[entry])!;
    final database = openWith(file, key);
    try {
      return (await LocalSettingsStore(database).readAll())['probe'];
    } finally {
      await database.close();
    }
  }

  Matcher unavailable(DatabaseUnavailableReason reason, [String? detail]) =>
      throwsA(
        isA<DatabaseUnavailable>()
            .having((e) => e.reason, 'reason', reason)
            .having(
              (e) => e.detail,
              'detail',
              detail == null ? anything : equals(detail),
            ),
      );

  group('the bundled SQLite (ADR-0002 spike)', () {
    late Database db;
    setUp(() => db = sqlite3.openInMemory());
    tearDown(() => db.close());

    String scalar(String sql) => '${db.select(sql).first.values.first}';

    test('is SQLite3MultipleCiphers 2.6 or later on SQLite 3.43 or later', () {
      final sqlite = scalar('SELECT sqlite_version()')
          .split('.')
          .map(int.parse);
      final mc = scalar('SELECT sqlite3mc_version()');
      // ignore: avoid_print, the versions go into ADR-0002.
      print('SQLite ${sqlite.join('.')}, $mc');
      expect(
        sqlite.first * 1000 + sqlite.elementAt(1),
        greaterThanOrEqualTo(3043),
      );
      final mcVersion = RegExp(r'(\d+)\.(\d+)').firstMatch(mc)!;
      expect(
        int.parse(mcVersion[1]!) * 1000 + int.parse(mcVersion[2]!),
        greaterThanOrEqualTo(2006),
        reason: mc,
      );
    });

    test('has FTS5 and keeps temporary data in memory', () {
      final options = db
          .select('PRAGMA compile_options')
          .map((row) => row.values.first)
          .toList();
      expect(options, containsAll(['ENABLE_FTS5', 'TEMP_STORE=2']));
    });
  });

  group('encryption', () {
    test(
      'the file on disk is encrypted, and plaintext never appears in it',
      () async {
        const marker = 'PLAINTEXT-MARKER-rent-for-Ali';
        final database = await openApp();
        await LocalSettingsStore(database).write('probe', marker);
        await database.close();

        final bytes = databaseFile().readAsBytesSync();
        expect(
          ascii.decode(bytes.sublist(0, 15), allowInvalid: true),
          isNot('SQLite format 3'),
        );
        expect(latin1.decode(bytes).contains(marker), isFalse);
      },
    );

    test('opens again with its key, and the data is there', () async {
      var database = await openApp();
      await LocalSettingsStore(database).write('probe', 'kept');
      await database.close();

      database = await openApp();
      addTearDown(database.close);
      expect((await LocalSettingsStore(database).readAll())['probe'], 'kept');
    });

    test('no key, or the wrong key, cannot read it', () async {
      final database = await openApp();
      await LocalSettingsStore(database).write('probe', 'x');
      await database.close();

      final plain = sqlite3.open(databaseFile().path);
      addTearDown(plain.close);
      expect(
        () => plain.select('SELECT count(*) FROM sqlite_master'),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => unlockConnection(plain, DatabaseKey.generate()),
        throwsA(isA<SqliteException>()),
      );
    });

    test('an unencrypted database is refused', () {
      final path = '${files.path}/plain.db';
      sqlite3.open(path)
        ..execute('CREATE TABLE t (x)')
        ..close();
      final plain = sqlite3.open(path);
      addTearDown(plain.close);

      expect(
        () => unlockConnection(plain, DatabaseKey.generate()),
        throwsA(anyOf(isA<SqliteException>(), isA<DatabaseUnavailable>())),
      );
    });

    test('the encrypted database gets the current schema', () async {
      final database = await openApp();
      addTearDown(database.close);

      await database.validateDatabaseSchema();
    });
  });

  group('a new install', () {
    test('saves and reads back a new key entry, and records it, before the '
        'database exists', () async {
      final seen = <DatabaseStep, bool>{};
      final opened = await openEncryptedDatabase(
        filesDirectory: files,
        keys: keys,
        debugAfterStep: (step) => seen[step] = databaseFile().existsSync(),
      );
      final database = AppDatabase(opened.executor);
      addTearDown(database.close);
      await LocalSettingsStore(database).write('probe', 'x');

      expect(seen, {
        DatabaseStep.keyWritten: false,
        DatabaseStep.recordUpdated: false,
      });
      final current = record()!.currentKey;
      expect(current, startsWith('db.key.'));
      expect(current, isNot(legacyDatabaseKeyName));
      expect(DatabaseKey.tryParse(keys.values[current]), isNotNull);
      expect(keys.values.keys, [current]);
      expect(record()!.setAside, isEmpty);
      expect(databaseFile().existsSync(), isTrue);
    });

    test(
      'a key that cannot be saved leaves no database and no record',
      () async {
        keys.writeFailureCode = 'KeyStoreError';

        await expectLater(
          openEncryptedDatabase(filesDirectory: files, keys: keys),
          unavailable(
            DatabaseUnavailableReason.keyUnreadable,
            'write:KeyStoreError',
          ),
        );
        expect(databaseFile().existsSync(), isFalse);
        expect(record(), isNull);
      },
    );

    test('an unreadable key on a new install changes nothing', () async {
      keys.unreadable[legacyDatabaseKeyName] = 'Exception encountered';

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyUnreadable),
      );
      expect(keys.writes, 0);
      expect(databaseFile().existsSync(), isFalse);
      expect(record(), isNull);
    });
  });

  group('an install from before the key record', () {
    test('opens unchanged with db.key.v1: same data, no new key, no record '
        'written', () async {
      await createLegacyInstall();
      final key = keys.values[legacyDatabaseKeyName];

      final database = await openApp();
      addTearDown(database.close);

      expect((await LocalSettingsStore(database).readAll())['probe'], 'old');
      expect(keys.values, {legacyDatabaseKeyName: key});
      expect(keys.writes, 0);
      expect(record(), isNull);
    });

    test('files set aside by the old version are listed, with no key, when '
        'the record is first written', () async {
      await createLegacyInstall();
      inFolder('$databaseFileName.unreadable-20261201T101010')
          .writeAsBytesSync([1, 2, 3]);

      final database = await startFresh();
      addTearDown(database.close);

      final legacy = record()!.setAside.singleWhere(
        (entry) => entry.reason == SetAsideReason.legacy,
      );
      expect(legacy.file, '$databaseFileName.unreadable-20261201T101010');
      expect(legacy.key, isNull);
    });
  });

  group('opening with a key that is absent, unreadable, damaged or wrong', () {
    /// The folder and the stored keys exactly as they were.
    ({Map<String, List<int>> files, Map<String, String> keys, int writes})
    snapshot() => (
      files: {
        for (final file in folder().listSync().whereType<File>())
          file.uri.pathSegments.last: file.readAsBytesSync(),
      },
      keys: Map.of(keys.values),
      writes: keys.writes,
    );

    void expectUntouched(
      ({Map<String, List<int>> files, Map<String, String> keys, int writes})
      before,
    ) {
      final after = snapshot();
      expect(after.files, before.files, reason: 'the folder changed');
      expect(after.keys, before.keys, reason: 'the stored keys changed');
      expect(after.writes, before.writes, reason: 'a key was written');
    }

    test('an unreadable key throws and changes nothing', () async {
      await createLegacyInstall();
      final before = snapshot();
      keys.unreadable[legacyDatabaseKeyName] = 'Exception encountered';

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(
          DatabaseUnavailableReason.keyUnreadable,
          'Exception encountered',
        ),
      );
      expectUntouched(before);
    });

    test('a damaged key entry throws and changes nothing', () async {
      await createLegacyInstall();
      keys.values[legacyDatabaseKeyName] = 'not a key';
      final before = snapshot();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyDamaged),
      );
      expectUntouched(before);
    });

    test('a key that does not open the file is SQLITE_NOTADB and changes '
        'nothing', () async {
      await createLegacyInstall();
      keys.values[legacyDatabaseKeyName] = DatabaseKey.generate().hex;
      final before = snapshot();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyMismatch, 'sqlite:26'),
      );
      expectUntouched(before);
    });

    test('a retry after the storage recovers opens the same data', () async {
      await createLegacyInstall();
      keys.unreadable[legacyDatabaseKeyName] = 'Exception encountered';
      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        throwsA(isA<DatabaseUnavailable>()),
      );

      keys.unreadable.clear();
      final database = await openApp();
      addTearDown(database.close);

      expect((await LocalSettingsStore(database).readAll())['probe'], 'old');
    });

    test('only a truly absent key with an existing file counts as lost: the '
        'file is set aside, never deleted, and recorded', () async {
      await createLegacyInstall();
      final original = databaseFile().readAsBytesSync();
      keys.values.clear();

      final database = await openApp();
      addTearDown(database.close);

      expect(await LocalSettingsStore(database).readAll(), isEmpty);
      final aside = record()!.setAside.single;
      expect(aside.reason, SetAsideReason.keyAbsent);
      expect(aside.key, legacyDatabaseKeyName);
      expect(aside.file, startsWith('$databaseFileName.set-aside-'));
      expect(inFolder(aside.file).readAsBytesSync(), original);
      expect(record()!.currentKey, isNot(legacyDatabaseKeyName));
    });
  });

  group('open failures are classified by their SQLite result code', () {
    test('a database another connection holds locked is temporary, not a '
        'wrong key', () async {
      await createLegacyInstall();
      final holder = sqlite3.open(databaseFile().path);
      addTearDown(holder.close);
      unlockConnection(
        holder,
        DatabaseKey.tryParse(keys.values[legacyDatabaseKeyName])!,
      );
      holder
        ..execute('PRAGMA locking_mode = EXCLUSIVE')
        ..execute('BEGIN EXCLUSIVE');

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.temporary, 'sqlite:5'),
      );
      holder.execute('COMMIT');
    });

    test('a database path that cannot be opened is temporary', () async {
      keys.values[legacyDatabaseKeyName] = DatabaseKey.generate().hex;
      Directory(databaseFile().path).createSync(recursive: true);

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.temporary),
      );
      expect(Directory(databaseFile().path).existsSync(), isTrue);
    });

    test('an unencrypted file is damaged and is never opened', () async {
      keys.values[legacyDatabaseKeyName] = DatabaseKey.generate().hex;
      folder().createSync(recursive: true);
      sqlite3.open(databaseFile().path)
        ..execute('CREATE TABLE t (x)')
        ..close();
      final before = databaseFile().readAsBytesSync();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.fileDamaged, 'plaintext'),
      );
      expect(databaseFile().readAsBytesSync(), before);
    });

    for (final (code, reason) in [
      (SqlError.SQLITE_NOTADB, DatabaseUnavailableReason.keyMismatch),
      (SqlError.SQLITE_BUSY, DatabaseUnavailableReason.temporary),
      (SqlError.SQLITE_LOCKED, DatabaseUnavailableReason.temporary),
      (SqlError.SQLITE_IOERR, DatabaseUnavailableReason.temporary),
      (266, DatabaseUnavailableReason.temporary), // SQLITE_IOERR_READ
      (SqlError.SQLITE_CANTOPEN, DatabaseUnavailableReason.temporary),
      (SqlError.SQLITE_FULL, DatabaseUnavailableReason.diskFull),
      (SqlError.SQLITE_CORRUPT, DatabaseUnavailableReason.fileDamaged),
      (SqlError.SQLITE_ERROR, DatabaseUnavailableReason.unexpected),
    ]) {
      test('SQLite result $code is ${reason.name}, with no message', () {
        final failure = databaseFailureOf(
          SqliteException(
            extendedResultCode: code,
            message: 'secret-note',
            causingStatement: "PRAGMA key = 'raw:abc'",
          ),
        );

        expect(failure.reason, reason);
        expect(
          failure.code,
          'database_unavailable:${reason.name}:sqlite:$code',
        );
      });
    }

    // No space left: errno 28 (ENOSPC) on Android and Linux; ERROR_DISK_FULL
    // (112) and ERROR_HANDLE_DISK_FULL (39) on Windows, where tests run.
    for (final errno in [28, 112, 39]) {
      test('a file-system error with no space left ($errno) is diskFull', () {
        expect(
          databaseFailureOf(
            FileSystemException('secret', 'C:/x', OSError('full', errno)),
          ).code,
          'database_unavailable:diskFull:fs:$errno',
        );
      });
    }

    test('file system and key store errors keep only their codes', () {
      expect(
        databaseFailureOf(
          const FileSystemException('secret', 'C:/x', OSError('denied', 13)),
        ).code,
        'database_unavailable:temporary:fs:13',
      );
      expect(
        databaseFailureOf(const KeyStoreWriteFailed('KeyStoreError')).code,
        'database_unavailable:keyUnreadable:write:KeyStoreError',
      );
      expect(
        databaseFailureOf(StateError('secret')).code,
        'database_unavailable:unexpected:StateError',
      );
    });

    test('the error code carries the reason and the plugin code only', () {
      expect(
        const DatabaseUnavailable(
          DatabaseUnavailableReason.keyUnreadable,
          'Exception encountered',
        ).code,
        'database_unavailable:keyUnreadable:Exception encountered',
      );
      expect(
        const DatabaseUnavailable(DatabaseUnavailableReason.keyMismatch).code,
        'database_unavailable:keyMismatch',
      );
    });
  });

  group(
    'start fresh (chosen and confirmed by the user) never destroys a key',
    () {
      test('after an unreadable key, the old entry stays and is linked to the '
          'set-aside file, which it still opens', () async {
        await createLegacyInstall();
        final original = databaseFile().readAsBytesSync();
        final oldKey = keys.values[legacyDatabaseKeyName];
        keys.unreadable[legacyDatabaseKeyName] = 'Exception encountered';
        await expectLater(openApp(), throwsA(isA<DatabaseUnavailable>()));

        final database = await startFresh();
        addTearDown(database.close);

        expect(await LocalSettingsStore(database).readAll(), isEmpty);
        expect(keys.values[legacyDatabaseKeyName], oldKey);
        final aside = record()!.setAside.single;
        expect(aside.reason, SetAsideReason.startFresh);
        expect(aside.key, legacyDatabaseKeyName);
        expect(inFolder(aside.file).readAsBytesSync(), original);
        expect(record()!.currentKey, isNot(legacyDatabaseKeyName));

        // Phase 2's restore: once the storage recovers, the entry opens it.
        keys.unreadable.clear();
        expect(await probeIn(inFolder(aside.file), aside.key!), 'old');
      });

      test(
        'a second start fresh keeps both earlier databases and their keys',
        () async {
          await createLegacyInstall();
          final first = await startFresh();
          await LocalSettingsStore(first).write('probe', 'second');
          await first.close();
          final secondKey = record()!.currentKey;

          final third = await startFresh();
          addTearDown(third.close);

          final asides = record()!.setAside;
          expect(asides.map((entry) => entry.key), [
            legacyDatabaseKeyName,
            secondKey,
          ]);
          expect(
            await probeIn(inFolder(asides[0].file), asides[0].key!),
            'old',
          );
          expect(
            await probeIn(inFolder(asides[1].file), asides[1].key!),
            'second',
          );
          expect(keys.values, hasLength(3));
        },
      );

      // Since 2C a damaged record is rebuilt when a stored entry opens the
      // file (set_aside_data_test.dart), so here none does: the only key
      // entry is another database's.
      test('a damaged key record no stored key can replace is kept aside, '
          'and the database is set aside with no key', () async {
        await createLegacyInstall();
        final original = databaseFile().readAsBytesSync();
        keys.values[legacyDatabaseKeyName] = DatabaseKey.generate().hex;
        inFolder(databaseKeyRecordFileName).writeAsStringSync('{not json');

        await expectLater(
          openApp(),
          throwsA(
            isA<DatabaseUnavailable>()
                .having(
                  (e) => e.reason,
                  'reason',
                  DatabaseUnavailableReason.fileDamaged,
                )
                .having((e) => e.detail, 'detail', 'keyRecord'),
          ),
        );
        final database = await startFresh();
        addTearDown(database.close);

        final names = folder()
            .listSync()
            .map((entry) => entry.uri.pathSegments.last)
            .toList();
        expect(
          names.where(
            (name) => name.startsWith('$databaseKeyRecordFileName.damaged-'),
          ),
          hasLength(1),
        );
        final aside = record()!.setAside.single;
        expect(aside.key, isNull);
        expect(inFolder(aside.file).readAsBytesSync(), original);
        expect(keys.values[legacyDatabaseKeyName], isNotNull);
      });

      test('killed between any two steps, nothing is lost and the next start '
          'opens a database', () async {
        // Count the steps of an uninterrupted run first.
        await createLegacyInstall();
        inFolder('$databaseFileName-journal').createSync();
        var steps = 0;
        (await startFresh(hook: (_) => steps++)).close().ignore();
        expect(steps, greaterThanOrEqualTo(4));

        for (var killAt = 1; killAt <= steps; killAt++) {
          files
            ..deleteSync(recursive: true)
            ..createSync();
          keys = MapKeyStore();
          await createLegacyInstall();
          // An empty journal: never hot, but it has to move with the file.
          inFolder('$databaseFileName-journal').createSync();
          final original = databaseFile().readAsBytesSync();

          var seen = 0;
          await expectLater(
            startFresh(
              hook: (step) {
                if (++seen == killAt) {
                  throw _Killed(step);
                }
              },
            ),
            throwsA(anything),
            reason: 'killed at step $killAt',
          );

          final database = await openApp();
          final current = record()?.currentKey ?? legacyDatabaseKeyName;
          final data = await LocalSettingsStore(database).readAll();
          await database.close();

          if (current == legacyDatabaseKeyName) {
            expect(data['probe'], 'old', reason: 'killed at step $killAt');
          } else {
            expect(data, isEmpty, reason: 'killed at step $killAt');
            final aside = record()!.setAside.single;
            expect(aside.key, legacyDatabaseKeyName);
            expect(inFolder(aside.file).readAsBytesSync(), original);
            expect(inFolder('${aside.file}-journal').existsSync(), isTrue);
            expect(await probeIn(inFolder(aside.file), aside.key!), 'old');
          }
          expect(record()?.pending, isNull, reason: 'killed at step $killAt');
          expect(keys.values[legacyDatabaseKeyName], isNotNull);
        }
      });
    },
  );

  test('FTS5 contentless_delete=1: delete and full-row update change results '
      '(PLAN §8)', () async {
    final database = await openApp();
    addTearDown(database.close);
    await database.customStatement(
      'CREATE VIRTUAL TABLE transactions_fts USING fts5(note, payee, tags, '
      "category, account, content='', contentless_delete=1, "
      "tokenize='unicode61 remove_diacritics 2')",
    );
    Future<List<int>> search(String term) async => [
      for (final row
          in await database
              .customSelect(
                'SELECT rowid FROM transactions_fts '
                'WHERE transactions_fts MATCH ? '
                'ORDER BY rowid',
                variables: [Variable(term)],
              )
              .get())
        row.read<int>('rowid'),
    ];

    await database.customStatement(
      'INSERT INTO transactions_fts '
      '(rowid, note, payee, tags, category, account) '
      "VALUES (1, 'chai', 'dhaba', '', 'food', 'cash'), "
      "(2, 'petrol', 'pso', '', 'transport', 'card')",
    );
    expect(await search('chai'), [1]);

    await database.customStatement(
      "UPDATE transactions_fts SET note = 'samosa', payee = 'dhaba', "
      "tags = '', category = 'food', account = 'cash' WHERE rowid = 1",
    );
    expect(await search('chai'), isEmpty);
    expect(await search('samosa'), [1]);

    await database.customStatement(
      'DELETE FROM transactions_fts WHERE rowid = 2',
    );
    expect(await search('petrol'), isEmpty);
  });

  test(
    'a large sort on the encrypted database writes no temporary file',
    () async {
      final temp = Directory('${files.path}/sqlite-temp')..createSync();
      final previous = sqlite3.tempDirectory;
      sqlite3.tempDirectory = temp.path;
      addTearDown(() => sqlite3.tempDirectory = previous);

      final database = await openApp();
      addTearDown(database.close);
      await database.customStatement('CREATE TABLE big (k TEXT, v TEXT)');
      final random = Random(7);
      final filler = 'x' * 200;
      await database.batch((batch) {
        for (var i = 0; i < 40000; i++) {
          batch.customStatement('INSERT INTO big VALUES (?, ?)', [
            '${random.nextInt(1 << 30)}',
            'PLAINTEXT-ROW-$i-$filler',
          ]);
        }
      });

      // About 9 MB of rows sorted on an unindexed column, against a 2 MB page
      // cache: the sort can't happen inside the cache.
      final sorted = await database
          .customSelect('SELECT k, v FROM big ORDER BY k DESC LIMIT 5')
          .get();
      expect(sorted, hasLength(5));

      expect(temp.listSync(), isEmpty, reason: 'no temporary files');
      final names = databaseFile().parent
          .listSync()
          .map((f) => f.uri.pathSegments.last)
          .toSet();
      expect(
        names.difference({
          databaseFileName,
          '$databaseFileName-journal',
          databaseKeyRecordFileName,
        }),
        isEmpty,
        reason: 'nothing next to the database but its journal and key record',
      );
    },
  );

  test(
    'open time on this PC (the phone is measured at stop point 2)',
    () async {
      final database = await openApp();
      await LocalSettingsStore(database).write('probe', 'x');
      await database.close();

      final watch = Stopwatch()..start();
      final again = await openApp();
      await LocalSettingsStore(again).readAll();
      watch.stop();
      await again.close();

      // ignore: avoid_print, recorded in ADR-0002.
      print('open and first read: ${watch.elapsedMilliseconds} ms');
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    },
  );
}

/// Stands in for the process being killed after a step.
final class _Killed implements Exception {
  const new(this.step);

  final DatabaseStep step;
}
