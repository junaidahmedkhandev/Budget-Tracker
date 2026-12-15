import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';
import 'package:kitaab/core/platform/device_name_source.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

void main() {
  Future<void> timed(Future<void> Function() body) =>
      withClock(Clock.fixed(authNow), body);

  AuthService serviceOf(
    Stack stack, {
    DeviceNameParts parts = (
      userName: 'Ali\u2019s phone \u200f',
      manufacturer: 'Xiaomi',
      model: '2201117TG',
    ),
  }) => AuthService(
    api: stack.api,
    session: stack.session,
    appVersion: '1.4.0',
    platform: 'android',
    language: () => 'ur',
    readDeviceName: () async => parts,
  );

  Map<String, Object?> bodyOf(RequestOptions request) =>
      jsonDecode(jsonEncode(request.data)) as Map<String, Object?>;

  test('sign-in sends this device, with the cleaned name, and starts the '
      'session', () async {
    final stack = Stack((_) => FakeHttpAdapter.json(tokenPairJson()));
    await timed(() async {
      final pair = await serviceOf(stack)
          .signIn(email: 'someone@example.com', password: 'correct horse');
      expect(pair.user.id, testUserId);
    });

    final login = stack.to('/v1/auth/login').single;
    expect(bodyOf(login), {
      'email': 'someone@example.com',
      'password': 'correct horse',
      'device': {
        'deviceId': stack.session.deviceId,
        'deviceName': 'Ali\u2019s phone',
        'platform': 'android',
        'appVersion': '1.4.0',
      },
    });
    expect(login.headers['X-Device-Id'], stack.session.deviceId);
    expect(stack.session.state, isA<SignedIn>());
  });

  test('without a user-set name, the maker and model are sent', () async {
    final stack = Stack((_) => FakeHttpAdapter.json(tokenPairJson()));
    await timed(
      () => serviceOf(
        stack,
        parts: (userName: null, manufacturer: 'Xiaomi', model: 'Redmi Note 11'),
      ).signIn(email: 'a@example.com', password: 'p'),
    );

    final device = bodyOf(stack.to('/v1/auth/login').single)['device']!;
    expect((device as Map)['deviceName'], 'Xiaomi Redmi Note 11');
  });

  test('a name the server still refuses is replaced by the ASCII model, '
      'once', () async {
    var calls = 0;
    final stack = Stack(
      (_) => ++calls == 1
          ? FakeHttpAdapter.json({
              'status': 400,
              'code': 'validation_failed',
              'errors': {
                'device.deviceName': ['device_name_invalid'],
              },
            }, status: 400)
          : FakeHttpAdapter.json(tokenPairJson()),
    );
    await timed(
      () => serviceOf(
        stack,
        parts: (
          userName: 'Phone \u{1FAE8}',
          manufacturer: 'Xiaomi',
          model: 'Redmi \u{1FAE8} 11',
        ),
      ).signIn(email: 'a@example.com', password: 'p'),
    );

    final names = [
      for (final request in stack.adapter.requests)
        (bodyOf(request)['device']! as Map)['deviceName'],
    ];
    expect(names, ['Phone \u{1FAE8}', 'Redmi 11']);
    expect(stack.session.state, isA<SignedIn>());
  });

  test('other validation errors are not retried', () async {
    final stack = Stack(
      (_) => FakeHttpAdapter.json({
        'status': 400,
        'code': 'validation_failed',
        'errors': {
          'email': ['email_invalid'],
        },
      }, status: 400),
    );
    await timed(() async {
      await expectLater(
        serviceOf(stack).signIn(email: 'x', password: 'p'),
        throwsA(
          isA<ApiProblem>().having(
            (p) => p.fieldCode('email'),
            'field',
            'email_invalid',
          ),
        ),
      );
    });

    expect(stack.adapter.requests, hasLength(1));
    expect(stack.session.state, isA<SignedOut>());
  });

  test('a wrong password leaves the device signed out', () async {
    final stack = Stack((_) => unauthorized('auth_invalid_credentials'));
    await timed(() async {
      await expectLater(
        serviceOf(stack).signIn(email: 'a@example.com', password: 'wrong'),
        throwsA(
          isA<ApiProblem>().having(
            (p) => p.code,
            'code',
            'auth_invalid_credentials',
          ),
        ),
      );
    });

    expect(stack.session.state, isA<SignedOut>());
  });

  test('sign-up sends the UI language for the emails', () async {
    final stack = Stack((_) => FakeHttpAdapter.empty(202));
    await timed(
      () =>
          serviceOf(stack)
              .register(email: 'new@example.com', password: 'a long password'),
    );

    expect(bodyOf(stack.to('/v1/auth/register').single), {
      'email': 'new@example.com',
      'password': 'a long password',
      'locale': 'ur',
    });
  });

  test('Google sign-in sends the ID token with this device', () async {
    final stack = Stack((_) => FakeHttpAdapter.json(tokenPairJson()));
    await timed(() => serviceOf(stack).signInWithGoogle('google-id-token'));

    final body = bodyOf(stack.to('/v1/auth/google').single);
    expect(body['idToken'], 'google-id-token');
    expect(body['locale'], 'ur');
    expect(stack.session.state, isA<SignedIn>());
  });

  test('a re-auth token is returned for one call and never stored', () async {
    final stack = Stack(
      (request) => request.path == '/v1/auth/reauth'
          ? FakeHttpAdapter.json({
              'reauthToken': 'reauth-secret',
              'expiresAt': authNow
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
            })
          : FakeHttpAdapter.json(tokenPairJson()),
    );
    String? token;
    await timed(() async {
      await stack.session.start(tokenPair());
      token = await serviceOf(stack)
          .reauthWithPassword(ReauthPurpose.deleteAccount, 'my password');
    });

    expect(token, 'reauth-secret');
    expect(bodyOf(stack.to('/v1/auth/reauth').single), {
      'purpose': 'delete_account',
      'password': 'my password',
      'googleIdToken': null,
    });
    expect(
      stack.store.values.values.any((v) => v.contains('reauth-secret')),
      isFalse,
    );
    expect(ReauthPurpose.values.map((p) => p.apiName), [
      'change_password',
      'change_email',
      'link_google',
      'unlink_google',
      'delete_account',
    ]);
  });

  group('sign-out', () {
    test('tells the server, then signs out here', () async {
      final stack = Stack((_) => FakeHttpAdapter.empty(204));
      await timed(() async {
        await stack.session.start(tokenPair());
        await serviceOf(stack).signOut();
      });

      expect(
        stack.to('/v1/auth/logout').single.headers['Authorization'],
        'Bearer access-token-1',
      );
      expect(
        stack.session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.userSignedOut,
        ),
      );
    });

    test('offline, it signs out here all the same', () async {
      final stack = Stack(
        (request) => throw DioException.connectionError(
          requestOptions: request,
          reason: 'offline',
        ),
      );
      await timed(() async {
        await stack.session.start(tokenPair());
        await serviceOf(stack).signOut();
      });

      expect(stack.session.state, isA<SignedOut>());
    });

    test('a server that does not answer in time does not hold it up', () async {
      final stack = Stack((_) => FakeHttpAdapter.empty(204));
      // The logout call never gets an answer.
      final never = Completer<void>();
      stack.dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/v1/auth/logout') {
              unawaited(never.future.then((_) => handler.next(options)));
            } else {
              handler.next(options);
            }
          },
        ),
      );
      final service = AuthService(
        api: stack.api,
        session: stack.session,
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'en',
        readDeviceName: () async =>
            (userName: null, manufacturer: '', model: 'x'),
        logoutTimeout: const Duration(milliseconds: 20),
      );
      await timed(() async {
        await stack.session.start(tokenPair());
        await service.signOut();
      });

      expect(stack.session.state, isA<SignedOut>());
    });

    test('a Google step that never answers does not hold it up, and runs '
        'only once this device is signed out', () async {
      final stack = Stack((_) => FakeHttpAdapter.empty(204));
      final google = _StuckGoogle(stack.session);
      final service = AuthService(
        api: stack.api,
        session: stack.session,
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'en',
        readDeviceName: () async =>
            (userName: null, manufacturer: '', model: 'x'),
        googleSignOutTimeout: const Duration(milliseconds: 20),
        google: google,
      );
      await timed(() async {
        await stack.session.start(tokenPair());
        await service.signOut();
      });

      expect(google.signOuts, 1);
      expect(google.stateWhenAsked, isA<SignedOut>());
      expect(stack.session.state, isA<SignedOut>());
      expect(stack.to('/v1/auth/logout'), hasLength(1));
    });

    test('signed out already, nothing is sent', () async {
      final stack = Stack((_) => FakeHttpAdapter.empty(204));
      await timed(() => serviceOf(stack).signOut());

      expect(stack.adapter.requests, isEmpty);
    });
  });

  test('the API wrapper reads every account call', () async {
    final stack = Stack((request) {
      return switch (request.path) {
        '/v1/me' when request.method == 'GET' => FakeHttpAdapter.json({
          'id': testUserId,
          'email': 'someone@example.com',
          'emailVerified': true,
          'hasPassword': true,
          'providers': <Object?>[],
          'locale': 'en',
          'createdAt': authNow.toIso8601String(),
        }),
        '/v1/sessions' when request.method == 'GET' => FakeHttpAdapter.json([
          {
            'id': 's-1',
            'deviceName': 'Redmi Note 11',
            'platform': 'android',
            'appVersion': '1.4.0',
            'createdAt': authNow.toIso8601String(),
            'lastSeenAt': authNow.toIso8601String(),
            'current': true,
          },
        ]),
        '/v1/me/password' => FakeHttpAdapter.json({
          'removedSignInMethods': <Object?>[],
        }),
        _ => FakeHttpAdapter.empty(204),
      };
    });
    await timed(() async {
      final api = stack.api;
      await stack.session.start(tokenPair());
      expect((await api.me()).emailVerified, isTrue);
      expect((await api.sessions()).single.current, isTrue);
      await api.updateMe(const UpdateMeRequest(locale: 'ur'));
      expect(
        (await api.changePassword(
          const ChangePasswordRequest(newPassword: 'n'),
          reauthToken: 'r1',
        )).removedSignInMethods,
        isEmpty,
      );
      await api.changeEmail(
        const ChangeEmailRequest(newEmail: 'b@example.com'),
        reauthToken: 'r2',
      );
      const link = EmailLinkRequest(userId: testUserId, token: 't');
      await api.verifyEmail(link, signedIn: true);
      await api.verifyEmail(link, signedIn: false);
      await api.confirmEmailChange(link, signedIn: false);
      await api.revertEmailChange(link);
      await api.resendVerification(const EmailRequest(email: 'a@x.pk'));
      await api.forgotPassword(const EmailRequest(email: 'a@x.pk'));
      await api.resetPassword(
        const ResetPasswordRequest(userId: 'u', token: 't', newPassword: 'n'),
      );
      await api.restoreAccount(
        const RestoreAccountRequest(userId: 'u', token: 't', newPassword: 'n'),
      );
      await api.revokeSession('a/b');
      await api.revokeOtherSessions();
      await api.deleteAccount(reauthToken: 'r3');
    });

    final paths = stack.adapter.requests.map((r) => '${r.method} ${r.path}');
    expect(paths, contains('DELETE /v1/sessions/a%2Fb'));
    final verify = stack.to('/v1/auth/email/verify');
    expect(verify[0].headers['Authorization'], 'Bearer access-token-1');
    expect(verify[1].headers.containsKey('Authorization'), isFalse);
    expect(stack.to('/v1/me/email').single.headers[reauthHeader], 'r2');
  });

  test('a body that breaks the contract is unexpected_response, without '
      'its text', () async {
    final stack = Stack(
      (_) => FakeHttpAdapter.json({'accessToken': 'leaked-token'}),
    );
    await timed(() async {
      await expectLater(
        stack.api.login(loginRequest()),
        throwsA(
          isA<ApiProblem>()
              .having((p) => p.code, 'code', ApiProblem.unexpectedResponse)
              .having((p) => '$p', 'text', isNot(contains('leaked'))),
        ),
      );
      final empty = Stack((_) => FakeHttpAdapter.empty(200));
      await expectLater(
        empty.api.login(loginRequest()),
        throwsA(isA<ApiProblem>()),
      );
    });
  });
}

/// A Google plugin whose sign-out never finishes; it notes the session's
/// state when it's asked.
final class _StuckGoogle implements GoogleIdTokens {
  new(this._session);

  final AuthSession _session;
  int signOuts = 0;
  AuthState? stateWhenAsked;

  @override
  bool get available => true;

  @override
  Future<String?> pick() async => null;

  @override
  Future<void> signOut() {
    signOuts++;
    stateWhenAsked = _session.state;
    return Completer<void>().future;
  }
}
