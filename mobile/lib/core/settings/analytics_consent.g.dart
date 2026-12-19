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
/// shown and answered. The analytics client follows this setting (2D push
/// 4).

@ProviderFor(AnalyticsConsent)
final analyticsConsentProvider = AnalyticsConsentProvider._();

/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. The analytics client follows this setting (2D push
/// 4).
final class AnalyticsConsentProvider
    extends $NotifierProvider<AnalyticsConsent, bool> {
  /// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
  /// F37): off until they say yes, in onboarding's "Help improve the app" or
  /// in Settings.
  ///
  /// Every choice appends a consent record (`analytics`, `draft-2026-12`),
  /// even one that repeats the last: the record is the proof of what was
  /// shown and answered. The analytics client follows this setting (2D push
  /// 4).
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

String _$analyticsConsentHash() => r'c53d03832635d49feb06174a49f92654f3e1bced';

/// Whether the user agreed to share anonymous usage statistics (SPEC §2.6,
/// F37): off until they say yes, in onboarding's "Help improve the app" or
/// in Settings.
///
/// Every choice appends a consent record (`analytics`, `draft-2026-12`),
/// even one that repeats the last: the record is the proof of what was
/// shown and answered. The analytics client follows this setting (2D push
/// 4).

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
