import 'package:kitaab/core/analytics/analytics_providers.dart';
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
/// shown and answered. Then analytics follows it: yes starts it (a new
/// install ID if there's none), no stops it and deletes the ID and every
/// waiting event (PLAN §14.1).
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
    final analytics = ref.read(analyticsProvider);
    if (granted) {
      await analytics.start();
    } else {
      await analytics.stop();
    }
  }
}
