import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// Device-local settings that are never synced (PLAN §8), as key and text
/// value. Keys are listed in `SettingsKeys`.
@DataClassName('KvSetting')
class KvSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};

  @override
  String get tableName => 'kv_settings';
}

/// The app's local database (PLAN §8). Phase 1 has only the device-local
/// settings; synced tables arrive with their phases, each through a migration
/// step tested against the snapshots in drift_schemas/.
@DriftDatabase(tables: [KvSettings])
class AppDatabase extends _$AppDatabase {
  new(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    // From version 2 on: onUpgrade: stepByStep(...) with the steps that
    // `dart run drift_dev make-migrations` generates from drift_schemas/.
    beforeOpen: (details) async {
      // SQLite leaves foreign keys off unless every connection turns them on.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
