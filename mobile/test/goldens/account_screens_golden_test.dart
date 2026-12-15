@Tags(['golden'])
library;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/account_app.dart';
import '../helpers/auth_fixtures.dart';
import '../helpers/fake_google.dart';
import '../helpers/fake_set_aside_data.dart';
import '../helpers/test_app.dart';
import 'golden_matrix.dart';

/// The 2C screens in the full matrix (PLAN §17.1, 2C plan §9). Push 3: sign
/// in, create account, check your email, paste the link, two link screens,
/// Settings, Account in each state, Sessions, and Home with the verify
/// banner. Push 4: change password (with the Google warning, the re-auth
/// sheet, and done with what was removed), change email and its answer,
/// delete account, and the deleted-account screen. Push 5: Sign in with
/// Continue with Google, Settings › Account › Google (to add; linked; the
/// only way to sign in), and the re-auth sheet with Confirm with Google. Push
/// 6: Settings with the set-aside data row, and where "Set aside and sign in"
/// opens, signed out and signed in. Push 6d: a confirm link refused as used or
/// expired.
void main() {
  const phone = Size(360, 760);
  const email = 'ayesha@example.com';
  const link =
      'http://localhost:8080/reset-password#u=$testUserId&t=golden-token';

  Map<String, Object?> session(
    String id, {
    required bool current,
    required String name,
    required String lastSeen,
  }) => {
    'id': id,
    'deviceName': name,
    'platform': 'android',
    'appVersion': '1.4.0',
    'createdAt': '2026-12-01T09:00:00Z',
    'lastSeenAt': lastSeen,
    'current': current,
  };

  final sessions = [
    session(
      testDeviceId,
      current: true,
      name: 'Redmi Note 11',
      lastSeen: '2026-12-13T09:00:00Z',
    ),
    session(
      '7d1f2e3c-4b5a-4c6d-9e8f-0a1b2c3d4e5f',
      current: false,
      name: 'علی کا فون',
      lastSeen: '2026-12-10T18:30:00Z',
    ),
  ];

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

  /// Each screen: how to reach it, from a fresh app.
  final screens =
      <(String, Future<void> Function(WidgetTester tester, bool urdu))>[
        (
          'sign_in',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.signIn);
          },
        ),
        (
          'create_account',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.createAccount);
            await tester.enterText(
              find.byKey(const Key('createAccount.password')),
              'short',
            );
          },
        ),
        (
          'check_email',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.forgotPassword);
            await tester.enterText(
              find.byKey(const Key('forgotPassword.email')),
              email,
            );
            await tester.tap(find.byKey(const Key('forgotPassword.submit')));
          },
        ),
        (
          'paste_link',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.pasteLink);
          },
        ),
        (
          'link_reset_password',
          (tester, urdu) async {
            await _pump(tester, urdu: urdu);
            await openDeepLink(tester, link);
          },
        ),
        (
          'link_verify_requires_sign_in',
          (tester, urdu) async {
            await _pump(
              tester,
              urdu: urdu,
              respond: (request) => request.path == '/v1/auth/email/verify'
                  ? fieldProblem('token', 'verify_requires_sign_in')
                  : null,
            );
            await openDeepLink(
              tester,
              link.replaceFirst('reset-password', 'verify-email'),
            );
          },
        ),
        (
          'link_verify_refused',
          (tester, urdu) async {
            await _pump(
              tester,
              urdu: urdu,
              respond: (request) => request.path == '/v1/auth/email/verify'
                  ? fieldProblem('token', 'token_invalid')
                  : null,
            );
            await openDeepLink(
              tester,
              link.replaceFirst('reset-password', 'verify-email'),
            );
          },
        ),
        (
          'settings',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, signedIn: true);
            await app.go(tester, Routes.settings);
          },
        ),
        (
          'account_signed_out',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.account);
          },
        ),
        (
          'account_unverified',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(email: email, emailVerified: false),
            );
            await app.go(tester, Routes.account);
          },
        ),
        (
          'account_google_only',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(
                email: email,
                hasPassword: false,
                providers: [
                  {
                    'provider': 'google',
                    'displayName': 'ayesha@gmail.com',
                    'inboxProven': true,
                  },
                ],
              ),
            );
            await app.go(tester, Routes.account);
          },
        ),
        (
          'account_password_and_google',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(
                email: email,
                providers: [
                  {
                    'provider': 'google',
                    'displayName': 'ayesha@gmail.com',
                    'inboxProven': true,
                  },
                ],
              ),
            );
            await app.go(tester, Routes.account);
          },
        ),
        (
          'sessions',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              respond: (request) =>
                  request.path == '/v1/sessions' && request.method == 'GET'
                  ? FakeHttpAdapter.json(sessions)
                  : null,
            );
            await app.go(tester, Routes.sessions);
          },
        ),
        (
          'home_verify_banner',
          (tester, urdu) async {
            await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(email: email, emailVerified: false),
            );
          },
        ),
        // 2C push 4: re-auth and the account actions.
        (
          'change_password_google_warning',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(email: email, providers: [unprovenGoogle]),
            );
            await app.go(tester, Routes.changePassword);
          },
        ),
        (
          'reauth_sheet',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, signedIn: true);
            await app.go(tester, Routes.changePassword);
            await _type(tester, 'changePassword.password', 'a new password!');
            await _tap(tester, 'changePassword.submit');
          },
        ),
        (
          'change_password_done',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(email: email, providers: [unprovenGoogle]),
              respond: (request) => switch (request.path) {
                '/v1/auth/reauth' => FakeHttpAdapter.json(reauthJson),
                '/v1/me/password' => FakeHttpAdapter.json({
                  'removedSignInMethods': [unprovenGoogle],
                }),
                _ => null,
              },
            );
            await app.go(tester, Routes.changePassword);
            await _type(tester, 'changePassword.password', 'a new password!');
            await _tap(tester, 'changePassword.submit');
            await _type(tester, 'reauth.password', 'my password');
            await _tap(tester, 'reauth.confirm');
          },
        ),
        (
          'change_email',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, signedIn: true);
            await app.go(tester, Routes.changeEmail);
          },
        ),
        (
          'change_email_done',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              me: meJson(email: email),
              respond: (request) => switch (request.path) {
                '/v1/auth/reauth' => FakeHttpAdapter.json(reauthJson),
                '/v1/me/email' => FakeHttpAdapter.empty(202),
                _ => null,
              },
            );
            await app.go(tester, Routes.changeEmail);
            await _type(tester, 'changeEmail.email', 'ayesha.new@example.com');
            await _tap(tester, 'changeEmail.submit');
            await _type(tester, 'reauth.password', 'my password');
            await _tap(tester, 'reauth.confirm');
          },
        ),
        (
          'delete_account',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, signedIn: true);
            await app.go(tester, Routes.deleteAccount);
          },
        ),
        (
          'account_deleted',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.accountDeleted);
          },
        ),
        // 2C push 5: Google.
        (
          'sign_in_google',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, google: true);
            await app.go(tester, Routes.signIn);
          },
        ),
        (
          'google_add',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              google: true,
              signedIn: true,
              me: meJson(email: email),
            );
            await app.go(tester, Routes.googleAccount);
          },
        ),
        (
          'google_linked',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              google: true,
              signedIn: true,
              me: meJson(email: email, providers: [unprovenGoogle]),
            );
            await app.go(tester, Routes.googleAccount);
          },
        ),
        (
          'google_only',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              google: true,
              signedIn: true,
              me: meJson(
                email: 'ayesha@gmail.com',
                hasPassword: false,
                providers: [provenGoogle],
              ),
            );
            await app.go(tester, Routes.googleAccount);
          },
        ),
        (
          'reauth_sheet_google',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              google: true,
              signedIn: true,
              me: meJson(email: email, providers: [unprovenGoogle]),
            );
            await app.go(tester, Routes.deleteAccount);
            // At 2x text the button is below the list's built area.
            await tester.scrollUntilVisible(
              find.byKey(const Key('deleteAccount.submit')),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await _tap(tester, 'deleteAccount.submit');
          },
        ),
        (
          'settings_set_aside',
          (tester, urdu) async {
            final app = await _pump(
              tester,
              urdu: urdu,
              signedIn: true,
              setAside: FakeSetAsideData([
                SetAsideFile(
                  file: 'kitaab.db.set-aside-20261201T093000-0a1b2c3d',
                  reason: SetAsideReason.startFresh,
                  at: DateTime.utc(2026, 12, 1, 9, 30),
                  bytes: 2 * 1024 * 1024,
                  hasKey: true,
                ),
              ]),
            );
            await app.go(tester, Routes.settings);
          },
        ),
        (
          'restore_from_account_signed_out',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu);
            await app.go(tester, Routes.restoreFromAccount);
          },
        ),
        (
          'restore_from_account_signed_in',
          (tester, urdu) async {
            final app = await _pump(tester, urdu: urdu, signedIn: true);
            await app.go(tester, Routes.restoreFromAccount);
          },
        ),
      ];

  for (final variant in goldenVariants) {
    for (final (name, open) in screens) {
      testWidgets('$name ${variant.fileName}', skip: skipGoldens, (
        tester,
      ) async {
        applyGoldenWindow(tester, variant, size: phone);
        await open(tester, variant.rtl);
        // No text cursor in the image.
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        await expectGolden(
          tester,
          find.byType(KitaabApp),
          'screens/$name/${variant.fileName}.png',
        );
      });
    }
  }
}

/// A Google sign-in for another address: the next password change removes
/// it (B1).
const Map<String, Object?> unprovenGoogle = {
  'provider': 'google',
  'displayName': 'ayesha.personal@gmail.com',
  'inboxProven': false,
};

/// The Google sign-in of a Google-only Gmail account: inbox-proven.
const Map<String, Object?> provenGoogle = {
  'provider': 'google',
  'displayName': 'ayesha@gmail.com',
  'inboxProven': true,
};

final Map<String, Object?> reauthJson = {
  'reauthToken': 'golden-reauth-token',
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(minutes: 5))
      .toIso8601String(),
};

Future<void> _type(WidgetTester tester, String key, String text) async {
  // At 2x text a field can be below the list's built area.
  await tester.scrollUntilVisible(
    find.byKey(Key(key)),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<AccountApp> _pump(
  WidgetTester tester, {
  required bool urdu,
  bool signedIn = false,
  Map<String, Object?>? me,
  ResponseBody? Function(RequestOptions request)? respond,
  bool google = false,
  SetAsideData? setAside,
}) => pumpAccountApp(
  tester,
  setAside: setAside,
  signedIn: signedIn,
  me: me,
  respond: respond,
  size: const Size(360, 760),
  settings: {SettingsKeys.language: urdu ? 'ur' : 'en'},
  overrides: [
    if (google) googleIdTokensProvider.overrideWithValue(FakeGoogleIdTokens()),
  ],
);
