import 'package:clock/clock.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/analytics/analytics_event.dart';
import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'onboarding.g.dart';

/// Onboarding's steps in Phase 2 (PLAN §19 Phase 2 item 5, SPEC F1). Steps 5
/// (starting accounts) and 6 (the monthly budget) arrive in Phase 3 and 5.
enum OnboardingStep {
  language,
  currency,
  numberFormat,
  account,
  consent;

  /// Every step after the currency can be skipped (SPEC F1): the number
  /// format by Skip, the account by "Start without an account", the consent
  /// by "No, thanks" (owner, 2D addition 2). Only the number format has a
  /// Skip button.
  bool get hasSkip => this == numberFormat;
}

/// The currency preselected in onboarding (SPEC F1).
const onboardingDefaultCurrency = 'PKR';

/// The currency chosen in onboarding, as an ISO code: PKR until one is
/// chosen. Phase 3 creates the first book in it; until then Settings uses it
/// for the number format's sample.
@Riverpod(keepAlive: true)
class ChosenCurrency extends _$ChosenCurrency {
  @override
  String build() =>
      ref.read(initialSettingsProvider)[SettingsKeys.onboardingCurrency] ??
      onboardingDefaultCurrency;

  Future<void> choose(String code) async {
    state = code;
    await ref
        .read(localSettingsStoreProvider)
        .write(SettingsKeys.onboardingCurrency, code);
  }
}

/// Whether onboarding is finished on this install. Until it is, the
/// onboarding guard sends every screen to it (PLAN §3.4).
@Riverpod(keepAlive: true)
class OnboardingCompleted extends _$OnboardingCompleted {
  @override
  bool build() => ref
      .read(initialSettingsProvider)
      .containsKey(SettingsKeys.onboardingCompletedAt);

  Future<void> complete() async {
    await ref
        .read(localSettingsStoreProvider)
        .write(
          SettingsKeys.onboardingCompletedAt,
          clock.now().toUtc().toIso8601String(),
        );
    state = true;
  }
}

/// Where onboarding is and what has been chosen on the way.
final class OnboardingState {
  const new({
    required this.step,
    required this.currency,
    required this.grouping,
  });

  final OnboardingStep step;

  /// The chosen currency's ISO code.
  final String currency;

  /// The number format selected on its step (saved by Continue).
  final DigitGrouping grouping;

  bool get canGoBack => step != OnboardingStep.values.first;

  OnboardingState copyWith({
    OnboardingStep? step,
    String? currency,
    DigitGrouping? grouping,
  }) => OnboardingState(
    step: step ?? this.step,
    currency: currency ?? this.currency,
    grouping: grouping ?? this.grouping,
  );
}

/// Onboarding's steps (PLAN §11.2 wireframe 1). The language applies as it
/// is chosen; the currency and the number format are saved by Continue; the
/// last step records the analytics choice and finishes.
///
/// A sign-in or account creation started on the account step returns to
/// onboarding (2C's sign-in chain closes back to it), which then goes on to
/// the consent step.
@riverpod
class OnboardingFlow extends _$OnboardingFlow {
  /// When this run of onboarding began, for `duration_s`.
  late DateTime _startedAt;

  /// The steps left with Skip, for `skipped_steps`.
  final _skipped = <OnboardingStepName>{};

  @override
  OnboardingState build() {
    _startedAt = clock.now();
    _skipped.clear();
    ref.listen(authStatusProvider, (previous, next) {
      if (next is SignedIn &&
          previous is! SignedIn &&
          state.step == OnboardingStep.account) {
        state = state.copyWith(step: OnboardingStep.consent);
      }
    });
    return OnboardingState(
      step: OnboardingStep.language,
      currency: ref.read(chosenCurrencyProvider),
      grouping:
          ref.read(userSettingsControllerProvider)?.numberGrouping ??
          DigitGrouping.international,
    );
  }

  void chooseCurrency(String code) => state = state.copyWith(currency: code);

  void chooseGrouping(DigitGrouping grouping) =>
      state = state.copyWith(grouping: grouping);

  /// Saves the step's choice and moves on.
  Future<void> next() async {
    switch (state.step) {
      case OnboardingStep.currency:
        await ref.read(chosenCurrencyProvider.notifier).choose(state.currency);
      case OnboardingStep.numberFormat:
        await ref
            .read(userSettingsControllerProvider.notifier)
            .setNumberGrouping(state.grouping);
      case OnboardingStep.language ||
          OnboardingStep.account ||
          OnboardingStep.consent:
        break;
    }
    _advance();
  }

  /// Moves on without saving the step's choice.
  void skip() {
    if (!state.step.hasSkip) {
      throw StateError('${state.step.name} has no Skip');
    }
    _skipped.add(_stepName(state.step));
    _advance();
  }

  void back() {
    if (state.canGoBack) {
      state = state.copyWith(step: OnboardingStep.values[state.step.index - 1]);
    }
  }

  /// The last step: records the analytics choice, then onboarding is done.
  /// After a yes, `onboarding_completed` is the first event (PLAN §14.3).
  Future<void> finish({required bool shareUsage}) async {
    if (state.step != OnboardingStep.consent) {
      throw StateError('finish is the consent step only');
    }
    await ref
        .read(analyticsConsentProvider.notifier)
        .choose(granted: shareUsage);
    if (shareUsage) {
      await ref
          .read(analyticsProvider)
          .onboardingCompleted(
            signedIn: ref.read(authStatusProvider) is SignedIn,
            skipped: {..._skipped},
            duration: clock.now().difference(_startedAt),
          );
    }
    await ref.read(onboardingCompletedProvider.notifier).complete();
  }

  static OnboardingStepName _stepName(OnboardingStep step) => switch (step) {
    OnboardingStep.language => OnboardingStepName.language,
    OnboardingStep.currency => OnboardingStepName.currency,
    OnboardingStep.numberFormat => OnboardingStepName.numberFormat,
    OnboardingStep.account => OnboardingStepName.account,
    OnboardingStep.consent => throw StateError('the consent step has no Skip'),
  };

  void _advance() {
    if (state.step == OnboardingStep.consent) {
      throw StateError('the consent step finishes onboarding');
    }
    state = state.copyWith(step: OnboardingStep.values[state.step.index + 1]);
  }
}
