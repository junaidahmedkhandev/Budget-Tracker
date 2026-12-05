import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:sqlite3/sqlite3.dart';

/// ADR-0002 Phase 1 spike, the host part: SQLite3MultipleCiphers from the
/// `sqlite3` build hook, run here on Windows x64. The phone part (open time,
/// 16 KB alignment, APK size, the Android build's compile options) runs at
/// stop point 2.
class MapKeyStore implements KeyStore {
  final values = <String, String>{};

  /// When set, every read reports the secret as unreadable with this code.
  String? unreadableCode;
  int writes = 0;

  @override
  Future<StoredSecret> read(String name) async {
    if (unreadableCode case final code?) {
      return SecretUnreadable(code);
    }
    final value = values[name];
    return value == null ? const SecretAbsent() : SecretPresent(value);
  }

  @override
  Future<void> write(String name, String value) async {
    writes++;
    values[name] = value;
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory files;
  late MapKeyStore keys;

  setUp(() {
    files = Directory.systemTemp.createTempSync('kitaab_files');
    keys = MapKeyStore();
  });
  tearDown(() => files.deleteSync(recursive: true));

  File databaseFile() => File('${files.path}/db/$databaseFileName');

  Future<AppDatabase> openApp() async {
    final opened = await openEncryptedDatabase(
      filesDirectory: files,
      keys: keys,
    );
    return AppDatabase(opened.executor);
  }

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
      'a new install creates and saves the key before the database',
      () async {
        final database = await openApp();
        addTearDown(database.close);
        await LocalSettingsStore(database).write('probe', 'x');

        expect(DatabaseKey.tryParse(keys.values[databaseKeyName]), isNotNull);
        expect(databaseFile().existsSync(), isTrue);
      },
    );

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
        throwsA(anyOf(isA<SqliteException>(), isA<StateError>())),
      );
    });

    test('the encrypted database gets the current schema', () async {
      final database = await openApp();
      addTearDown(database.close);

      await database.validateDatabaseSchema();
    });
  });

  group('opening with a key that is absent, unreadable, damaged or wrong', () {
    Future<void> createWithData() async {
      final database = await openApp();
      await LocalSettingsStore(database).write('probe', 'old');
      await database.close();
    }

    /// The database file and the stored key exactly as they were.
    ({List<int> bytes, String? key, int writes}) snapshot() => (
      bytes: databaseFile().readAsBytesSync(),
      key: keys.values[databaseKeyName],
      writes: keys.writes,
    );

    void expectUntouched(({List<int> bytes, String? key, int writes}) before) {
      final after = snapshot();
      expect(after.bytes, before.bytes, reason: 'the database file changed');
      expect(after.key, before.key, reason: 'the stored key changed');
      expect(after.writes, before.writes, reason: 'a key was written');
      expect(
        databaseFile().parent.listSync().where(
          (f) => f.path.contains('unreadable'),
        ),
        isEmpty,
        reason: 'something was moved aside',
      );
    }

    Matcher unavailable(DatabaseUnavailableReason reason) => throwsA(
      isA<DatabaseUnavailable>().having((e) => e.reason, 'reason', reason),
    );

    test('an unreadable key throws and changes nothing', () async {
      await createWithData();
      final before = snapshot();
      keys.unreadableCode = 'Exception encountered';

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyUnreadable),
      );
      expectUntouched(before);
    });

    test('an unreadable key on a new install also changes nothing', () async {
      keys.unreadableCode = 'Exception encountered';

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyUnreadable),
      );
      expect(keys.writes, 0);
      expect(databaseFile().existsSync(), isFalse);
    });

    test('a damaged key entry throws and changes nothing', () async {
      await createWithData();
      keys.values[databaseKeyName] = 'not a key';
      final before = snapshot();

      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        unavailable(DatabaseUnavailableReason.keyDamaged),
      );
      expectUntouched(before);
    });

    test(
      'a key that does not open the file throws and changes nothing',
      () async {
        await createWithData();
        keys.values[databaseKeyName] = DatabaseKey.generate().hex;
        final before = snapshot();

        await expectLater(
          openEncryptedDatabase(filesDirectory: files, keys: keys),
          unavailable(DatabaseUnavailableReason.keyMismatch),
        );
        expectUntouched(before);
      },
    );

    test('a retry after the storage recovers opens the same data', () async {
      await createWithData();
      keys.unreadableCode = 'Exception encountered';
      await expectLater(
        openEncryptedDatabase(filesDirectory: files, keys: keys),
        throwsA(isA<DatabaseUnavailable>()),
      );

      keys.unreadableCode = null;
      final database = await openApp();
      addTearDown(database.close);

      expect((await LocalSettingsStore(database).readAll())['probe'], 'old');
    });

    test('only a truly absent key with an existing file counts as lost: the '
        'file is moved aside, never deleted', () async {
      await createWithData();
      final original = databaseFile().readAsBytesSync();
      keys.values.clear();

      final opened = await openEncryptedDatabase(
        filesDirectory: files,
        keys: keys,
      );
      final database = AppDatabase(opened.executor);
      addTearDown(database.close);

      expect(opened.movedAside, isNotNull);
      expect(opened.movedAside!.readAsBytesSync(), original);
      expect(opened.movedAside!.path, contains('kitaab.db.unreadable-'));
      expect(await LocalSettingsStore(database).readAll(), isEmpty);
      expect(DatabaseKey.tryParse(keys.values[databaseKeyName]), isNotNull);
    });

    test('start fresh (chosen and confirmed by the user) sets the data aside '
        'and replaces the key', () async {
      await createWithData();
      final original = databaseFile().readAsBytesSync();
      final oldKey = keys.values[databaseKeyName];

      final opened = await startFreshDatabase(
        filesDirectory: files,
        keys: keys,
      );
      final database = AppDatabase(opened.executor);
      addTearDown(database.close);

      expect(opened.movedAside!.readAsBytesSync(), original);
      expect(keys.values[databaseKeyName], isNot(oldKey));
      expect(await LocalSettingsStore(database).readAll(), isEmpty);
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
        names.difference({databaseFileName, '$databaseFileName-journal'}),
        isEmpty,
        reason: 'nothing next to the database but its journal',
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
