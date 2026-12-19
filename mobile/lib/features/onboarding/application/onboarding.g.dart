// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'onboarding.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The currency chosen in onboarding, as an ISO code: PKR until one is
/// chosen. Phase 3 creates the first book in it; until then Settings uses it
/// for the number format's sample.

@ProviderFor(ChosenCurrency)
final chosenCurrencyProvider = ChosenCurrencyProvider._();

/// The currency chosen in onboarding, as an ISO code: PKR until one is
/// chosen. Phase 3 creates the first book in it; until then Settings uses it
/// for the number format's sample.
final class ChosenCurrencyProvider
    extends $NotifierProvider<ChosenCurrency, String> {
  /// The currency chosen in onboarding, as an ISO code: PKR until one is
  /// chosen. Phase 3 creates the first book in it; until then Settings uses it
  /// for the number format's sample.
  ChosenCurrencyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'chosenCurrencyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$chosenCurrencyHash();

  @$internal
  @override
  ChosenCurrency create() => ChosenCurrency();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$chosenCurrencyHash() => r'9b48aaa5ffad26b4b20664839758c851bf083e16';

/// The currency chosen in onboarding, as an ISO code: PKR until one is
/// chosen. Phase 3 creates the first book in it; until then Settings uses it
/// for the number format's sample.

abstract class _$ChosenCurrency extends $Notifier<String> {
  String build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<String, String>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<String, String>,
              String,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether onboarding is finished on this install. Until it is, the
/// onboarding guard sends every screen to it (PLAN §3.4).

@ProviderFor(OnboardingCompleted)
final onboardingCompletedProvider = OnboardingCompletedProvider._();

/// Whether onboarding is finished on this install. Until it is, the
/// onboarding guard sends every screen to it (PLAN §3.4).
final class OnboardingCompletedProvider
    extends $NotifierProvider<OnboardingCompleted, bool> {
  /// Whether onboarding is finished on this install. Until it is, the
  /// onboarding guard sends every screen to it (PLAN §3.4).
  OnboardingCompletedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onboardingCompletedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onboardingCompletedHash();

  @$internal
  @override
  OnboardingCompleted create() => OnboardingCompleted();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$onboardingCompletedHash() =>
    r'9bed5c3d119e199120868a8066e101ec23417279';

/// Whether onboarding is finished on this install. Until it is, the
/// onboarding guard sends every screen to it (PLAN §3.4).

abstract class _$OnboardingCompleted extends $Notifier<bool> {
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

/// Onboarding's steps (PLAN §11.2 wireframe 1). The language applies as it
/// is chosen; the currency and the number format are saved by Continue; the
/// last step records the analytics choice and finishes.
///
/// A sign-in or account creation started on the account step returns to
/// onboarding (2C's sign-in chain closes back to it), which then goes on to
/// the consent step.

@ProviderFor(OnboardingFlow)
final onboardingFlowProvider = OnboardingFlowProvider._();

/// Onboarding's steps (PLAN §11.2 wireframe 1). The language applies as it
/// is chosen; the currency and the number format are saved by Continue; the
/// last step records the analytics choice and finishes.
///
/// A sign-in or account creation started on the account step returns to
/// onboarding (2C's sign-in chain closes back to it), which then goes on to
/// the consent step.
final class OnboardingFlowProvider
    extends $NotifierProvider<OnboardingFlow, OnboardingState> {
  /// Onboarding's steps (PLAN §11.2 wireframe 1). The language applies as it
  /// is chosen; the currency and the number format are saved by Continue; the
  /// last step records the analytics choice and finishes.
  ///
  /// A sign-in or account creation started on the account step returns to
  /// onboarding (2C's sign-in chain closes back to it), which then goes on to
  /// the consent step.
  OnboardingFlowProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onboardingFlowProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onboardingFlowHash();

  @$internal
  @override
  OnboardingFlow create() => OnboardingFlow();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OnboardingState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OnboardingState>(value),
    );
  }
}

String _$onboardingFlowHash() => r'0e90c5a59324384e0f870d043271ef6fff402e9f';

/// Onboarding's steps (PLAN §11.2 wireframe 1). The language applies as it
/// is chosen; the currency and the number format are saved by Continue; the
/// last step records the analytics choice and finishes.
///
/// A sign-in or account creation started on the account step returns to
/// onboarding (2C's sign-in chain closes back to it), which then goes on to
/// the consent step.

abstract class _$OnboardingFlow extends $Notifier<OnboardingState> {
  OnboardingState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<OnboardingState, OnboardingState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OnboardingState, OnboardingState>,
              OnboardingState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
