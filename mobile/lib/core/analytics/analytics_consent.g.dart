// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'analytics_consent.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. Then analytics follows it: yes starts it (a new
/// install ID if there's none), no stops it and deletes the ID and every
/// waiting event (PLAN §14.1).

@ProviderFor(AnalyticsConsent)
final analyticsConsentProvider = AnalyticsConsentProvider._();

/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. Then analytics follows it: yes starts it (a new
/// install ID if there's none), no stops it and deletes the ID and every
/// waiting event (PLAN §14.1).
final class AnalyticsConsentProvider
    extends $NotifierProvider<AnalyticsConsent, bool> {
  /// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
  /// F37): off until they say yes, in onboarding's "Help improve the app" or
  /// in Settings.
  ///
  /// Every choice appends a consent record (`analytics`, `draft-2026-12`),
  /// even one that repeats the last: the record is the proof of what was
  /// shown and answered. Then analytics follows it: yes starts it (a new
  /// install ID if there's none), no stops it and deletes the ID and every
  /// waiting event (PLAN §14.1).
  AnalyticsConsentProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'analyticsConsentProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$analyticsConsentHash();

  @$internal
  @override
  AnalyticsConsent create() => AnalyticsConsent();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$analyticsConsentHash() => r'41026e882830f38fa7ff6238187057e6d6b81f9e';

/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. Then analytics follows it: yes starts it (a new
/// install ID if there's none), no stops it and deletes the ID and every
/// waiting event (PLAN §14.1).

abstract class _$AnalyticsConsent extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
