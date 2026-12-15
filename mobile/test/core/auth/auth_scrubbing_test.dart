import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';
import 'package:kitaab/core/crash/crash_scrubbing.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

/// Nothing secret or personal reaches logs or crash reports (2C plan §3 and
/// §9, item 13 on the device): the password, the access, refresh and re-auth
/// tokens, the Google ID token, the email (in any case), the device name and
/// the user ID. Each flow runs once with success and once with a failure,
/// and the failure answers quote the secrets back, as a careless server
/// might.
void main() {
  const password = 'Pa55word-needle-7';
  const newPassword = 'N3w-password-needle-8';
  const email = 'Needle.Person@Example.com';
  const googleIdToken = 'google-id-token-needle';
  const reauthToken = 'reauth-token-needle';
  const deviceName = 'Needle Device Name';
  const sessionId = '7d1f2e3c-4b5a-4c6d-9e8f-0a1b2c3d4e5f';
  const linkToken = 'link-token-needle';

  final needles = [
    password,
    newPassword,
    email.toLowerCase(),
    googleIdToken,
    reauthToken,
    deviceName.toLowerCase(),
    testUserId,
    sessionId,
    linkToken,
    'access-token-',
    'refresh-token-',
  ];

  test(
    'no secret reaches a log line, an error text or a crash report',
    () async {
      final logs = <String>[];
      final errors = <Object>[];
      final crumbs = <Breadcrumb>[];
      var fail = false;
      final stack = Stack((request) {
        crumbs.add(
          Breadcrumb.http(
            url: Uri.parse('${request.uri}#u=$testUserId&t=$linkToken')
                .replace(userInfo: 'user:$password'),
            method: request.method,
            statusCode: fail ? 400 : 200,
          ),
        );
        final echo = jsonEncode(request.data);
        if (fail) {
          return FakeHttpAdapter.json({
            'status': 400,
            'code': 'validation_failed',
            'detail': 'rejected $echo for $email',
            'title': password,
            'errors': {
              'password': ['password_breached'],
              echo: [email],
            },
            'correlationId': 'corr-$deviceName',
          }, status: 400);
        }
        return switch (request.path) {
          '/v1/auth/register' => FakeHttpAdapter.empty(202),
          '/v1/auth/reauth' => FakeHttpAdapter.json({
            'reauthToken': reauthToken,
            'expiresAt': authNow
                .add(const Duration(minutes: 5))
                .toIso8601String(),
          }),
          '/v1/me/password' => FakeHttpAdapter.json({
            'removedSignInMethods': [
              {
                'provider': 'google',
                'displayName': email,
                'inboxProven': false,
              },
            ],
          }),
          _ => FakeHttpAdapter.json(tokenPairJson(email: email)),
        };
      });
      final service = AuthService(
        api: stack.api,
        session: stack.session,
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'en',
        readDeviceName: () async =>
            (userName: deviceName, manufacturer: 'Xiaomi', model: 'Redmi'),
      );

      Future<void> attempt(Future<void> Function() call) async {
        try {
          await call();
        } on Object catch (error) {
          errors.add(error);
          debugPrint('flow failed: $error');
        }
      }

      final previousDebugPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add('$message');
      addTearDown(() => debugPrint = previousDebugPrint);
      var now = authNow;
      await runZoned(
        () => withClock(Clock(() => now), () async {
          for (final failing in [false, true]) {
            fail = failing;
            await attempt(
              () => service.register(email: email, password: password),
            );
            await attempt(
              () => service.signIn(email: email, password: password),
            );
            // The access token is close to expiry: the next call refreshes.
            now = now.add(const Duration(minutes: 15));
            await attempt(() => stack.api.me());
            await attempt(() async {
              final token = await service.reauthWithPassword(
                ReauthPurpose.changePassword,
                password,
              );
              await stack.api.changePassword(
                const ChangePasswordRequest(newPassword: newPassword),
                reauthToken: token,
              );
            });
            await attempt(() => service.signInWithGoogle(googleIdToken));
            await attempt(() async {
              final token = await service.reauthWithGoogle(
                ReauthPurpose.unlinkGoogle,
                googleIdToken,
              );
              await stack.api.unlinkGoogle(reauthToken: token);
            });
            await attempt(() async {
              final token = await service.reauthWithPassword(
                ReauthPurpose.linkGoogle,
                password,
              );
              await stack.api.linkGoogle(
                const LinkGoogleRequest(idToken: googleIdToken),
                reauthToken: token,
              );
            });
            // Google's chooser on the phone failing, with the address and
            // the token in the plugin's own description and details.
            await attempt(
              () => PluginGoogleIdTokens(
                'web-client',
                plugin: _FailingGoogle(
                  const GoogleSignInException(
                    code: GoogleSignInExceptionCode.unknownError,
                    description: 'No credential available: $email',
                    details: googleIdToken,
                  ),
                ),
              ).pick(),
            );
            await attempt(() => stack.api.revokeSession(sessionId));
            await attempt(
              () => stack.api.verifyEmail(
                const EmailLinkRequest(userId: testUserId, token: linkToken),
                signedIn: true,
              ),
            );
          }
        }),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => logs.add(line),
        ),
      );

      // Controls: every failing flow failed, with a code; the raw
      // breadcrumbs and log lines did hold what the scrubbing must remove.
      expect(
        errors.whereType<ErrorWithCode>().map((e) => e.code),
        contains('validation_failed'),
      );
      expect(errors, hasLength(greaterThanOrEqualTo(7)));
      final raw = jsonEncode([for (final crumb in crumbs) crumb.toJson()]);
      for (final secret in [linkToken, sessionId, testUserId, password]) {
        expect(raw, contains(secret));
      }
      expect(logs.where((l) => l.startsWith('flow failed')), isNotEmpty);
      // A Dio error that carries the whole token pair in its response, as a
      // careless catch might pass it on.
      final options = RequestOptions(path: '/v1/auth/login');
      errors.add(
        DioException.badResponse(
          statusCode: 200,
          requestOptions: options,
          response: Response<Object?>(
            requestOptions: options,
            data: tokenPairJson(email: email),
          ),
        ),
      );

      final reports = [
        for (final error in errors)
          jsonEncode(
            scrubEvent(
              SentryEvent(
                throwable: error,
                exceptions: [
                  SentryException(
                    type: '${error.runtimeType}',
                    value: '$error',
                    throwable: error,
                  ),
                ],
                breadcrumbs: [...crumbs],
              ),
              Hint(),
            ).toJson(),
          ),
      ];

      final haystacks = {
        'logs': logs.join('\n'),
        'error texts': errors
            .whereType<Exception>()
            .where((e) => e is! DioException)
            .join('\n'),
        'crash reports': reports.join('\n'),
      };
      for (final MapEntry(key: where, value: text) in haystacks.entries) {
        final lower = text.toLowerCase();
        for (final needle in needles) {
          expect(lower, isNot(contains(needle.toLowerCase())), reason: where);
        }
      }
      // The breadcrumbs kept what they may.
      expect(reports.first, contains('/v1/sessions/:id'));
      expect(reports.first, contains('/v1/auth/login'));
    },
  );

  test('the app client has no request logger', () {
    final container = createTestContainer();
    final dio = container.read(apiClientProvider);

    expect(dio.interceptors.whereType<LogInterceptor>(), isEmpty);
  });
}

/// Google's plugin failing on the phone with [error].
final class _FailingGoogle extends Fake implements GoogleSignIn {
  new(this.error);

  final GoogleSignInException error;

  @override
  Future<void> initialize({
    String? clientId,
    String? serverClientId,
    String? nonce,
    String? hostedDomain,
  }) async {}

  @override
  Future<GoogleSignInAccount> authenticate({
    List<String> scopeHint = const [],
  }) async => throw error;
}
