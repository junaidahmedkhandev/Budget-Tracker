import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// ADR-0002 spike, the phone part (Phase 1 stop point 2): the Android
/// build's SQLite3MultipleCiphers, its compile options, the open time with
/// the real Android Keystore, FTS5 with `contentless_delete=1`, and a large
/// sort that writes no temporary file.
///
/// It never touches the app's own key or database: the key is stored under
/// `spike.` names and the files live in a folder of their own, all removed
/// at the end.
///
/// Run it in profile mode, so the times mean something:
///
/// ```sh
/// flutter drive --profile --flavor dev --dart-define-from-file=config/dev.json \
///   --driver=test_driver/integration_test.dart \
///   --target=integration_test/database_spike_test.dart -d SERIAL
/// ```
///
/// The numbers land in `build/integration_response_data.json`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('encrypted database on the device (ADR-0002)', (tester) async {
    final report = <String, Object?>{
      'kMode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
    };
    final support = await getApplicationSupportDirectory();
    final files = Directory('${support.path}/spike-files');
    if (files.existsSync()) {
      files.deleteSync(recursive: true);
    }
    files.createSync(recursive: true);
    final keys = _PrefixedKeyStore(SecureKeyStore());
    addTearDown(() async {
      await keys.deleteAll();
      if (files.existsSync()) {
        files.deleteSync(recursive: true);
      }
    });

    // The bundled SQLite and how it was compiled for Android.
    final memory = sqlite3.openInMemory();
    String scalar(String sql) => '${memory.select(sql).first.values.first}';
    report['sqliteVersion'] = scalar('SELECT sqlite_version()');
    report['sqlite3mcVersion'] = scalar('SELECT sqlite3mc_version()');
    final options = [
      for (final row in memory.select('PRAGMA compile_options'))
        '${row.values.first}',
    ];
    memory.close();
    report['compileOptions'] = options;
    expect(options, containsAll(['ENABLE_FTS5', 'TEMP_STORE=2']));

    Future<AppDatabase> openApp() async {
      final opened = await openEncryptedDatabase(
        filesDirectory: files,
        keys: keys,
      );
      return AppDatabase(opened.executor);
    }

    // A new install: the key is created and saved in the Keystore, then the
    // file and its schema. Then a normal start, measured 10 times: the key
    // read from the Keystore, the key checked against the file, the
    // background isolate, the unlock and the first read.
    final newInstall = Stopwatch()..start();
    var database = await openApp();
    await LocalSettingsStore(database).write('probe', 'x');
    newInstall.stop();
    await database.close();
    report['newInstallMs'] = newInstall.elapsedMilliseconds;

    final normalStarts = <int>[];
    for (var i = 0; i < 10; i++) {
      final watch = Stopwatch()..start();
      database = await openApp();
      final settings = await LocalSettingsStore(database).readAll();
      watch.stop();
      expect(settings['probe'], 'x');
      await database.close();
      normalStarts.add(watch.elapsedMicroseconds);
    }
    report['normalStartMs'] = _stats(normalStarts);

    // The key entry the new install recorded (ADR-0002 key record).
    final keyName = DatabaseKeyRecordFile(
      Directory('${files.path}/$databaseFolderName'),
    ).read()!.currentKey;
    final keyReads = <int>[];
    for (var i = 0; i < 10; i++) {
      final watch = Stopwatch()..start();
      final stored = await keys.read(keyName);
      watch.stop();
      expect(stored, isA<SecretPresent>());
      keyReads.add(watch.elapsedMicroseconds);
    }
    report['keystoreReadMs'] = _stats(keyReads);

    // The same open and first read on an unencrypted file, for comparison:
    // what the cipher adds.
    final plainFile = File('${files.path}/plain.db');
    final plainStarts = <int>[];
    for (var i = 0; i < 10; i++) {
      final watch = Stopwatch()..start();
      final plain = AppDatabase(
        NativeDatabase.createInBackground(
          plainFile,
          setup: configureConnection,
        ),
      );
      final settings = await LocalSettingsStore(plain).readAll();
      watch.stop();
      expect(settings, isEmpty);
      await plain.close();
      plainStarts.add(watch.elapsedMicroseconds);
    }
    report['unencryptedStartMs'] = _stats(plainStarts);

    // FTS5 with contentless_delete=1 (PLAN §8), as in the host spike.
    database = await openApp();
    await database.customStatement(
      'CREATE VIRTUAL TABLE transactions_fts USING fts5(note, payee, tags, '
      "category, account, content='', contentless_delete=1, "
      "tokenize='unicode61 remove_diacritics 2')",
    );
    await database.customStatement(
      'INSERT INTO transactions_fts (rowid, note, payee, tags, category, '
      "account) VALUES (1, 'petrol', 'pso', '', 'fuel', 'cash')",
    );
    Future<int> matches(String term) async =>
        (await database
                .customSelect(
                  'SELECT rowid FROM transactions_fts WHERE transactions_fts '
                  'MATCH ?',
                  variables: [Variable(term)],
                )
                .get())
            .length;
    expect(await matches('petrol'), 1);
    await database.customStatement(
      'DELETE FROM transactions_fts WHERE rowid = 1',
    );
    expect(await matches('petrol'), 0);
    report['fts5ContentlessDelete'] = 'ok';

    // A large sort against the 2 MB page cache writes no temporary file:
    // TEMP_STORE=2 keeps it in memory (ADR-0002, owner review after step 11).
    final cache = await getTemporaryDirectory();
    final temp = Directory('${cache.path}/spike-sqlite-temp');
    if (temp.existsSync()) {
      temp.deleteSync(recursive: true);
    }
    temp.createSync();
    final previousTemp = sqlite3.tempDirectory;
    sqlite3.tempDirectory = temp.path;
    addTearDown(() {
      sqlite3.tempDirectory = previousTemp;
      if (temp.existsSync()) {
        temp.deleteSync(recursive: true);
      }
    });
    await database.customStatement('CREATE TABLE big (k TEXT, v TEXT)');
    final random = Random(7);
    final filler = 'x' * 200;
    final insert = Stopwatch()..start();
    await database.batch((batch) {
      for (var i = 0; i < 40000; i++) {
        batch.customStatement('INSERT INTO big VALUES (?, ?)', [
          '${random.nextInt(1 << 30)}',
          'PLAINTEXT-ROW-$i-$filler',
        ]);
      }
    });
    insert.stop();
    final sort = Stopwatch()..start();
    final sorted = await database
        .customSelect('SELECT k, v FROM big ORDER BY k DESC LIMIT 5')
        .get();
    sort.stop();
    expect(sorted, hasLength(5));
    await database.close();
    report['insert40kRowsMs'] = insert.elapsedMilliseconds;
    report['sort40kRowsMs'] = sort.elapsedMilliseconds;

    final tempFiles = temp.listSync();
    expect(tempFiles, isEmpty, reason: 'no temporary files');
    final next = Directory('${files.path}/$databaseFolderName')
        .listSync()
        .map((entity) => entity.uri.pathSegments.last)
        .toSet();
    expect(
      next.difference({databaseFileName, '$databaseFileName-journal'}),
      isEmpty,
      reason: 'nothing next to the database but its journal',
    );
    report['noTempFiles'] = true;
    final dbFile = File('${files.path}/$databaseFolderName/$databaseFileName');
    report['spikeDbBytes'] = dbFile.lengthSync();
    // The encrypted file never contains the inserted text.
    final bytes = dbFile.readAsBytesSync();
    expect(
      _contains(bytes, 'PLAINTEXT-ROW-'.codeUnits),
      isFalse,
      reason: 'the file is encrypted',
    );

    binding.reportData = {'databaseSpike': report};
    // ignore: avoid_print, the numbers go into ADR-0002.
    print('database spike: $report');
  });
}

/// The app's Keystore-backed store, under `spike.` names, so the app's own
/// key is never read or replaced.
class _PrefixedKeyStore implements KeyStore {
  new(this._inner);

  final SecureKeyStore _inner;
  final _written = <String>{};

  @override
  Future<StoredSecret> read(String name) => _inner.read('spike.$name');

  @override
  Future<void> write(String name, String value) {
    _written.add('spike.$name');
    return _inner.write('spike.$name', value);
  }

  /// Only this run's entries, under their unprefixed names.
  @override
  Future<List<String>> databaseKeyNames() async =>
      [for (final name in _written) name.substring('spike.'.length)]..sort();

  @override
  Future<void> delete(String name) {
    _written.remove('spike.$name');
    return _inner.delete('spike.$name');
  }

  Future<void> deleteAll() async {
    const storage = FlutterSecureStorage();
    for (final name in _written) {
      await storage.delete(key: name, aOptions: SecureKeyStore.androidOptions);
    }
  }
}

Map<String, double> _stats(List<int> microseconds) {
  final sorted = [...microseconds]..sort();
  double ms(int us) => (us / 100).round() / 10;
  return {
    'first': ms(microseconds.first),
    'min': ms(sorted.first),
    'median': ms(sorted[sorted.length ~/ 2]),
    'max': ms(sorted.last),
  };
}

bool _contains(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) {
      return true;
    }
  }
  return false;
}
