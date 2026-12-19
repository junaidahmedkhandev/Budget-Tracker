import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'local_settings.g.dart';

/// Keys of the device-local settings in `kv_settings` (PLAN §8).
abstract final class SettingsKeys {
  /// Schema 1 kept the language here (`en` or `ur`). From 2D it is in the
  /// synced `user_settings`; `LocalData.prepare` moves it there and removes
  /// this key.
  static const legacyLanguage = 'ui.language';

  /// The install's local owner ID, a random UUIDv4 made at the first start
  /// (2D plan §2). It owns the user-scope rows (settings, consent) for a
  /// guest and, in 2D, also after a sign-in; Phase 3 re-keys them to the
  /// account (PLAN §19 Phase 3 item 5). Never sent anywhere before Phase 3.
  static const localOwnerId = 'guest.id';

  /// The local date of the first start with 2D or later, `YYYY-MM-DD`, for
  /// analytics' `days_since_install` (PLAN §14.2). Installs from before 2D
  /// count from their first start after the update.
  static const installDate = 'telemetry.install_date';

  /// When onboarding was finished (an ISO 8601 UTC instant). Until it is
  /// set, the onboarding guard sends every screen to onboarding (PLAN §3.4).
  static const onboardingCompletedAt = 'onboarding.completed_at';

  /// The currency chosen in onboarding (ISO 4217), which Phase 3 reads for
  /// the first book (2D plan §2).
  static const onboardingCurrency = 'onboarding.currency';

  /// `true` or `false`: the latest analytics choice (SPEC §2.6). Each choice
  /// is also a consent record (`ConsentLog`). Missing means not asked yet,
  /// which is no.
  static const analytics = 'telemetry.analytics';

  /// The analytics install ID (PLAN §14.1): a random UUIDv4, PostHog's
  /// `distinct_id`, made when analytics starts and deleted when it's turned
  /// off. Never linked to the account, never in crash reports.
  static const installId = 'telemetry.install_id';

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

  /// The signed-in account's last `GET /v1/entitlements` answer, with the
  /// account's ID, as JSON (PLAN §19 Phase 2 item 8). Removed at sign-out
  /// and account deletion; a guest has the local free plan and none.
  static const accountEntitlements = 'account.entitlements';

  /// The IDs of the remote config's notices the user dismissed, as a JSON
  /// list. IDs the config no longer sends are pruned; a `critical` notice
  /// can't be dismissed.
  static const noticesDismissed = 'notices.dismissed';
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
