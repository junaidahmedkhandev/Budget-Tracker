import 'package:kitaab/core/settings/consent_log.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'analytics_consent.g.dart';

/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. The analytics client follows this setting (2D push
/// 4).
@Riverpod(keepAlive: true)
class AnalyticsConsent extends _$AnalyticsConsent {
  @override
  bool build() =>
      ref.read(initialSettingsProvider)[SettingsKeys.analytics] == 'true';

  Future<void> choose({required bool granted}) async {
    state = granted;
    await ref
        .read(consentLogProvider)
        .record(
          ref.read(localOwnerIdProvider),
          ConsentFeature.analytics,
          granted: granted,
        );
    await ref
        .read(localSettingsStoreProvider)
        .write(SettingsKeys.analytics, '$granted');
  }
}
