import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:kitaab/features/onboarding/application/onboarding.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/test_app.dart';

/// Onboarding, steps 1–4 and 7 (PLAN §11.2 wireframe 1, SPEC F1), and its
/// guard (PLAN §3.4).
void main() {
  Future<AccountApp> start(
    WidgetTester tester, {
    bool signedIn = false,
    String? language,
    ResponseBody? Function(RequestOptions request)? respond,
  }) => pumpAccountApp(
    tester,
    onboarded: false,
    signedIn: signedIn,
    language: language,
    respond: respond,
  );

  Finder key(String name) => find.byKey(Key(name));

  Future<void> tapKey(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  bool onStep(OnboardingStep step) =>
      find.byKey(Key('onboarding.${step.name}')).evaluate().isNotEmpty;

  Future<Map<String, String>> kv(WidgetTester tester, AccountApp app) async =>
      (await tester.runAsync(
        () => app.container.read(localSettingsStoreProvider).readAll(),
      ))!;

  /// From step 1 to the account step, keeping every default.
  Future<void> toAccountStep(WidgetTester tester) async {
    await tapKey(tester, 'onboarding.continue');
    await tapKey(tester, 'onboarding.continue');
    await tapKey(tester, 'onboarding.continue');
  }

  group('the guard', () {
    testWidgets('a new install opens onboarding at the language step', (
      tester,
    ) async {
      await start(tester);

      expect(onStep(OnboardingStep.language), isTrue);
      expect(find.text('Step 1 of 5'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('any other screen goes to onboarding', (tester) async {
      final app = await start(tester);

      for (final location in [Routes.settings, Routes.reports, Routes.add]) {
        await app.go(tester, location);
        expect(onStep(OnboardingStep.language), isTrue, reason: location);
      }
    });

    testWidgets('the sign-in chain and the screens around it still open', (
      tester,
    ) async {
      final app = await start(tester);

      for (final location in [
        Routes.signIn,
        Routes.createAccount,
        Routes.forgotPassword,
        Routes.restoreFromAccount,
      ]) {
        await app.go(tester, location);
        expect(
          app.container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .last
              .matchedLocation,
          location,
        );
      }
    });

    testWidgets('once finished, it is never shown again', (tester) async {
      final app = await pumpAccountApp(tester);

      await app.go(tester, Routes.onboarding);

      expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
      expect(onStep(OnboardingStep.language), isFalse);
    });
  });

  group('step 1, language', () {
    testWidgets('applies the choice at once and saves it', (tester) async {
      final app = await start(tester, language: 'en');

      await tapKey(tester, 'onboarding.language.ur');

      expect(app.container.read(appLocaleProvider), AppLocales.urdu);
      expect(
        Directionality.of(tester.element(key('onboarding.language'))),
        TextDirection.rtl,
      );
      expect(find.text('اپنی زبان منتخب کریں'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        app.container.read(userSettingsControllerProvider)?.language,
        'ur',
      );
    });

    testWidgets('has no Skip', (tester) async {
      await start(tester);

      expect(key('onboarding.skip'), findsNothing);
    });
  });

  group('step 2, currency', () {
    testWidgets('PKR is preselected and saved by Continue', (tester) async {
      final app = await start(tester);
      await tapKey(tester, 'onboarding.continue');

      expect(onStep(OnboardingStep.currency), isTrue);
      expect(find.text('Pakistani Rupee'), findsOneWidget);
      expect(key('onboarding.skip'), findsNothing);
      await tapKey(tester, 'onboarding.continue');

      expect((await kv(tester, app))[SettingsKeys.onboardingCurrency], 'PKR');
      expect(app.container.read(chosenCurrencyProvider), 'PKR');
    });

    testWidgets('another currency is found by search and kept', (tester) async {
      final app = await start(tester);
      await tapKey(tester, 'onboarding.continue');

      await tapKey(tester, 'onboarding.currency.change');
      await tester.enterText(key('currencyPicker.search'), 'us dollar');
      await tester.pumpAndSettle();
      expect(key('currencyPicker.USD'), findsOneWidget);
      expect(key('currencyPicker.PKR'), findsNothing);
      await tapKey(tester, 'currencyPicker.USD');

      expect(find.text('US Dollar'), findsOneWidget);
      await tapKey(tester, 'onboarding.continue');
      expect((await kv(tester, app))[SettingsKeys.onboardingCurrency], 'USD');
    });

    testWidgets('system back closes the list and keeps the currency and the '
        'step', (tester) async {
      await start(tester);
      await tapKey(tester, 'onboarding.continue');
      await tapKey(tester, 'onboarding.currency.change');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(onStep(OnboardingStep.currency), isTrue);
      expect(find.text('Pakistani Rupee'), findsOneWidget);
    });

    testWidgets('the eight common currencies have Urdu names', (tester) async {
      await start(tester, language: 'ur');
      await tapKey(tester, 'onboarding.continue');

      expect(find.text('پاکستانی روپیہ'), findsOneWidget);
      await tapKey(tester, 'onboarding.currency.change');
      await tester.enterText(key('currencyPicker.search'), 'ڈالر');
      await tester.pumpAndSettle();
      expect(key('currencyPicker.USD'), findsOneWidget);
    });
  });

  group('step 3, number format', () {
    Future<AccountApp> atStep3(WidgetTester tester) async {
      final app = await start(tester);
      await tapKey(tester, 'onboarding.continue');
      await tapKey(tester, 'onboarding.continue');
      return app;
    }

    testWidgets('international is preselected, each with a live sample', (
      tester,
    ) async {
      await atStep3(tester);

      expect(onStep(OnboardingStep.numberFormat), isTrue);
      expect(find.text('Rs\u00a012,34,567'), findsOneWidget);
      expect(find.text('Rs\u00a01,234,567'), findsOneWidget);
      final international = tester.widget<ListTile>(
        find.descendant(
          of: key('onboarding.grouping.international'),
          matching: find.byType(ListTile),
        ),
      );
      expect(international.selected, isTrue);
    });

    testWidgets('Continue saves the chosen grouping', (tester) async {
      final app = await atStep3(tester);

      await tapKey(tester, 'onboarding.grouping.southAsian');
      await tapKey(tester, 'onboarding.continue');

      expect(onStep(OnboardingStep.account), isTrue);
      expect(
        app.container.read(userSettingsControllerProvider)?.numberGrouping,
        DigitGrouping.southAsian,
      );
    });

    testWidgets('Skip saves nothing', (tester) async {
      final app = await atStep3(tester);

      await tapKey(tester, 'onboarding.grouping.southAsian');
      await tapKey(tester, 'onboarding.skip');

      expect(onStep(OnboardingStep.account), isTrue);
      expect(app.container.read(userSettingsControllerProvider), isNull);
    });
  });

  group('back', () {
    testWidgets('goes to the previous step, by the button and the system', (
      tester,
    ) async {
      await start(tester);
      await toAccountStep(tester);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(onStep(OnboardingStep.numberFormat), isTrue);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(onStep(OnboardingStep.currency), isTrue);
    });
  });

  group('step 4, account', () {
    testWidgets('Start without an account goes on to step 7 as a guest', (
      tester,
    ) async {
      final app = await start(tester);
      await toAccountStep(tester);

      expect(
        find.text(
          'Your data stays on this phone until you choose to back it up.',
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'onboarding.continue');

      expect(onStep(OnboardingStep.consent), isTrue);
      expect(app.container.read(authStatusProvider), isA<SignedOut>());
    });

    testWidgets('a sign-in returns to onboarding at step 7', (tester) async {
      final app = await start(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? FakeHttpAdapter.json(tokenPairJson(now: DateTime.now().toUtc()))
            : null,
      );
      await toAccountStep(tester);

      await tapKey(tester, 'onboarding.signIn');
      await tester.enterText(key('signIn.email'), 'someone@example.com');
      await tester.enterText(key('signIn.password'), 'correct horse battery');
      await tapKey(tester, 'signIn.submit');

      expect(app.container.read(authStatusProvider), isA<SignedIn>());
      expect(onStep(OnboardingStep.consent), isTrue);
    });

    testWidgets('Create account opens its screen', (tester) async {
      await start(tester);
      await toAccountStep(tester);

      await tapKey(tester, 'onboarding.createAccount');

      expect(key('createAccount.email'), findsOneWidget);
    });

    testWidgets('signed in already: who, and Continue', (tester) async {
      await start(tester, signedIn: true);
      await toAccountStep(tester);

      expect(find.textContaining('someone@example.com'), findsOneWidget);
      expect(key('onboarding.signIn'), findsNothing);
      await tapKey(tester, 'onboarding.continue');
      expect(onStep(OnboardingStep.consent), isTrue);
    });
  });

  group('step 7, help improve the app', () {
    Future<AccountApp> atConsent(WidgetTester tester) async {
      final app = await start(tester);
      await toAccountStep(tester);
      await tapKey(tester, 'onboarding.continue');
      return app;
    }

    testWidgets('has no Skip: No, thanks is the way past it', (tester) async {
      await atConsent(tester);

      expect(key('onboarding.skip'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(
        find.text('Never amounts, notes, names or messages.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Crash reports are on to help fix bugs; you can turn them off in '
          'Settings.',
        ),
        findsOneWidget,
      );
    });

    for (final (answer, granted) in [('yes', true), ('no', false)]) {
      testWidgets('$answer: one consent record, the setting, then Home', (
        tester,
      ) async {
        final app = await atConsent(tester);

        await tapKey(tester, 'onboarding.consent.$answer');

        final db = app.container.read(appDatabaseProvider);
        final records = (await tester.runAsync(
          () => db.select(db.consentRecords).get(),
        ))!;
        expect(records.single.granted, granted);
        expect(records.single.feature, 'analytics');
        expect(records.single.policyVersion, 'draft-2026-12');
        expect(records.single.userId, testLocalOwnerId);
        expect(app.container.read(analyticsConsentProvider), granted);
        final saved = await kv(tester, app);
        expect(saved[SettingsKeys.analytics], '$granted');
        expect(saved[SettingsKeys.onboardingCompletedAt], isNotNull);
        expect(app.container.read(onboardingCompletedProvider), isTrue);
        expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
      });
    }
  });
}
