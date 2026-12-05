import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';

import 'generated/schema.dart';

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
}
