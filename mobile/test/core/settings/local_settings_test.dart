import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/settings/local_settings.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('LocalSettingsStore', () {
    late AppDatabase database;
    late LocalSettingsStore store;

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      store = LocalSettingsStore(database);
    });

    tearDown(() => database.close());

    test('starts empty', () async {
      expect(await store.readAll(), isEmpty);
    });

    test('writes, overwrites and removes values', () async {
      await store.write(SettingsKeys.accountLocalePending, 'en');
      await store.write(SettingsKeys.accountLocalePending, 'ur');
      await store.write(SettingsKeys.crashReporting, 'false');
      expect(await store.readAll(), {
        SettingsKeys.accountLocalePending: 'ur',
        SettingsKeys.crashReporting: 'false',
      });

      await store.remove(SettingsKeys.crashReporting);
      expect(await store.readAll(), {SettingsKeys.accountLocalePending: 'ur'});
    });
  });

  test('a file database gets the memory-budget pragmas (PLAN §3.4)', () async {
    final directory = Directory.systemTemp.createTempSync('kitaab_db_test');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = AppDatabase(
      NativeDatabase(
        File('${directory.path}/$databaseFileName'),
        setup: configureConnection,
      ),
    );
    addTearDown(database.close);

    Future<int> pragma(String name) async =>
        (await database.customSelect('PRAGMA $name').getSingle()).read<int>(
          name,
        );

    expect(await pragma('cache_size'), -2048);
    expect(await pragma('mmap_size'), 0);
    // temp_store stays at the default (0), which this build compiles as
    // memory: no temporary file is written (PLAN §3.4).
    expect(await pragma('temp_store'), 0);
    final options = await database.customSelect('PRAGMA compile_options').get();
    expect(
      options.map((row) => row.read<String>('compile_options')),
      contains('TEMP_STORE=2'),
    );
    expect(await pragma('foreign_keys'), 1);
  });
}
