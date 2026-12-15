import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/fake_google.dart';
import '../../helpers/test_app.dart';

/// Where the app goes after a sign-in, and after the session ends (stop C,
/// F4 and F5): back to the screen that opened the sign-in, never to a screen
/// in between, and never to an account screen of a session that ended.
void main() {
  const otherUserId = '0197a5c0-2222-7000-8000-000000000002';
  const email = 'someone@example.com';
  const password = 'correct horse battery';
  const typed = 'typed but never sent';

  String link(String page) =>
      'http://localhost:8080/$page#u=$testUserId&t=Link_Token-0123456789';

  Finder key(String key) => find.byKey(Key(key));

  Future<void> tapKey(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  /// The pages from the bottom of the stack to the top, tabs included.
  List<String> stack(AccountApp app) {
    List<String> pages(List<RouteMatchBase> matches) => [
      for (final match in matches)
        if (match is ShellRouteMatch)
          ...pages(match.matches)
        else
          match.matchedLocation,
    ];
    return pages(
      app.container
          .read(appRouterProvider)
          .routerDelegate
          .currentConfiguration
          .matches,
    );
  }

  const account = [Routes.more, Routes.settings, Routes.account];

  /// The app with Google; every sign-in starts a session of [signInAs].
  Future<AccountApp> pump(
    WidgetTester tester, {
    bool signedIn = false,
    bool emailVerified = true,
    String signInAs = testUserId,
    ResponseBody? Function(RequestOptions request)? respond,
  }) => pumpAccountApp(
    tester,
    signedIn: signedIn,
    me: meJson(emailVerified: emailVerified),
    overrides: [googleIdTokensProvider.overrideWithValue(FakeGoogleIdTokens())],
    respond: (request) =>
        respond?.call(request) ??
        switch (request.path) {
          '/v1/auth/login' || '/v1/auth/google' => FakeHttpAdapter.json(
            tokenPairJson(now: DateTime.now().toUtc(), userId: signInAs),
          ),
          _ => null,
        },
  );

  /// From Settings, the way a user gets to Account.
  Future<void> openAccount(WidgetTester tester) async {
    await tab(tester, 'More');
    await tapKey(tester, 'more.settings');
    await tapKey(tester, 'settings.account');
  }

  Future<void> signInWithPassword(WidgetTester tester) async {
    await tester.enterText(key('signIn.email'), email);
    await tester.enterText(key('signIn.password'), password);
    await tapKey(tester, 'signIn.submit');
  }

  final signIns = <String, Future<void> Function(WidgetTester)>{
    'password': signInWithPassword,
    'Google': (tester) => tapKey(tester, 'google.continue'),
  };

  /// From Sign in: Forgot password, Check your email, then the reset link
  /// pasted and used, up to its Sign in button.
  Future<void> resetFromSignIn(WidgetTester tester) async {
    await tapKey(tester, 'signIn.forgot');
    await tester.enterText(key('forgotPassword.email'), email);
    await tapKey(tester, 'forgotPassword.submit');
    await tapKey(tester, 'checkEmail.paste');
    await tester.enterText(key('pasteLink.field'), link('reset-password'));
    await tapKey(tester, 'pasteLink.open');
    await tester.enterText(key('emailLink.password'), password);
    await tapKey(tester, 'emailLink.submit');
    await tapKey(tester, 'emailLink.signIn');
  }

  group('a sign-in closes every screen of its chain', () {
    for (final MapEntry(key: method, value: signIn) in signIns.entries) {
      testWidgets('F4: Account, Sign in, Check your email, the pasted reset '
          'link, Sign in again ($method) ends on Account', (tester) async {
        final app = await pump(tester);
        await openAccount(tester);
        await tapKey(tester, 'account.signIn');
        await resetFromSignIn(tester);

        await signIn(tester);

        expect(stack(app), account);
        expect(key('account.signOut'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(key('settings.account'), findsOneWidget);
      });

      testWidgets('back to "Your data is set aside" ($method)', (tester) async {
        final app = await pump(tester);
        await app.go(tester, Routes.restoreFromAccount);
        await tapKey(tester, 'restoreFromAccount.signIn');
        await resetFromSignIn(tester);

        await signIn(tester);

        expect(stack(app), [Routes.restoreFromAccount]);
        expect(key('restoreFromAccount.signedIn'), findsOneWidget);
      });
    }

    testWidgets("Create account's own sign-in goes back too", (tester) async {
      final app = await pump(tester);
      await openAccount(tester);
      await tapKey(tester, 'account.create');
      await tester.enterText(key('createAccount.email'), email);
      await tester.enterText(key('createAccount.password'), password);
      await tapKey(tester, 'createAccount.submit');

      expect(stack(app), account);
      expect(key('account.signOut'), findsOneWidget);
    });

    testWidgets('with no screen under it, Home', (tester) async {
      final app = await pump(tester);
      await app.go(tester, Routes.signIn);
      await resetFromSignIn(tester);
      await signInWithPassword(tester);

      expect(stack(app), [Routes.home]);
    });

    testWidgets('never back to "This account was deleted"', (tester) async {
      final app = await pump(
        tester,
        signedIn: true,
        respond: (request) => request.path == '/v1/auth/refresh'
            ? problemBody(401, 'auth_account_deactivated')
            : null,
      );
      await tapKey(tester, 'accountDeleted.close');
      await tapKey(tester, 'accountNotice.deletedMore');
      await tapKey(tester, 'accountDeleted.forgot');
      await tester.enterText(key('forgotPassword.email'), email);
      await tapKey(tester, 'forgotPassword.submit');
      await tapKey(tester, 'checkEmail.signIn');
      await signInWithPassword(tester);

      expect(stack(app), [Routes.home]);
    });
  });

  group(
    'verify_requires_sign_in comes back to the link and tries it again',
    () {
      Future<AccountApp> openVerify(WidgetTester tester) async {
        final app = await pump(
          tester,
          respond: (request) =>
              request.path == '/v1/auth/email/verify' &&
                  !request.headers.containsKey('Authorization')
              ? fieldProblem('token', 'verify_requires_sign_in')
              : null,
        );
        await openAccount(tester);
        await app.push(tester, Routes.pasteLink);
        await tester.enterText(key('pasteLink.field'), link('verify-email'));
        await tapKey(tester, 'pasteLink.open');
        await tapKey(tester, 'emailLink.signInFirst');
        return app;
      }

      void expectVerified(AccountApp app) {
        expect(key('emailLink.done'), findsOneWidget);
        expect(stack(app), [...account, '/verify-email']);
        final calls = app.to('/v1/auth/email/verify');
        expect(calls, hasLength(2));
        expect(calls.last.headers['Authorization'], startsWith('Bearer '));
      }

      for (final MapEntry(key: method, value: signIn) in signIns.entries) {
        testWidgets('after $method', (tester) async {
          final app = await openVerify(tester);
          await signIn(tester);
          expectVerified(app);
        });

        testWidgets('after a reset on the way ($method)', (tester) async {
          final app = await openVerify(tester);
          await resetFromSignIn(tester);
          await signIn(tester);
          expectVerified(app);
        });
      }

      testWidgets('after Create account', (tester) async {
        final app = await openVerify(tester);
        await tapKey(tester, 'signIn.create');
        await tester.enterText(key('createAccount.email'), email);
        await tester.enterText(key('createAccount.password'), password);
        await tapKey(tester, 'createAccount.submit');
        expectVerified(app);
      });

      testWidgets('going back without signing in tries nothing', (
        tester,
      ) async {
        final app = await openVerify(tester);
        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(app.to('/v1/auth/email/verify'), hasLength(1));
        expect(key('emailLink.signInFirst'), findsOneWidget);
      });
    },
  );

  group('when the session ends, the screens under Account close', () {
    /// The fifth wrong password on Change password, with a new one typed.
    Future<AccountApp> endOnChangePassword(WidgetTester tester) async {
      final app = await pump(
        tester,
        signedIn: true,
        signInAs: otherUserId,
        respond: (request) => switch (request.path) {
          '/v1/auth/reauth' => problemBody(401, 'auth_session_revoked'),
          '/v1/me'
              when request.headers['Authorization'] ==
                  'Bearer access-token-9' =>
            FakeHttpAdapter.json(
              meJson(id: otherUserId, email: 'other@example.com'),
            ),
          '/v1/auth/login' || '/v1/auth/google' => FakeHttpAdapter.json(
            tokenPairJson(
              n: 9,
              now: DateTime.now().toUtc(),
              userId: otherUserId,
            ),
          ),
          _ => null,
        },
      );
      await openAccount(tester);
      await tapKey(tester, 'account.password');
      await tester.enterText(key('changePassword.password'), typed);
      await tapKey(tester, 'changePassword.submit');
      await tester.enterText(key('reauth.password'), 'the fifth wrong one');
      await tapKey(tester, 'reauth.confirm');
      return app;
    }

    for (final MapEntry(key: method, value: signIn) in signIns.entries) {
      testWidgets('F5: another account signs in ($method): no Change password, '
          'no typed password', (tester) async {
        final app = await endOnChangePassword(tester);

        // Account stays, signed out, and says what happened.
        expect(stack(app), account);
        expect(find.byType(BottomSheet), findsNothing);
        expect(key('accountNotice.sessionEnded'), findsOneWidget);

        await tapKey(tester, 'account.signIn');
        await signIn(tester);

        expect(stack(app), account);
        expect(find.textContaining('other@example.com'), findsOneWidget);
        expect(find.text(typed, skipOffstage: false), findsNothing);
        await tapKey(tester, 'account.password');
        final field = tester.widget<PasswordField>(
          key('changePassword.password'),
        );
        expect(field.controller.text, isEmpty);
      });
    }

    const screens = {
      'account.password': Routes.changePassword,
      'account.changeEmail': Routes.changeEmail,
      'account.google': Routes.googleAccount,
      'account.sessions': Routes.sessions,
      'account.delete': Routes.deleteAccount,
    };
    for (final MapEntry(key: row, value: route) in screens.entries) {
      testWidgets('$route closes', (tester) async {
        final app = await pump(
          tester,
          signedIn: true,
          respond: (request) => request.path == '/v1/sessions'
              ? FakeHttpAdapter.json(<Object>[])
              : null,
        );
        await openAccount(tester);
        await tapKey(tester, row);
        expect(stack(app), [...account, route]);

        await app.container
            .read(authSessionProvider)
            .signOut(SignOutReason.sessionEnded);
        await tester.pumpAndSettle();

        expect(stack(app), account);
        expect(key('accountNotice.sessionEnded'), findsOneWidget);
        expect(key('account.signIn'), findsOneWidget);
      });
    }

    testWidgets('an open re-auth sheet closes with its screen', (tester) async {
      final app = await pump(tester, signedIn: true);
      await openAccount(tester);
      await tapKey(tester, 'account.delete');
      await tapKey(tester, 'deleteAccount.submit');
      expect(find.byType(BottomSheet), findsOneWidget);

      await app.container
          .read(authSessionProvider)
          .signOut(SignOutReason.sessionEnded);
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(stack(app), account);
    });

    testWidgets('in a tab that is not open, too', (tester) async {
      final app = await pump(tester, signedIn: true, signInAs: otherUserId);
      await openAccount(tester);
      await tapKey(tester, 'account.password');
      await tester.enterText(key('changePassword.password'), typed);
      await tab(tester, 'Home');

      await app.container
          .read(authSessionProvider)
          .signOut(SignOutReason.sessionEnded);
      await tester.pumpAndSettle();
      // What was typed is gone at once, not when the tab opens.
      expect(find.text(typed, skipOffstage: false), findsNothing);

      await tester.tap(
        find.descendant(
          of: key('accountNotice.sessionEnded'),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();
      await signInWithPassword(tester);
      expect(stack(app), [Routes.home]);

      await tab(tester, 'More');
      expect(stack(app), account);
      expect(key('changePassword.password'), findsNothing);
    });

    testWidgets('under a pasted link that ended it, too', (tester) async {
      final app = await pump(tester, signedIn: true, emailVerified: false);
      await openAccount(tester);
      await tapKey(tester, 'account.password');
      await tapKey(tester, 'accountNotice.paste');
      await tester.enterText(key('pasteLink.field'), link('reset-password'));
      await tapKey(tester, 'pasteLink.open');
      await tester.enterText(key('emailLink.password'), password);
      await tapKey(tester, 'emailLink.submit');
      expect(app.container.read(authStatusProvider), isA<SignedOut>());
      // The link's own screen stays, and says it's done.
      expect(key('emailLink.done'), findsOneWidget);

      await tapKey(tester, 'emailLink.signIn');
      await signInWithPassword(tester);

      expect(stack(app), account);
      expect(key('account.signOut'), findsOneWidget);
    });

    testWidgets('a deleted account: its own screen, then Account signed out', (
      tester,
    ) async {
      final app = await pump(
        tester,
        signedIn: true,
        respond: (request) => switch (request.path) {
          '/v1/auth/reauth' => FakeHttpAdapter.json({
            'reauthToken': 'reauth-1',
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String(),
          }),
          _ => null,
        },
      );
      await openAccount(tester);
      await tapKey(tester, 'account.delete');
      await tapKey(tester, 'deleteAccount.submit');
      await tester.enterText(key('reauth.password'), password);
      await tapKey(tester, 'reauth.confirm');

      expect(key('accountDeleted.notice'), findsOneWidget);
      expect(stack(app), [...account, Routes.accountDeleted]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('accountNotice.deleted'), findsOneWidget);
      expect(key('account.signIn'), findsOneWidget);
    });
  });
}
