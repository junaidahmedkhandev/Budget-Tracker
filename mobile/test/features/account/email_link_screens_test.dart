import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/test_app.dart';

/// The five email-link screens, "Paste the link", and the router's link
/// capture (2C plan §2.1, owner's additions a and b).
void main() {
  const token = 'Link_Token-0123456789';
  const base = 'http://localhost:8080';
  const newPassword = 'a new password 9';

  String url(String page, {String userId = testUserId}) =>
      '$base/$page#u=$userId&t=$token';

  /// Opens [location] as Android delivers a deep link to a running app.
  Future<void> openDeepLink(WidgetTester tester, String location) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {
          'location': location,
          'state': null,
        }),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  String location(AccountApp app) => app.container
      .read(appRouterProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  ResponseBody? Function(RequestOptions) answer(
    String path,
    ResponseBody Function() body,
  ) =>
      (request) => request.path == path ? body() : null;

  group('the router', () {
    for (final (form, incoming) in [
      ('a whole URL', url('reset-password')),
      ('a path-only location', '/reset-password#u=$testUserId&t=$token'),
    ]) {
      testWidgets('takes $form at a cold start (the initial route)', (
        tester,
      ) async {
        tester.platformDispatcher.defaultRouteNameTestValue = incoming;
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        final app = await pumpAccountApp(tester);

        expect(location(app), '/reset-password');
        await tester.enterText(
          find.byKey(const Key('emailLink.password')),
          newPassword,
        );
        await tapKey(tester, 'emailLink.submit');
        expect(
          (app.to('/v1/auth/password/reset').single.data as Map)['token'],
          token,
        );
      });

      testWidgets('takes $form while running (pushRouteInformation)', (
        tester,
      ) async {
        final app = await pumpAccountApp(tester);

        await openDeepLink(tester, incoming);

        expect(location(app), '/reset-password');
        await tester.enterText(
          find.byKey(const Key('emailLink.password')),
          newPassword,
        );
        await tapKey(tester, 'emailLink.submit');
        expect(
          (app.to('/v1/auth/password/reset').single.data as Map)['token'],
          token,
        );
      });
    }

    testWidgets('keeps only the bare path of a deep link', (tester) async {
      final app = await pumpAccountApp(tester);

      await openDeepLink(tester, url('reset-password'));

      expect(location(app), '/reset-password');
      expect(find.byKey(const Key('emailLink.password')), findsOneWidget);
    });

    testWidgets('a bare link page offers to paste the link', (tester) async {
      final app = await pumpAccountApp(tester);

      await app.go(tester, EmailLinkPage.verifyEmail.route);

      expect(
        find.text(
          "This link isn't complete. Copy the whole link from the email and "
          'paste it.',
        ),
        findsOneWidget,
      );
      expect(app.to('/v1/auth/email/verify'), isEmpty);
      await tapKey(tester, 'emailLink.paste');
      expect(find.byKey(const Key('pasteLink.field')), findsOneWidget);
    });
  });

  group('verify', () {
    testWidgets('runs at once, signed out, and says it is done', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester);

      await openDeepLink(tester, url('verify-email'));

      final request = app.to('/v1/auth/email/verify').single;
      expect(request.data, {'userId': testUserId, 'token': token});
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
      await tapKey(tester, 'emailLink.continue');
      expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    });

    testWidgets('signed in to the account, sends the session', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true);

      await openDeepLink(tester, url('verify-email'));

      expect(
        app.to('/v1/auth/email/verify').single.headers['Authorization'],
        startsWith('Bearer '),
      );
    });

    testWidgets(
      'verify_requires_sign_in offers Sign in, then tries again signed in',
      (tester) async {
        final app = await pumpAccountApp(
          tester,
          respond: (request) => switch (request.path) {
            '/v1/auth/email/verify'
                when !request.headers.containsKey('Authorization') =>
              fieldProblem('token', 'verify_requires_sign_in'),
            '/v1/auth/login' => FakeHttpAdapter.json(
              tokenPairJson(now: DateTime.now().toUtc()),
            ),
            _ => null,
          },
        );
        await openDeepLink(tester, url('verify-email'));

        expect(find.byKey(const Key('emailLink.forgot')), findsOneWidget);
        await tapKey(tester, 'emailLink.signInFirst');
        await tester.enterText(
          find.byKey(const Key('signIn.email')),
          'someone@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('signIn.password')),
          'correct horse battery',
        );
        await tapKey(tester, 'signIn.submit');

        final [first, second] = app.to('/v1/auth/email/verify');
        expect(first.headers.containsKey('Authorization'), isFalse);
        expect(second.headers['Authorization'], startsWith('Bearer '));
        expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
      },
    );

    testWidgets('an expired link offers no retry', (tester) async {
      await pumpAccountApp(
        tester,
        respond: answer(
          '/v1/auth/email/verify',
          () => fieldProblem('token', 'token_invalid'),
        ),
      );

      await openDeepLink(tester, url('verify-email'));

      expect(
        find.text(lookupAppLocalizations(AppLocales.english).linkVerifyRefused),
        findsOneWidget,
      );
      expect(find.byKey(const Key('emailLink.submit')), findsNothing);
    });

    testWidgets('offline offers to try again', (tester) async {
      var calls = 0;
      final app = await pumpAccountApp(
        tester,
        respond: (request) =>
            request.path == '/v1/auth/email/verify' && ++calls == 1
            ? throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              )
            : null,
      );
      await openDeepLink(tester, url('verify-email'));

      await tapKey(tester, 'emailLink.submit');

      expect(app.to('/v1/auth/email/verify'), hasLength(2));
      expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
    });
  });

  group('reset', () {
    testWidgets('checks the password, saves it, then offers Sign in', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester);
      await openDeepLink(tester, url('reset-password'));

      await tester.enterText(find.byKey(const Key('emailLink.password')), 'x');
      await tapKey(tester, 'emailLink.submit');
      expect(app.to('/v1/auth/password/reset'), isEmpty);

      await tester.enterText(
        find.byKey(const Key('emailLink.password')),
        newPassword,
      );
      await tapKey(tester, 'emailLink.submit');

      expect(app.to('/v1/auth/password/reset').single.data, {
        'userId': testUserId,
        'token': token,
        'newPassword': newPassword,
      });
      await tapKey(tester, 'emailLink.signIn');
      expect(find.byKey(const Key('signIn.email')), findsOneWidget);
    });

    testWidgets('signs this device out when it was that account', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.container.read(authSessionProvider).load();
      await openDeepLink(tester, url('reset-password'));

      await tester.enterText(
        find.byKey(const Key('emailLink.password')),
        newPassword,
      );
      await tapKey(tester, 'emailLink.submit');

      expect(app.container.read(authStatusProvider), isA<SignedOut>());
    });

    testWidgets('an expired link offers Forgot password', (tester) async {
      await pumpAccountApp(
        tester,
        respond: answer(
          '/v1/auth/password/reset',
          () => fieldProblem('token', 'token_invalid'),
        ),
      );
      await openDeepLink(tester, url('reset-password'));
      await tester.enterText(
        find.byKey(const Key('emailLink.password')),
        newPassword,
      );
      await tapKey(tester, 'emailLink.submit');

      await tapKey(tester, 'emailLink.forgot');

      expect(find.byKey(const Key('forgotPassword.email')), findsOneWidget);
    });
  });

  testWidgets('confirm runs at once', (tester) async {
    final app = await pumpAccountApp(tester);

    await openDeepLink(tester, url('confirm-email'));

    expect(app.to('/v1/me/email/confirm'), hasLength(1));
    expect(
      find.text(
        'Your new email address is confirmed. Use it to sign in from now on.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('confirm shows a taken address', (tester) async {
    await pumpAccountApp(
      tester,
      respond: answer(
        '/v1/me/email/confirm',
        () => problemBody(409, 'email_address_taken'),
      ),
    );

    await openDeepLink(tester, url('confirm-email'));

    expect(find.byKey(const Key('emailLink.failure')), findsOneWidget);
  });

  testWidgets('revert waits for the tap, then signs the account out', (
    tester,
  ) async {
    final app = await pumpAccountApp(tester, signedIn: true);
    await app.container.read(authSessionProvider).load();
    await openDeepLink(tester, url('revert-email'));
    expect(app.to('/v1/me/email/revert'), isEmpty);

    await tapKey(tester, 'emailLink.submit');

    expect(app.to('/v1/me/email/revert'), hasLength(1));
    expect(app.container.read(authStatusProvider), isA<SignedOut>());
    expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
  });

  testWidgets('restore saves a new password', (tester) async {
    final app = await pumpAccountApp(tester);
    await openDeepLink(tester, url('restore-account'));

    await tester.enterText(
      find.byKey(const Key('emailLink.password')),
      newPassword,
    );
    await tapKey(tester, 'emailLink.submit');

    expect(
      (app.to('/v1/auth/account/restore').single.data as Map)['newPassword'],
      newPassword,
    );
    expect(find.byKey(const Key('emailLink.signIn')), findsOneWidget);
  });

  group('a link that failed always has a way on (stop C, F3)', () {
    final en = lookupAppLocalizations(AppLocales.english);
    final ur = lookupAppLocalizations(AppLocales.urdu);

    const paths = {
      EmailLinkPage.verifyEmail: '/v1/auth/email/verify',
      EmailLinkPage.resetPassword: '/v1/auth/password/reset',
      EmailLinkPage.confirmEmail: '/v1/me/email/confirm',
      EmailLinkPage.revertEmail: '/v1/me/email/revert',
      EmailLinkPage.restoreAccount: '/v1/auth/account/restore',
    };

    /// Opens [page]'s link, and sends it when that takes a tap. [code] is
    /// the answer: the token's own code, or null for no connection.
    Future<AccountApp> openFailed(
      WidgetTester tester,
      EmailLinkPage page, {
      String? code = 'token_invalid',
      bool signedIn = false,
      bool emailVerified = true,
      Map<String, String> settings = const {},
    }) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: signedIn,
        me: meJson(emailVerified: emailVerified),
        settings: settings,
        respond: (request) => request.path != paths[page]
            ? null
            : code != null
            ? fieldProblem('token', code)
            : throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              ),
      );
      await openDeepLink(tester, url(page.path));
      if (find.byKey(const Key('emailLink.password')).evaluate().isNotEmpty) {
        await tester.enterText(
          find.byKey(const Key('emailLink.password')),
          newPassword,
        );
      }
      if (find.byKey(const Key('emailLink.submit')).evaluate().isNotEmpty &&
          find.byKey(const Key('emailLink.failure')).evaluate().isEmpty) {
        await tapKey(tester, 'emailLink.submit');
      }
      return app;
    }

    Finder key(String name) => find.byKey(Key('emailLink.$name'));

    for (final page in EmailLinkPage.values) {
      testWidgets('${page.path}: refused, it says what to do, and Continue '
          'goes Home', (tester) async {
        final app = await openFailed(tester, page);

        final texts = {
          EmailLinkPage.verifyEmail: en.linkVerifyRefused,
          EmailLinkPage.resetPassword: en.linkResetRefused,
          EmailLinkPage.confirmEmail: en.linkConfirmEmailRefused,
          EmailLinkPage.revertEmail: en.linkRevertRefused,
          EmailLinkPage.restoreAccount: en.linkRestoreRefused,
        };
        expect(find.text(texts[page]!), findsOneWidget);
        // Nothing sends the dead link again.
        expect(key('submit'), findsNothing);
        expect(key('password'), findsNothing);
        expect(
          key('forgot'),
          page == EmailLinkPage.resetPassword ||
                  page == EmailLinkPage.restoreAccount
              ? findsOneWidget
              : findsNothing,
        );
        expect(key('resend'), findsNothing);

        await tapKey(tester, 'emailLink.continue');
        expect(location(app), Routes.home);
      });

      testWidgets('${page.path}: offline, it can be tried again or left', (
        tester,
      ) async {
        final app = await openFailed(tester, page, code: null);

        expect(find.text(en.errorNetworkUnavailable), findsOneWidget);
        expect(key('submit'), findsOneWidget);
        await tapKey(tester, 'emailLink.continue');
        expect(location(app), Routes.home);
      });
    }

    testWidgets('verify, signed in and not confirmed: sends the link again', (
      tester,
    ) async {
      final app = await openFailed(
        tester,
        EmailLinkPage.verifyEmail,
        signedIn: true,
        emailVerified: false,
      );

      expect(find.text(en.linkVerifyRefusedResend), findsOneWidget);
      await tapKey(tester, 'emailLink.resend');

      expect(app.to('/v1/auth/email/resend').single.data, {
        'email': 'someone@example.com',
      });
      expect(find.text(en.verifyLinkSent), findsOneWidget);
      expect(key('continue'), findsOneWidget);
    });

    testWidgets('verify, signed in and confirmed: nothing to send', (
      tester,
    ) async {
      await openFailed(tester, EmailLinkPage.verifyEmail, signedIn: true);

      expect(find.text(en.linkVerifyRefused), findsOneWidget);
      expect(key('resend'), findsNothing);
    });

    testWidgets('verify_requires_sign_in can be left too', (tester) async {
      final app = await openFailed(
        tester,
        EmailLinkPage.verifyEmail,
        code: 'verify_requires_sign_in',
      );

      expect(key('signInFirst'), findsOneWidget);
      await tapKey(tester, 'emailLink.continue');
      expect(location(app), Routes.home);
    });

    testWidgets('a link that arrived incomplete can be left', (tester) async {
      final app = await pumpAccountApp(tester);
      await openDeepLink(tester, '$base/verify-email');

      expect(key('paste'), findsOneWidget);
      await tapKey(tester, 'emailLink.continue');
      expect(location(app), Routes.home);
    });

    testWidgets('at a cold start, Continue goes Home', (tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = url(
        'revert-email',
      );
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      final app = await pumpAccountApp(
        tester,
        respond: answer(
          '/v1/me/email/revert',
          () => fieldProblem('token', 'token_invalid'),
        ),
      );
      await tapKey(tester, 'emailLink.submit');
      expect(find.text(en.linkRevertRefused), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);

      await tapKey(tester, 'emailLink.continue');
      expect(location(app), Routes.home);
    });

    test('the texts promise no lifetime, in either language', () {
      for (final l10n in [en, ur]) {
        for (final text in [
          l10n.linkVerifyRefused,
          l10n.linkVerifyRefusedResend,
          l10n.linkResetRefused,
          l10n.linkConfirmEmailRefused,
          l10n.linkRevertRefused,
          l10n.linkRestoreRefused,
        ]) {
          expect(text, isNot(matches(RegExp('[0-9۰-۹]'))));
          expect(text.toLowerCase(), isNot(contains('hour')));
        }
      }
    });
  });

  group('Paste the link', () {
    late List<MethodCall> clipboardCalls;
    String? clipboardText;

    setUp(() {
      clipboardCalls = [];
      clipboardText = null;
    });

    Future<AccountApp> openPaste(
      WidgetTester tester, {
      ResponseBody? Function(RequestOptions request)? respond,
    }) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          clipboardCalls.add(call);
          if (call.method == 'Clipboard.getData') {
            return clipboardText == null ? null : {'text': clipboardText};
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final app = await pumpAccountApp(tester, respond: respond);
      await app.go(tester, Routes.pasteLink);
      return app;
    }

    Iterable<MethodCall> reads() =>
        clipboardCalls.where((c) => c.method == 'Clipboard.getData');

    testWidgets('reads the clipboard only when Paste is tapped', (
      tester,
    ) async {
      clipboardText = url('reset-password');
      await openPaste(tester);
      expect(reads(), isEmpty);

      await tapKey(tester, 'pasteLink.paste');

      expect(reads(), hasLength(1));
      expect(find.text(url('reset-password')), findsOneWidget);
    });

    testWidgets('an empty clipboard says so', (tester) async {
      await openPaste(tester);

      await tapKey(tester, 'pasteLink.paste');

      expect(
        find.text("There's nothing to paste. Copy the link first."),
        findsOneWidget,
      );
    });

    testWidgets('the field keeps the keyboard from learning the link', (
      tester,
    ) async {
      await openPaste(tester);

      final field = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('pasteLink.field')),
          matching: find.byType(TextField),
        ),
      );
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.enableIMEPersonalizedLearning, isFalse);
      expect(field.autofillHints, isNull);
      expect(field.keyboardType, TextInputType.url);
    });

    testWidgets('refuses text that is not a link', (tester) async {
      final app = await openPaste(tester);

      await tester.enterText(
        find.byKey(const Key('pasteLink.field')),
        'https://example.com/other#u=1&t=2',
      );
      await tapKey(tester, 'pasteLink.open');

      expect(
        find.text(
          "That isn't a link from our emails. Copy the whole link and try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(location(app), Routes.pasteLink);
    });

    testWidgets('opens the link, then empties the clipboard after success', (
      tester,
    ) async {
      final app = await openPaste(tester);

      await tester.enterText(
        find.byKey(const Key('pasteLink.field')),
        ' <${url('verify-email')}> ',
      );
      await tapKey(tester, 'pasteLink.open');

      expect(location(app), '/verify-email');
      expect(app.to('/v1/auth/email/verify'), hasLength(1));
      expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
      expect(app.clipboard.clears, 1);
    });

    testWidgets('leaves the clipboard after a failure', (tester) async {
      final app = await openPaste(
        tester,
        respond: answer(
          '/v1/auth/password/reset',
          () => fieldProblem('token', 'token_invalid'),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('pasteLink.field')),
        url('reset-password'),
      );
      await tapKey(tester, 'pasteLink.open');
      await tester.enterText(
        find.byKey(const Key('emailLink.password')),
        newPassword,
      );
      await tapKey(tester, 'emailLink.submit');

      expect(find.byKey(const Key('emailLink.failure')), findsOneWidget);
      expect(app.clipboard.clears, 0);
    });

    testWidgets('a link from the email never touches the clipboard', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester);

      await openDeepLink(tester, url('verify-email'));

      expect(find.byKey(const Key('emailLink.done')), findsOneWidget);
      expect(app.clipboard.clears, 0);
    });
  });
}
