import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

/// Drift migrations (PLAN §8, CLAUDE.md Definition of Done): every schema
/// snapshot in drift_schemas/ must upgrade to the current schema, and a new
/// database must match the latest snapshot exactly.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  test('the latest snapshot is the current schema version', () {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    expect(GeneratedHelper.versions.last, database.schemaVersion);
  });

  test('a new, empty database matches the latest snapshot', () async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);

    await database.validateDatabaseSchema();
    await verifier.migrateAndValidate(
      AppDatabase(await verifier.startAt(database.schemaVersion)),
      database.schemaVersion,
    );
  });

  for (final from in GeneratedHelper.versions) {
    test('version $from upgrades to the current schema', () async {
      final schema = await verifier.schemaAt(from);
      final database = AppDatabase(schema.newConnection());
      addTearDown(database.close);

      await verifier.migrateAndValidate(database, database.schemaVersion);
    });
  }

  test('version 1 data survives the upgrade to 2, and the new tables start '
      'empty', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.kvSettings, [
          v1.KvSettingsCompanion.insert(key: 'ui.language', value: 'ur'),
          v1.KvSettingsCompanion.insert(key: 'crash.reporting', value: 'off'),
        ]);
      },
      validateItems: (newDb) async {
        final kv = await newDb.select(newDb.kvSettings).get();
        expect(
          {for (final row in kv) row.key: row.value},
          {'ui.language': 'ur', 'crash.reporting': 'off'},
        );
        expect(await newDb.select(newDb.userSettings).get(), isEmpty);
        expect(await newDb.select(newDb.consentRecords).get(), isEmpty);
        expect(await newDb.select(newDb.syncQueue).get(), isEmpty);
        expect(await newDb.select(newDb.analyticsEvents).get(), isEmpty);
      },
    );
  });
}
