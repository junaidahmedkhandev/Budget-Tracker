import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/test_app.dart';

/// Re-auth and the account actions in Settings › Account: change or add the
/// password, change the address, delete the account, and the deleted-account
/// screen (2C plan §2, push 4).
void main() {
  const email = 'someone@example.com';
  const password = 'my current password';
  const newPassword = 'a brand new password';
  final en = lookupAppLocalizations(AppLocales.english);

  Map<String, Object?> google({required bool proven}) => {
    'provider': 'google',
    'displayName': 'personal@gmail.com',
    'inboxProven': proven,
  };

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(Key(key)), text);
    await tester.pump();
  }

  /// Types into the re-auth sheet and confirms.
  Future<void> confirm(WidgetTester tester, [String typed = password]) async {
    await type(tester, 'reauth.password', typed);
    await tapKey(tester, 'reauth.confirm');
  }

  /// Answers the re-auth with a new token each time (`reauth-1`, …), and
  /// [then] for the rest.
  ResponseBody? Function(RequestOptions) api(
    ResponseBody? Function(RequestOptions request) then,
  ) {
    var issued = 0;
    return (request) => request.path == '/v1/auth/reauth'
        ? FakeHttpAdapter.json({
            'reauthToken': 'reauth-${++issued}',
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String(),
          })
        : then(request);
  }

  /// The re-auth tokens sent, in order.
  List<Object?> tokensSent(AccountApp app) => [
    for (final request in app.requests) ?request.headers[reauthHeader],
  ];

  group('Settings › Account', () {
    testWidgets('offers changing the address and the password, and deleting '
        'the account', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true, me: meJson());
      await app.go(tester, Routes.account);

      await tapKey(tester, 'account.changeEmail');
      expect(find.widgetWithText(AppBar, 'Change email'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey(tester, 'account.password');
      expect(find.widgetWithText(AppBar, 'Change password'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey(tester, 'account.delete');
      expect(find.widgetWithText(AppBar, 'Delete account'), findsOneWidget);
    });

    testWidgets('names a Google sign-in that a password change would remove', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(providers: [google(proven: false)]),
      );
      await app.go(tester, Routes.account);

      expect(
        find.text(
          en.accountGoogleUnproven(firstStrongIsolate('personal@gmail.com')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an inbox-proven Google sign-in needs no notice', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(providers: [google(proven: true)]),
      );
      await app.go(tester, Routes.account);

      expect(find.byKey(const Key('account.googleUnproven')), findsNothing);
    });
  });

  group('Change password', () {
    testWidgets('a password the rule refuses is caught before the re-auth', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.changePassword);

      await type(tester, 'changePassword.password', 'short');
      await tapKey(tester, 'changePassword.submit');

      expect(find.text(en.errorPasswordTooShort(10)), findsOneWidget);
      expect(find.byKey(const Key('reauth.password')), findsNothing);
      expect(app.to('/v1/auth/reauth'), isEmpty);
    });

    testWidgets('warns about an unproven Google sign-in, sends the token '
        'once, then names what was removed', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(providers: [google(proven: false)]),
        respond: api(
          (request) => request.path == '/v1/me/password'
              ? FakeHttpAdapter.json({
                  'removedSignInMethods': [google(proven: false)],
                })
              : null,
        ),
      );
      await app.go(tester, Routes.changePassword);
      final address = firstStrongIsolate('personal@gmail.com');
      expect(
        find.text(en.changePasswordGoogleWarning(address)),
        findsOneWidget,
      );

      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');
      expect(find.text(en.reauthTitle), findsOneWidget);
      await confirm(tester);

      expect(find.text(en.passwordChangedDone), findsOneWidget);
      expect(find.text(en.passwordGoogleRemoved(address)), findsOneWidget);
      expect(app.to('/v1/auth/reauth').single.data, {
        'purpose': 'change_password',
        'password': password,
        'googleIdToken': null,
      });
      expect(tokensSent(app), ['reauth-1']);
      expect(app.to('/v1/me/password').single.data, {
        'newPassword': newPassword,
      });

      await tapKey(tester, 'changePassword.close');
      expect(find.widgetWithText(AppBar, 'Account'), findsOneWidget);
    });

    testWidgets('a wrong password says only that it is wrong', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: (request) => request.path == '/v1/auth/reauth'
            ? problemBody(401, 'auth_invalid_credentials')
            : null,
      );
      await app.go(tester, Routes.changePassword);
      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');

      await confirm(tester, 'not my password');

      expect(find.text(en.reauthWrongPassword), findsOneWidget);
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(
          of: sheet,
          matching: find.textContaining(RegExp('[0-9]')),
        ),
        findsNothing,
        reason: 'no count of tries left',
      );
      final field = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('reauth.password')),
          matching: find.byType(EditableText),
        ),
      );
      expect(field.controller.text, isEmpty);
      expect(app.to('/v1/me/password'), isEmpty);
    });

    testWidgets('the fifth wrong password signs this phone out', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: (request) => request.path == '/v1/auth/reauth'
            ? problemBody(401, 'auth_session_revoked')
            : null,
      );
      await app.go(tester, Routes.changePassword);
      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');

      await confirm(tester, 'still not my password');

      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.byKey(const Key('accountNotice.sessionEnded')),
        findsOneWidget,
      );
      expect(
        app.container.read(authStatusProvider),
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.sessionEnded,
        ),
      );
      expect(app.store.values[AuthSession.sessionKey], isNull);
      expect(app.to('/v1/me/password'), isEmpty);
    });

    testWidgets('a refused token asks to confirm again, and the next call has '
        'a new token', (tester) async {
      var calls = 0;
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: api(
          (request) => request.path == '/v1/me/password'
              ? (++calls == 1
                    ? problemBody(403, 'auth_reauth_required')
                    : FakeHttpAdapter.json({
                        'removedSignInMethods': <Object?>[],
                      }))
              : null,
        ),
      );
      await app.go(tester, Routes.changePassword);
      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');

      await confirm(tester);
      expect(find.text(en.errorAuthReauthRequired), findsOneWidget);
      await confirm(tester);

      expect(find.text(en.passwordChangedDone), findsOneWidget);
      expect(tokensSent(app), ['reauth-1', 'reauth-2']);
    });

    testWidgets('a password the server refuses goes under the field', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: api(
          (request) => request.path == '/v1/me/password'
              ? fieldProblem('newPassword', 'password_breached')
              : null,
        ),
      );
      await app.go(tester, Routes.changePassword);
      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');

      await confirm(tester);

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(en.errorPasswordBreached), findsOneWidget);
      expect(tokensSent(app), ['reauth-1']);
    });

    testWidgets('an unconfirmed address shows the verify banner, not the '
        'form', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(emailVerified: false),
      );
      await app.go(tester, Routes.changePassword);

      expect(find.byKey(const Key('accountNotice.verify')), findsOneWidget);
      expect(find.byKey(const Key('changePassword.password')), findsNothing);
    });

    testWidgets('Add a password, for an account with only Google: the sheet '
        'says Google confirmation is not available', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(hasPassword: false, providers: [google(proven: true)]),
      );
      await app.go(tester, Routes.account);
      expect(find.text('Add a password'), findsOneWidget);
      await tapKey(tester, 'account.password');
      expect(find.text(en.addPasswordBody), findsOneWidget);

      await type(tester, 'changePassword.password', newPassword);
      await tapKey(tester, 'changePassword.submit');

      expect(find.byKey(const Key('reauth.googleUnavailable')), findsOneWidget);
      expect(find.byKey(const Key('reauth.password')), findsNothing);
      await tapKey(tester, 'reauth.cancel');
      expect(find.byType(BottomSheet), findsNothing);
      expect(app.to('/v1/auth/reauth'), isEmpty);
    });
  });

  group('Change email', () {
    testWidgets('the answer reads the same whatever the new address is, and '
        'promises no link', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: meJson(),
        respond: api(
          (request) => request.path == '/v1/me/email'
              ? FakeHttpAdapter.empty(202)
              : null,
        ),
      );
      // The server answers 202 for a free address and a taken one alike, so
      // the screen can only differ by the address typed.
      for (final typed in ['free@example.com', 'taken@example.com']) {
        await app.go(tester, Routes.changeEmail);
        await type(tester, 'changeEmail.email', typed);
        await tapKey(tester, 'changeEmail.submit');
        await confirm(tester);

        expect(
          find.text(en.changeEmailSent(ltrIsolate(typed), ltrIsolate(email))),
          findsOneWidget,
        );
        await tapKey(tester, 'changeEmail.close');
      }
      expect(tokensSent(app), ['reauth-1', 'reauth-2']);
      expect(
        [for (final r in app.to('/v1/me/email')) r.data],
        [
          {'newEmail': 'free@example.com'},
          {'newEmail': 'taken@example.com'},
        ],
      );
      expect(en.changeEmailSent('a', 'b'), isNot(contains('link')));
    });

    testWidgets("the address's own problem goes under the field", (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: api(
          (request) => request.path == '/v1/me/email'
              ? fieldProblem('newEmail', 'email_unchanged')
              : null,
        ),
      );
      await app.go(tester, Routes.changeEmail);
      await type(tester, 'changeEmail.email', 'someone@example.com');
      await tapKey(tester, 'changeEmail.submit');
      await confirm(tester);

      expect(find.text(en.errorEmailUnchanged), findsOneWidget);
    });

    testWidgets('a 429 counts down', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: api(
          (request) => request.path == '/v1/me/email'
              ? problemBody(
                  429,
                  'rate_limited',
                  headers: {
                    'retry-after': ['30'],
                  },
                )
              : null,
        ),
      );
      await app.go(tester, Routes.changeEmail);
      await type(tester, 'changeEmail.email', 'new@example.com');
      await tapKey(tester, 'changeEmail.submit');
      await confirm(tester);

      expect(find.text('Try again in 30 seconds'), findsOneWidget);
      expect(find.text(en.errorRateLimited), findsOneWidget);
    });

    testWidgets('an empty address is caught before the re-auth', (
      tester,
    ) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.changeEmail);
      await tapKey(tester, 'changeEmail.submit');

      expect(find.text(en.errorFieldRequired), findsOneWidget);
      expect(app.to('/v1/auth/reauth'), isEmpty);
    });
  });

  group('Delete account', () {
    ResponseBody? deleted(RequestOptions request) =>
        request.path == '/v1/me' && request.method == 'DELETE'
        ? FakeHttpAdapter.empty(202)
        : null;

    testWidgets('says what happens, deletes after a re-auth, then this phone '
        'is signed out and shows what to do next', (tester) async {
      final me = meJson();
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        me: me,
        respond: api(deleted),
      );
      await app.go(tester, Routes.deleteAccount);
      expect(find.text(en.deleteAccountLater), findsOneWidget);

      await tapKey(tester, 'deleteAccount.submit');
      await confirm(tester);

      expect(
        find.widgetWithText(AppBar, en.accountDeletedTitle),
        findsOneWidget,
      );
      expect(find.text(en.accountDeletedBody), findsOneWidget);
      expect(
        app.container.read(authStatusProvider),
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.accountDeleted,
        ),
      );
      expect(app.store.values[AuthSession.sessionKey], isNull);
      final sent = app.requests.where((r) => r.method == 'DELETE').single;
      expect(sent.path, '/v1/me');
      expect(sent.headers[reauthHeader], 'reauth-1');
      expect(
        app.to('/v1/auth/reauth').single.data,
        containsPair('purpose', 'delete_account'),
      );
      expect(app.to('/v1/auth/logout'), isEmpty);
      final stored = await app.container
          .read(localSettingsStoreProvider)
          .readAll();
      expect(stored.containsKey(SettingsKeys.accountProfile), isFalse);

      await tapKey(tester, 'accountDeleted.close');
      expect(find.byKey(const Key('accountNotice.deleted')), findsOneWidget);
    });

    testWidgets('a wrong password deletes nothing', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: (request) => request.path == '/v1/auth/reauth'
            ? problemBody(401, 'auth_invalid_credentials')
            : deleted(request),
      );
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');
      await confirm(tester, 'wrong');

      expect(find.text(en.reauthWrongPassword), findsOneWidget);
      expect(app.requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
    });

    testWidgets('offline, the re-auth says so and nothing is deleted', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        respond: (request) => request.path == '/v1/auth/reauth'
            ? throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              )
            : deleted(request),
      );
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');
      await confirm(tester);

      expect(find.text(en.errorNetworkUnavailable), findsOneWidget);
      expect(app.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    testWidgets('closing the sheet deletes nothing', (tester) async {
      final app = await pumpAccountApp(tester, signedIn: true);
      await app.go(tester, Routes.deleteAccount);
      await tapKey(tester, 'deleteAccount.submit');
      await tapKey(tester, 'reauth.cancel');

      expect(find.byType(BottomSheet), findsNothing);
      expect(app.to('/v1/auth/reauth'), isEmpty);
      expect(app.container.read(authStatusProvider), isA<SignedIn>());
    });
  });

  group('A deleted account', () {
    testWidgets('found out from any call: this phone signs out and shows the '
        'deleted-account screen', (tester) async {
      final app = await pumpAccountApp(
        tester,
        signedIn: true,
        settings: cachedProfile(meJson()),
        respond: (request) => request.path == '/v1/me'
            ? problemBody(401, 'auth_account_deactivated')
            : null,
      );

      expect(
        find.widgetWithText(AppBar, en.accountDeletedTitle),
        findsOneWidget,
      );
      expect(app.store.values[AuthSession.sessionKey], isNull);

      await tapKey(tester, 'accountDeleted.forgot');
      expect(find.byKey(const Key('forgotPassword.email')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey(tester, 'accountDeleted.close');
      await tapKey(tester, 'accountNotice.deletedMore');
      expect(find.text(en.accountDeletedNoEmail), findsOneWidget);
    });

    testWidgets('a sign-in refused as deleted shows the screen', (
      tester,
    ) async {
      final app = await pumpAccountApp(
        tester,
        respond: (request) => request.path == '/v1/auth/login'
            ? problemBody(401, 'auth_account_deactivated')
            : null,
      );
      await app.go(tester, Routes.signIn);
      await type(tester, 'signIn.email', email);
      await type(tester, 'signIn.password', password);
      await tapKey(tester, 'signIn.submit');

      expect(
        find.widgetWithText(AppBar, en.accountDeletedTitle),
        findsOneWidget,
      );
    });
  });

  testWidgets('the screens and the sheet are translated and right to left in '
      'Urdu', (tester) async {
    final app = await pumpAccountApp(
      tester,
      signedIn: true,
      settings: {SettingsKeys.language: AppLocales.urdu.languageCode},
      me: meJson(providers: [google(proven: false)]),
    );
    for (final route in [
      Routes.account,
      Routes.changePassword,
      Routes.changeEmail,
      Routes.deleteAccount,
      Routes.accountDeleted,
    ]) {
      await app.go(tester, route);
      expect(
        Directionality.of(tester.element(find.byType(AppBar).last)),
        TextDirection.rtl,
        reason: route,
      );
      expect(tester.takeException(), isNull, reason: route);
    }
    await app.go(tester, Routes.deleteAccount);
    await tapKey(tester, 'deleteAccount.submit');
    expect(find.text('تصدیق کریں کہ یہ آپ ہیں'), findsOneWidget);
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('reauth.confirm'))),
      ),
      TextDirection.rtl,
    );
  });

  test('every Urdu text writes Google in Latin letters, as the emails do', () {
    final arb = File('l10n/app_ur.arb').readAsStringSync();
    final emails = File(
      '../backend/src/Kitaab.Infrastructure/Email/Templates/ur.json',
    ).readAsStringSync();

    expect(arb, isNot(contains('گوگل')));
    expect(emails, isNot(contains('گوگل')));
    expect(emails, contains('Google'));
  });

  test('wrong-password text never counts the tries left', () {
    for (final l10n in [en, lookupAppLocalizations(AppLocales.urdu)]) {
      expect(l10n.reauthWrongPassword, isNot(contains(RegExp('[0-9۰-۹]'))));
    }
  });
}
