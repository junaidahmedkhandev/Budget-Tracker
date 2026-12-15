import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/fake_google.dart';
import '../../helpers/test_app.dart';

/// Google in the app (2C plan §2, push 5): Continue with Google, adding and
/// removing Google sign-in in Settings › Account, and re-auth with Google.
void main() {
  const password = 'my current password';
  const idToken = FakeGoogleIdTokens.googleIdToken;
  final en = lookupAppLocalizations(AppLocales.english);
  final ur = lookupAppLocalizations(AppLocales.urdu);

  Map<String, Object?> google({bool proven = true}) => {
    'provider': 'google',
    'displayName': 'personal@gmail.com',
    'inboxProven': proven,
  };

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<AccountApp> pump(
    WidgetTester tester,
    FakeGoogleIdTokens google, {
    bool signedIn = false,
    Map<String, Object?>? me,
    ResponseBody? Function(RequestOptions request)? respond,
    Map<String, String> settings = const {},
  }) => pumpAccountApp(
    tester,
    signedIn: signedIn,
    me: me,
    respond: respond,
    settings: settings,
    overrides: [googleIdTokensProvider.overrideWithValue(google)],
  );

  /// Answers the re-auth with a new token each time, and [then] for the rest.
  ResponseBody? Function(RequestOptions) api([
    ResponseBody? Function(RequestOptions request)? then,
  ]) {
    var issued = 0;
    return (request) => request.path == '/v1/auth/reauth'
        ? FakeHttpAdapter.json({
            'reauthToken': 'reauth-${++issued}',
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String(),
          })
        : then?.call(request);
  }

  group('Continue with Google', () {
    testWidgets('is hidden in a build without a Google client ID', (
      tester,
    ) async {
      final app = await pump(tester, FakeGoogleIdTokens(available: false));
      await app.push(tester, Routes.signIn);

      expect(find.byKey(const Key('google.continue')), findsNothing);
    });

    testWidgets('signs in with the chosen Google account, and goes back', (
      tester,
    ) async {
      final googleTokens = FakeGoogleIdTokens();
      final app = await pump(
        tester,
        googleTokens,
        respond: (request) => request.path == '/v1/auth/google'
            ? FakeHttpAdapter.json(tokenPairJson(now: DateTime.now().toUtc()))
            : null,
      );
      await app.go(tester, Routes.account);
      await tapKey(tester, 'account.signIn');

      await tapKey(tester, 'google.continue');

      final sent = app.to('/v1/auth/google').single.data as Map;
      expect(sent['idToken'], idToken);
      expect(sent['locale'], 'en');
      expect((sent['device'] as Map)['platform'], 'android');
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
      expect(find.byKey(const Key('account.signOut')), findsOneWidget);
    });

    testWidgets('closing the chooser sends nothing and says nothing', (
      tester,
    ) async {
      final googleTokens = FakeGoogleIdTokens()..next = null;
      final app = await pump(tester, googleTokens);
      await app.push(tester, Routes.signIn);

      await tapKey(tester, 'google.continue');

      expect(googleTokens.picks, 1);
      expect(app.to('/v1/auth/google'), isEmpty);
      expect(find.byKey(const Key('google.failure')), findsNothing);
    });

    // Each code's own text, and nothing more than the code says (PLAN §10.2).
    final answers = <String, (int, String Function(AppLocalizations))>{
      'auth_link_requires_sign_in': (409, (l) => l.errorAuthLinkRequiresSignIn),
      'auth_link_requires_verification': (
        409,
        (l) => l.errorAuthLinkRequiresVerification,
      ),
      'auth_provider_conflict': (409, (l) => l.errorAuthProviderConflict),
      'auth_sign_in_conflict': (409, (l) => l.errorAuthSignInConflict),
      'auth_social_token_invalid': (401, (l) => l.errorAuthSocialTokenInvalid),
      'auth_provider_unavailable': (503, (l) => l.errorAuthProviderUnavailable),
    };
    for (final MapEntry(key: code, value: (status, text)) in answers.entries) {
      testWidgets('$status $code shows its own text', (tester) async {
        final app = await pump(
          tester,
          FakeGoogleIdTokens(),
          respond: (request) => request.path == '/v1/auth/google'
              ? problemBody(status, code)
              : null,
        );
        await app.push(tester, Routes.signIn);

        await tapKey(tester, 'google.continue');

        expect(find.text(text(en)), findsOneWidget);
        expect(app.container.read(authStatusProvider), isA<SignedOut>());
      });
    }

    testWidgets('a failure on the phone shows its own text, with nothing '
        'sent', (tester) async {
      final googleTokens = FakeGoogleIdTokens()
        ..failure = const ApiProblem(ApiProblem.googleFailed);
      final app = await pump(tester, googleTokens);
      await app.push(tester, Routes.createAccount);

      await tapKey(tester, 'google.continue');

      expect(find.text(en.errorGoogleFailed), findsOneWidget);
      expect(app.to('/v1/auth/google'), isEmpty);
    });

    testWidgets('a deleted account opens the deleted-account screen', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        respond: (request) => request.path == '/v1/auth/google'
            ? problemBody(401, 'auth_account_deactivated')
            : null,
      );
      await app.push(tester, Routes.signIn);

      await tapKey(tester, 'google.continue');

      expect(find.byKey(const Key('accountDeleted.notice')), findsOneWidget);
    });

    testWidgets('is on Create account too, in Urdu', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        settings: {SettingsKeys.language: AppLocales.urdu.languageCode},
      );
      await app.push(tester, Routes.createAccount);

      expect(find.text(ur.actionContinueWithGoogle), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('google.continue'))),
        ),
        TextDirection.rtl,
      );
    });
  });

  group('Settings › Account › Google', () {
    testWidgets('the Google row opens it', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(),
      );
      await app.go(tester, Routes.account);

      await tapKey(tester, 'account.google');

      expect(find.widgetWithText(AppBar, en.googleTitle), findsOneWidget);
    });

    testWidgets('adds Google: the account first, then the password, and '
        'the ID token goes with the re-auth token once', (tester) async {
      final googleTokens = FakeGoogleIdTokens();
      final app = await pump(
        tester,
        googleTokens,
        signedIn: true,
        me: meJson(),
        respond: api(),
      );
      await app.go(tester, Routes.googleAccount);

      await tapKey(tester, 'google.add');
      expect(googleTokens.picks, 1);
      // Linking takes the password only (the server's rule).
      expect(find.byKey(const Key('reauth.google')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('reauth.password')),
        password,
      );
      await tapKey(tester, 'reauth.confirm');

      expect(
        app.to('/v1/auth/reauth').single.data,
        containsPair('purpose', 'link_google'),
      );
      final sent = app.to('/v1/me/google').single;
      expect(sent.data, {'idToken': idToken});
      expect(sent.headers[reauthHeader], 'reauth-1');
      expect(find.text(en.googleAdded), findsOneWidget);
    });

    testWidgets('closing the chooser opens no re-auth', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens()..next = null,
        signedIn: true,
        me: meJson(),
      );
      await app.go(tester, Routes.googleAccount);

      await tapKey(tester, 'google.add');

      expect(find.byKey(const Key('reauth.password')), findsNothing);
      expect(app.to('/v1/auth/reauth'), isEmpty);
    });

    testWidgets("a Google account in use elsewhere has the add's own text", (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(),
        respond: api(
          (request) => request.path == '/v1/me/google'
              ? problemBody(409, 'auth_provider_conflict')
              : null,
        ),
      );
      await app.go(tester, Routes.googleAccount);
      await tapKey(tester, 'google.add');
      await tester.enterText(
        find.byKey(const Key('reauth.password')),
        password,
      );
      await tapKey(tester, 'reauth.confirm');

      expect(find.text(en.errorGoogleLinkConflict), findsOneWidget);
      expect(find.text(en.errorAuthProviderConflict), findsNothing);
    });

    testWidgets('an unconfirmed password: check your email', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(),
        respond: api(
          (request) => request.path == '/v1/me/google'
              ? problemBody(409, 'auth_link_requires_verification')
              : null,
        ),
      );
      await app.go(tester, Routes.googleAccount);
      await tapKey(tester, 'google.add');
      await tester.enterText(
        find.byKey(const Key('reauth.password')),
        password,
      );
      await tapKey(tester, 'reauth.confirm');

      expect(find.text(en.errorAuthLinkRequiresVerification), findsOneWidget);
    });

    testWidgets('an unconfirmed address confirms first, as the server '
        'requires', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(emailVerified: false),
      );
      await app.go(tester, Routes.googleAccount);

      expect(find.byKey(const Key('google.add')), findsNothing);
      expect(find.byKey(const Key('accountNotice.verify')), findsOneWidget);
    });

    testWidgets('removes Google after the password', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(providers: [google()]),
        respond: api(),
      );
      await app.go(tester, Routes.googleAccount);
      expect(
        find.text(
          en.googleLinkedBody(firstStrongIsolate('personal@gmail.com')),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'google.remove');
      await tester.enterText(
        find.byKey(const Key('reauth.password')),
        password,
      );
      await tapKey(tester, 'reauth.confirm');

      final sent = app.to('/v1/me/google').single;
      expect(sent.method, 'DELETE');
      expect(sent.headers[reauthHeader], 'reauth-1');
      expect(find.text(en.googleRemoved), findsOneWidget);
    });

    testWidgets('removes Google after confirming with Google', (tester) async {
      final googleTokens = FakeGoogleIdTokens();
      final app = await pump(
        tester,
        googleTokens,
        signedIn: true,
        me: meJson(providers: [google()]),
        respond: api(),
      );
      await app.go(tester, Routes.googleAccount);

      await tapKey(tester, 'google.remove');
      await tapKey(tester, 'reauth.google');

      expect(app.to('/v1/auth/reauth').single.data, {
        'purpose': 'unlink_google',
        'password': null,
        'googleIdToken': idToken,
      });
      expect(app.to('/v1/me/google').single.method, 'DELETE');
      expect(find.text(en.googleRemoved), findsOneWidget);
    });

    testWidgets('Google-only: removing needs a password first', (tester) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(hasPassword: false, providers: [google()]),
      );
      await app.go(tester, Routes.googleAccount);

      expect(find.byKey(const Key('google.remove')), findsNothing);
      expect(find.text(en.googleRemoveNeedsPassword), findsOneWidget);
      await tapKey(tester, 'google.addPassword');
      expect(
        find.widgetWithText(AppBar, en.accountAddPassword),
        findsOneWidget,
      );
    });

    testWidgets('names a Google sign-in a password change would remove', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(providers: [google(proven: false)]),
      );
      await app.go(tester, Routes.googleAccount);

      expect(find.byKey(const Key('google.unproven')), findsOneWidget);
    });
  });

  group('re-auth with Google', () {
    testWidgets('a Google-only account deletes after confirming with Google', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(hasPassword: false, providers: [google()]),
        respond: api(
          (request) => request.path == '/v1/me' && request.method == 'DELETE'
              ? FakeHttpAdapter.empty(HttpStatus.accepted)
              : null,
        ),
      );
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');

      expect(find.byKey(const Key('reauth.password')), findsNothing);
      expect(find.text(en.reauthGoogleBody), findsOneWidget);
      await tapKey(tester, 'reauth.google');

      expect(
        app.to('/v1/auth/reauth').single.data,
        containsPair('googleIdToken', idToken),
      );
      expect(find.byKey(const Key('accountDeleted.notice')), findsOneWidget);
    });

    testWidgets('another Google account says so, and the sheet stays', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(providers: [google()]),
        respond: (request) => request.path == '/v1/auth/reauth'
            ? unauthorized('auth_invalid_credentials')
            : null,
      );
      await app.go(tester, Routes.changeEmail);
      await tester.enterText(
        find.byKey(const Key('changeEmail.email')),
        'new@example.com',
      );
      await tapKey(tester, 'changeEmail.submit');
      await tapKey(tester, 'reauth.google');

      expect(find.text(en.reauthWrongGoogleAccount), findsOneWidget);
      expect(find.byKey(const Key('reauth.google')), findsOneWidget);
      expect(app.to('/v1/me/email'), isEmpty);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
    });

    testWidgets('closing the chooser keeps the sheet, with nothing sent', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens()..next = null,
        signedIn: true,
        me: meJson(providers: [google()]),
      );
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');
      await tapKey(tester, 'reauth.google');

      expect(find.byKey(const Key('reauth.google')), findsOneWidget);
      expect(app.to('/v1/auth/reauth'), isEmpty);
    });

    testWidgets('an account without Google is asked for its password only', (
      tester,
    ) async {
      final app = await pump(
        tester,
        FakeGoogleIdTokens(),
        signedIn: true,
        me: meJson(),
      );
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');

      expect(find.byKey(const Key('reauth.password')), findsOneWidget);
      expect(find.byKey(const Key('reauth.google')), findsNothing);
    });
  });

  testWidgets('signing out tells Google to forget the account chosen here', (
    tester,
  ) async {
    final googleTokens = FakeGoogleIdTokens();
    final app = await pump(tester, googleTokens, signedIn: true, me: meJson());
    await app.go(tester, Routes.account);

    await tapKey(tester, 'account.signOut');
    await tapKey(tester, 'account.signOut.confirm');

    expect(googleTokens.signOuts, 1);
  });
}
