import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'local_settings.g.dart';

/// Keys of the device-local settings in `kv_settings` (PLAN §8).
abstract final class SettingsKeys {
  /// `en` or `ur`. Moves to the synced UserSettings in Phase 3.
  static const language = 'ui.language';

  /// `true` or `false`; crash reporting is on unless turned off (ADR-0003).
  static const crashReporting = 'telemetry.crash_reporting';

  /// The last `/v1/config` response and its ETag, as JSON.
  static const remoteConfig = 'config.remote_cache';

  /// The file name of an unreadable database that was renamed aside
  /// (ADR-0002); Phase 2 offers the recovery choice for it.
  static const unreadableDatabase = 'db.unreadable_file';
}

/// Reads and writes the device-local settings.
class LocalSettingsStore {
  new(this._db);

  final AppDatabase _db;

  Future<Map<String, String>> readAll() async => {
    for (final row in await _db.select(_db.kvSettings).get())
      row.key: row.value,
  };

  Future<void> write(String key, String value) => _db
      .into(_db.kvSettings)
      .insertOnConflictUpdate(KvSetting(key: key, value: value));

  Future<void> remove(String key) =>
      (_db.delete(_db.kvSettings)..where((t) => t.key.equals(key))).go();
}

@Riverpod(keepAlive: true)
LocalSettingsStore localSettingsStore(Ref ref) =>
    LocalSettingsStore(ref.watch(appDatabaseProvider));

/// The settings as read once before the first frame (PLAN §3.4), so the first
/// frame already has the right language. The app overrides it at startup;
/// empty means nothing has been saved.
@Riverpod(keepAlive: true)
Map<String, String> initialSettings(Ref ref) => const {};
