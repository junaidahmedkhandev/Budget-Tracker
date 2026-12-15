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

  /// The app version the server refused with a 426 (PLAN §10.4), so "Update
  /// required" also shows at the next start, online or offline. Another
  /// version ignores it; a `/v1/config` answer that allows the version
  /// removes it.
  static const unsupportedVersion = 'config.unsupported_version';

  /// The signed-in account's last `GET /v1/me` answer, as JSON, so Settings
  /// › Account works offline (2C plan §3). Removed at sign-out.
  static const accountProfile = 'account.profile';

  /// A language change that hasn't reached the server yet (`en` or `ur`):
  /// sent with the next profile refresh, so emails follow the app.
  static const accountLocalePending = 'account.locale_pending';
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
