import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:kitaab/features/onboarding/application/onboarding.dart';

import '../../helpers/test_app.dart';

/// The onboarding flow's rules without the screens (PLAN §11.2 wireframe 1).
void main() {
  ProviderContainer start({Map<String, String> settings = const {}}) =>
      createTestContainer(onboarded: false, settings: settings)
        ..listen(onboardingFlowProvider, (_, _) {});

  OnboardingFlow flow(ProviderContainer c) =>
      c.read(onboardingFlowProvider.notifier);

  OnboardingStep step(ProviderContainer c) =>
      c.read(onboardingFlowProvider).step;

  Future<void> toConsent(ProviderContainer c) async {
    for (var i = 0; i < OnboardingStep.consent.index; i++) {
      await flow(c).next();
    }
  }

  test('starts at the language step with the defaults', () {
    final c = start();
    final state = c.read(onboardingFlowProvider);

    expect(state.step, OnboardingStep.language);
    expect(state.canGoBack, isFalse);
    expect(state.currency, 'PKR');
    expect(state.grouping, DigitGrouping.international);
  });

  test('only the number format step has Skip', () {
    expect(
      [
        for (final s in OnboardingStep.values)
          if (s.hasSkip) s,
      ],
      [OnboardingStep.numberFormat],
    );
  });

  test('Skip on a step without it is refused, and nothing moves', () {
    final c = start();

    expect(() => flow(c).skip(), throwsStateError);
    expect(step(c), OnboardingStep.language);
  });

  test('back on the first step stays there', () {
    final c = start();

    flow(c).back();

    expect(step(c), OnboardingStep.language);
  });

  test('finish before the consent step is refused and saves nothing', () async {
    final c = start();

    await expectLater(flow(c).finish(shareUsage: true), throwsStateError);
    expect(c.read(onboardingCompletedProvider), isFalse);
    expect(c.read(analyticsConsentProvider), isFalse);
    final db = c.read(appDatabaseProvider);
    expect(await db.select(db.consentRecords).get(), isEmpty);
  });

  test(
    'Continue on the consent step is refused: it finishes instead',
    () async {
      final c = start();
      await toConsent(c);

      expect(step(c), OnboardingStep.consent);
      await expectLater(flow(c).next(), throwsStateError);
      expect(step(c), OnboardingStep.consent);
    },
  );

  test('the currency and the grouping are saved by Continue only', () async {
    final c = start();
    await flow(c).next();
    flow(c).chooseCurrency('USD');
    expect(c.read(chosenCurrencyProvider), 'PKR');

    await flow(c).next();
    expect(c.read(chosenCurrencyProvider), 'USD');
    final saved = await c.read(localSettingsStoreProvider).readAll();
    expect(saved[SettingsKeys.onboardingCurrency], 'USD');

    flow(c).chooseGrouping(DigitGrouping.southAsian);
    flow(c).skip();
    expect(step(c), OnboardingStep.account);
    expect(
      c.read(userSettingsControllerProvider)?.numberGrouping,
      isNot(DigitGrouping.southAsian),
    );
  });

  test('finish records the choice, then the completion time', () async {
    final c = start();
    await toConsent(c);

    await withClock(
      Clock.fixed(DateTime.utc(2026, 12, 19, 8, 30)),
      () => flow(c).finish(shareUsage: false),
    );

    expect(c.read(onboardingCompletedProvider), isTrue);
    expect(c.read(analyticsConsentProvider), isFalse);
    final saved = await c.read(localSettingsStoreProvider).readAll();
    expect(saved[SettingsKeys.analytics], 'false');
    expect(
      saved[SettingsKeys.onboardingCompletedAt],
      '2026-12-19T08:30:00.000Z',
    );
  });

  group('the saved values at start', () {
    test('a chosen currency and a recorded consent are read back', () {
      final c = start(
        settings: {
          SettingsKeys.onboardingCurrency: 'AED',
          SettingsKeys.analytics: 'true',
        },
      );

      expect(c.read(chosenCurrencyProvider), 'AED');
      expect(c.read(analyticsConsentProvider), isTrue);
      expect(c.read(onboardingFlowProvider).currency, 'AED');
    });

    test('anything but "true" is no consent', () {
      final c = start(settings: {SettingsKeys.analytics: 'yes'});

      expect(c.read(analyticsConsentProvider), isFalse);
    });

    test('a completion time, whatever it holds, means onboarded', () {
      final c = createTestContainer();

      expect(c.read(onboardingCompletedProvider), isTrue);
    });
  });
}
