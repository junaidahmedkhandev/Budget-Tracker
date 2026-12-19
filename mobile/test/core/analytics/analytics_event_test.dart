import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/analytics/analytics_event.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/money/money_format.dart';

/// Every event against PLAN §14.3's table: its name, and only its allowed
/// properties with allowed values. A new event or property fails here until
/// the table (and this test) says it may be sent.
void main() {
  /// §14.3's allowed properties for the events the app sends.
  const allowed = <String, Set<String>>{
    'onboarding_completed': {
      'mode',
      'auth_method',
      'starting_accounts',
      'budget_set',
      'skipped_steps',
      'duration_s',
    },
    'app_opened': {'cold_start'},
    'sign_up_completed': {'method', 'from_guest'},
    'sign_in_completed': {'method'},
    'settings_changed': {'setting', 'value'},
    'forced_update_shown': <String>{},
  };

  final samples = <AnalyticsEvent>[
    OnboardingCompletedEvent(
      mode: OnboardingMode.account,
      authMethod: SignInMethod.google,
      skippedSteps: {OnboardingStepName.numberFormat},
      duration: const Duration(seconds: 95),
    ),
    OnboardingCompletedEvent(
      mode: OnboardingMode.guest,
      authMethod: null,
      skippedSteps: const {},
      duration: const Duration(seconds: 40),
    ),
    const AppOpenedEvent(coldStart: true),
    const SignUpCompletedEvent(method: SignInMethod.email, fromGuest: true),
    const SignInCompletedEvent(method: SignInMethod.google),
    SettingsChangedEvent.language('ur'),
    SettingsChangedEvent.numberGrouping(DigitGrouping.southAsian),
    SettingsChangedEvent.crashReporting(enabled: false),
    const ForcedUpdateShownEvent(),
  ];

  test('each event is in the table and sends only its allowed properties', () {
    final seen = <String>{};
    for (final event in samples) {
      seen.add(event.name);
      expect(allowed.keys, contains(event.name));
      expect(
        allowed[event.name]!.containsAll(event.properties.keys),
        isTrue,
        reason: '${event.name}: ${event.properties.keys}',
      );
      for (final value in event.properties.values) {
        expect(
          value is bool || value is int || value is String || value is List,
          isTrue,
          reason: '${event.name}: only enums, buckets, counts and flags',
        );
      }
    }
    expect(seen, allowed.keys.toSet(), reason: 'every event has a sample');
  });

  group('onboarding_completed', () {
    test('an account run: its method, the skipped steps, the seconds', () {
      expect(samples.first.properties, {
        'mode': 'account',
        'auth_method': 'google',
        'starting_accounts': 0,
        'budget_set': false,
        'skipped_steps': ['number_format'],
        'duration_s': 95,
      });
    });

    test('a guest run says none', () {
      expect(samples[1].properties['auth_method'], 'none');
      expect(samples[1].properties['skipped_steps'], isEmpty);
    });

    test('an account whose sign-in method is unknown leaves it out', () {
      final event = OnboardingCompletedEvent(
        mode: OnboardingMode.account,
        authMethod: null,
        skippedSteps: const {},
        duration: Duration.zero,
      );
      expect(event.properties.containsKey('auth_method'), isFalse);
    });

    test('caps the duration at 600 s and the accounts at 10', () {
      final event = OnboardingCompletedEvent(
        mode: OnboardingMode.guest,
        authMethod: null,
        skippedSteps: const {},
        duration: const Duration(hours: 2),
        startingAccounts: 40,
      );
      expect(event.properties['duration_s'], 600);
      expect(event.properties['starting_accounts'], 10);
    });

    test('skipped steps are wire names, in step order', () {
      final event = OnboardingCompletedEvent(
        mode: OnboardingMode.guest,
        authMethod: null,
        skippedSteps: {
          OnboardingStepName.numberFormat,
          OnboardingStepName.language,
        },
        duration: Duration.zero,
      );
      expect(event.properties['skipped_steps'], ['language', 'number_format']);
    });

    test('the consent step can never be named as skipped', () {
      expect(
        OnboardingStepName.values.map((s) => s.wireName),
        isNot(contains('consent')),
      );
    });
  });

  group('settings_changed', () {
    test('values are enum values only', () {
      expect(SettingsChangedEvent.language('en').properties, {
        'setting': 'language',
        'value': 'en',
      });
      expect(samples[6].properties, {
        'setting': 'number_grouping',
        'value': 'south_asian',
      });
      expect(
        SettingsChangedEvent.numberGrouping(DigitGrouping.international)
            .properties['value'],
        'international',
      );
      expect(samples[7].properties, {
        'setting': 'crash_reporting',
        'value': 'off',
      });
    });

    test('a language that is not en or ur is refused', () {
      expect(() => SettingsChangedEvent.language('fr'), throwsArgumentError);
    });
  });

  test('sign-up and sign-in', () {
    expect(samples[3].properties, {'method': 'email', 'from_guest': true});
    expect(samples[4].properties, {'method': 'google'});
  });
}
