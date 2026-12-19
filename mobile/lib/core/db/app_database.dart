import 'package:drift/drift.dart';
import 'package:kitaab/core/db/app_database.steps.dart';
import 'package:kitaab/core/db/tables.dart';

export 'package:kitaab/core/db/tables.dart';

part 'app_database.g.dart';

/// The app's local database (PLAN §8). Synced tables arrive with their
/// phases, each through a migration step tested against the snapshots in
/// drift_schemas/ (`dart run drift_dev make-migrations`).
///
/// - Version 1 (Phase 1): `kv_settings`.
/// - Version 2 (2D): `user_settings`, `consent_records`, `sync_queue`,
///   `analytics_events`. Data from version 1 (the language in `kv_settings`)
///   moves at startup, not here, so new and upgraded databases take the same
///   path (`LocalData.prepare`).
@DriftDatabase(
  tables: [
    KvSettings,
    UserSettingsRows,
    ConsentRecords,
    SyncQueue,
    AnalyticsEvents,
  ],
)
class AppDatabase extends _$AppDatabase {
  new(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.createTable(schema.userSettings);
        await m.createTable(schema.consentRecords);
        await m.createTable(schema.syncQueue);
        await m.createIndex(schema.ixSyncQueueScope);
        await m.createIndex(schema.ixSyncQueueEntity);
        await m.createTable(schema.analyticsEvents);
      },
    ),
    beforeOpen: (details) async {
      // SQLite leaves foreign keys off unless every connection turns them on.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
