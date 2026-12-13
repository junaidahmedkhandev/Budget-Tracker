import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/test_app.dart';

/// Sign in, Create account, Forgot password and Check your email (2C plan
/// §2). No account enumeration (PLAN §10.2): apart from the automatic
/// sign-in after Create account (the accepted leak), every screen reads the
/// same whether or not the address has an account.
void main() {
  const email = 'someone@example.com';
  const password = 'correct horse battery';

  Future<void> enter(WidgetTester tester, String key, String text) =>
      tester.enterText(find.byKey(Key(key)), text);

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  /// Every text on screen, for comparing two runs.
  List<String> screenTexts(WidgetTester tester) => [
    for (final widget in tester.widgetList<Text>(find.byType(Text)))
      widget.data ?? widget.textSpan?.toPlainText() ?? '',
  ];

  group('Sign in', () {
    testWidgets('signs in and goes Home', (tester) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? FakeHttpAdapter.json(tokenPairJson(now: DateTime.now().toUtc()))
            : null,
      );
      await app.go(tester, Routes.signIn);

      await enter(tester, 'signIn.email', ' $email ');
      await enter(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      final login = app.to('/v1/auth/login').single;
      expect((login.data as Map)['email'], email);
      expect((login.data as Map)['password'], password);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
      expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    });

    testWidgets('asks for both fields before sending', (tester) async {
      final app = await pumpAccountApp(tester);
      await app.go(tester, Routes.signIn);

      await tapKey(tester, 'signIn.submit');

      expect(find.text('Fill this in.'), findsNWidgets(2));
      expect(app.to('/v1/auth/login'), isEmpty);
    });

    testWidgets('wrong credentials say only that', (tester) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? problemBody(401, 'auth_invalid_credentials')
            : null,
      );
      await app.go(tester, Routes.signIn);

      await enter(tester, 'signIn.email', email);
      await enter(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      expect(find.byKey(const Key('signIn.failure')), findsOneWidget);
      expect(
        find.textContaining("email or password isn't right"),
        findsOneWidget,
      );
      expect(app.container.read(authStatusProvider), isA<SignedOut>());
    });

    testWidgets('a 429 counts down, then lets the form be sent', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? problemBody(
                429,
                'rate_limited',
                headers: {
                  'retry-after': ['3'],
                },
              )
            : null,
      );
      await app.go(tester, Routes.signIn);
      await enter(tester, 'signIn.email', email);
      await enter(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      expect(find.text('Try again in 3 seconds'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Try again in 2 seconds'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(find.text('Sign in'), findsWidgets);
    });

    testWidgets('offline keeps the form and says so', (tester) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              )
            : null,
      );
      await app.go(tester, Routes.signIn);
      await enter(tester, 'signIn.email', email);
      await enter(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      expect(find.byKey(const Key('signIn.failure')), findsOneWidget);
      expect(find.text(email), findsOneWidget);
    });

    testWidgets('field codes show under their fields', (tester) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? fieldProblem('email', 'email_invalid')
            : null,
      );
      await app.go(tester, Routes.signIn);
      await enter(tester, 'signIn.email', 'not-an-address');
      await enter(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      expect(find.byKey(const Key('signIn.failure')), findsNothing);
      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('signIn.email')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.decoration?.errorText, isNotNull);
    });

    testWidgets('the password field keeps the keyboard from learning', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester);
      await app.go(tester, Routes.signIn);

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('signIn.password')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.obscureText, isTrue);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.enableIMEPersonalizedLearning, isFalse);
    });
  });

  group('Create account', () {
    Future<AccountApp> openCreate(
      WidgetTester tester, {
      required ResponseBody Function() login,
      ResponseBody Function()? register,
      Map<String, Object?>? me,
    }) async {
      final app = await pumpAccountApp(
        tester,
        me: me,
        respond: (request) => switch (request.path) {
          '/v1/auth/register' => register?.call() ?? FakeHttpAdapter.empty(202),
          '/v1/auth/login' => login(),
          _ => null,
        },
      );
      await app.go(tester, Routes.createAccount);
      return app;
    }

    testWidgets('a new account signs in and lands Home with the banner', (
      tester,
    ) async {
      final app = await openCreate(
        tester,
        me: meJson(emailVerified: false),
        login: () =>
            FakeHttpAdapter.json(tokenPairJson(now: DateTime.now().toUtc())),
      );

      await enter(tester, 'createAccount.email', email);
      await enter(tester, 'createAccount.password', password);
      await tapKey(tester, 'createAccount.submit');

      final register = app.to('/v1/auth/register').single.data as Map;
      expect(register['email'], email);
      expect(register['password'], password);
      expect(app.to('/v1/auth/login'), hasLength(1));
      expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
      // The profile arrives with the session: not confirmed yet.
      expect(find.byKey(const Key('accountNotice.verify')), findsOneWidget);
    });

    testWidgets('the live rule counts and refuses a short password', (
      tester,
    ) async {
      final app = await openCreate(
        tester,
        login: () => FakeHttpAdapter.empty(500),
      );

      await enter(tester, 'createAccount.password', 'short');
      await tester.pump();
      expect(find.text('10 to 128 characters. You have 5.'), findsOneWidget);

      await enter(tester, 'createAccount.email', email);
      await tapKey(tester, 'createAccount.submit');
      expect(app.to('/v1/auth/register'), isEmpty);
    });

    testWidgets('a server password code shows under the password', (
      tester,
    ) async {
      final app = await openCreate(
        tester,
        register: () => fieldProblem('password', 'password_breached'),
        login: () => FakeHttpAdapter.empty(500),
      );

      await enter(tester, 'createAccount.email', email);
      await enter(tester, 'createAccount.password', password);
      await tapKey(tester, 'createAccount.submit');

      expect(app.to('/v1/auth/login'), isEmpty);
      expect(find.widgetWithText(AppBar, 'Check your email'), findsNothing);
      expect(find.byKey(const Key('createAccount.failure')), findsNothing);
    });

    testWidgets(
      'a refused automatic sign-in opens Check your email, the same for '
      'every reason',
      (tester) async {
        final runs = <List<String>>[];
        for (final login in <ResponseBody Function()>[
          () => problemBody(401, 'auth_invalid_credentials'),
          () => problemBody(401, 'auth_account_deactivated'),
          () => problemBody(
            429,
            'rate_limited',
            headers: {
              'retry-after': ['20'],
            },
          ),
          () => problemBody(409, 'auth_sign_in_conflict'),
        ]) {
          final app = await openCreate(tester, login: login);
          await enter(tester, 'createAccount.email', email);
          await enter(tester, 'createAccount.password', password);
          await tapKey(tester, 'createAccount.submit');

          expect(find.widgetWithText(AppBar, 'Check your email'), findsOne);
          expect(app.container.read(authStatusProvider), isA<SignedOut>());
          runs.add(screenTexts(tester));
          await tester.pumpWidget(const SizedBox());
        }
        for (final run in runs.skip(1)) {
          expect(run, runs.first);
        }
        // No lifetime is promised: the email itself says it.
        for (final text in runs.first) {
          expect(text, isNot(contains('24')));
          expect(text.toLowerCase(), isNot(contains('hour')));
        }
      },
    );
  });

  group('Forgot password', () {
    testWidgets('sends the address and opens Check your email', (tester) async {
      final app = await pumpAccountApp(tester);
      await app.go(tester, Routes.forgotPassword);

      await enter(tester, 'forgotPassword.email', email);
      await tapKey(tester, 'forgotPassword.submit');

      expect(app.to('/v1/auth/password/forgot').single.data, {'email': email});
      expect(find.widgetWithText(AppBar, 'Check your email'), findsOneWidget);
      for (final text in screenTexts(tester)) {
        expect(text.toLowerCase(), isNot(contains('hour')));
      }
    });

    testWidgets('reads the same for any two addresses, 429 included', (
      tester,
    ) async {
      List<String> texts(WidgetTester tester, String address) => [
        for (final text in screenTexts(tester))
          text.replaceAll(address, '<email>'),
      ];

      for (final status in [202, 429]) {
        final runs = <List<String>>[];
        for (final address in ['has.account@example.com', 'no@example.org']) {
          final app = await pumpAccountApp(
            tester,
            respond: (request) =>
                request.path == '/v1/auth/password/forgot' && status == 429
                ? problemBody(
                    429,
                    'rate_limited',
                    headers: {
                      'retry-after': ['20'],
                    },
                  )
                : null,
          );
          await app.go(tester, Routes.forgotPassword);
          await enter(tester, 'forgotPassword.email', address);
          await tapKey(tester, 'forgotPassword.submit');
          runs.add(texts(tester, address));
          await tester.pumpWidget(const SizedBox());
        }
        expect(runs.last, runs.first, reason: '$status');
      }
    });
  });

  group('Check your email', () {
    Future<AccountApp> openFromForgot(
      WidgetTester tester, {
      ResponseBody? Function(RequestOptions request)? respond,
    }) async {
      final app = await pumpAccountApp(tester, respond: respond);
      await app.go(tester, Routes.forgotPassword);
      await enter(tester, 'forgotPassword.email', email);
      await tapKey(tester, 'forgotPassword.submit');
      return app;
    }

    testWidgets('Send again asks the same endpoint again', (tester) async {
      final app = await openFromForgot(tester);

      await tapKey(tester, 'checkEmail.sendAgain');

      expect(app.to('/v1/auth/password/forgot'), hasLength(2));
      expect(
        find.text(
          'Asked again. If an email is sent, it arrives in a few '
          'minutes.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('after sign-up, Send again resends the verify link', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? problemBody(401, 'auth_invalid_credentials')
            : null,
      );
      await app.go(tester, Routes.createAccount);
      await enter(tester, 'createAccount.email', email);
      await enter(tester, 'createAccount.password', password);
      await tapKey(tester, 'createAccount.submit');

      await tapKey(tester, 'checkEmail.sendAgain');

      expect(app.to('/v1/auth/email/resend').single.data, {'email': email});
    });

    testWidgets('a 429 on Send again counts down', (tester) async {
      var forgot = 0;
      await openFromForgot(
        tester,
        respond: (request) =>
            request.path == '/v1/auth/password/forgot' && ++forgot > 1
            ? problemBody(
                429,
                'rate_limited',
                headers: {
                  'retry-after': ['5'],
                },
              )
            : null,
      );

      await tapKey(tester, 'checkEmail.sendAgain');

      expect(find.text('Try again in 5 seconds'), findsOneWidget);
      expect(find.byKey(const Key('checkEmail.failure')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the address is shown as one left-to-right run', (
      tester,
    ) async {
      await openFromForgot(tester);

      expect(find.textContaining('\u2066$email\u2069'), findsOneWidget);
    });
  });

  testWidgets('the screens are translated and right to left in Urdu', (
    tester,
  ) async {
    final app = await pumpAccountApp(
      tester,
      settings: {SettingsKeys.language: AppLocales.urdu.languageCode},
    );
    for (final route in [
      Routes.signIn,
      Routes.createAccount,
      Routes.forgotPassword,
      Routes.checkEmail,
      Routes.pasteLink,
    ]) {
      await app.go(tester, route);
      expect(
        Directionality.of(tester.element(find.byType(AppBar).last)),
        TextDirection.rtl,
        reason: route,
      );
      expect(tester.takeException(), isNull, reason: route);
    }
    await app.go(tester, Routes.signIn);
    expect(find.text('پاس ورڈ بھول گئے'), findsOneWidget);
  });
}
