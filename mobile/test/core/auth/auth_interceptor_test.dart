import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_session.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

void main() {
  late DateTime now;

  setUp(() => now = authNow);

  Future<void> timed(Future<void> Function() body) =>
      withClock(Clock(() => now), body);

  test('every call carries the device headers; a signed-in call carries the '
      'access token, a public one never does', () async {
    final stack = Stack((request) => FakeHttpAdapter.json(tokenPairJson()));
    await timed(() async {
      await stack.api.login(loginRequest());
      await stack.session.start(tokenPair());
      await stack.dio.get<Object?>('/v1/me');
      await stack.api.login(loginRequest());
    });

    final [firstLogin, me, secondLogin] = stack.adapter.requests;
    for (final request in stack.adapter.requests) {
      expect(request.headers['X-Device-Id'], stack.session.deviceId);
      expect(request.headers['X-App-Version'], '1.4.0');
      expect(request.headers['X-Platform'], 'android');
      expect(request.headers['Accept-Language'], 'ur');
    }
    expect(firstLogin.headers.containsKey('Authorization'), isFalse);
    expect(me.headers['Authorization'], 'Bearer access-token-1');
    expect(secondLogin.headers.containsKey('Authorization'), isFalse);
  });

  test('signed out, a call goes without a token', () async {
    final stack = Stack((_) => FakeHttpAdapter.json(<String, Object?>{}));
    await timed(() => stack.dio.get<Object?>('/v1/config'));

    expect(
      stack.adapter.requests.single.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  test('a token close to expiry is refreshed before the call', () async {
    final stack = Stack(
      (request) => request.path == '/v1/auth/refresh'
          ? FakeHttpAdapter.json(tokenPairJson(n: 2, now: now))
          : FakeHttpAdapter.json(<String, Object?>{}),
    );
    await timed(() async {
      await stack.session.start(tokenPair());
      now = authNow.add(const Duration(minutes: 14, seconds: 30));
      await stack.dio.get<Object?>('/v1/me');
    });

    final refresh = stack.to('/v1/auth/refresh').single;
    expect(refresh.headers.containsKey('Authorization'), isFalse);
    expect(refresh.data, {
      'refreshToken': 'refresh-token-1',
      'deviceId': stack.session.deviceId,
    });
    expect(
      stack.to('/v1/me').single.headers['Authorization'],
      'Bearer access-token-2',
    );
  });

  for (final code in ['auth_token_expired', 'auth_token_invalid']) {
    test('$code refreshes and sends the call once more', () async {
      // Recorded as sent: the retry reuses (and updates) the same options.
      final sent = <Object?>[];
      final stack = Stack((request) {
        if (request.path == '/v1/auth/refresh') {
          return FakeHttpAdapter.json(tokenPairJson(n: 2));
        }
        sent.add(request.headers['Authorization']);
        return sent.length == 1
            ? unauthorized(code)
            : FakeHttpAdapter.json({'ok': true});
      });
      Response<Object?>? response;
      await timed(() async {
        await stack.session.start(tokenPair());
        response = await stack.dio.get<Object?>('/v1/me');
      });

      expect(response!.data, {'ok': true});
      expect(sent, ['Bearer access-token-1', 'Bearer access-token-2']);
      expect(stack.to('/v1/auth/refresh'), hasLength(1));
    });
  }

  test(
    'a call refused again after the refresh is not sent a third time',
    () async {
      final stack = Stack(
        (request) => request.path == '/v1/auth/refresh'
            ? FakeHttpAdapter.json(tokenPairJson(n: 2))
            : unauthorized('auth_token_expired'),
      );
      await timed(() async {
        await stack.session.start(tokenPair());
        await expectLater(
          stack.api.me(),
          throwsA(
            isA<ApiProblem>().having(
              (p) => p.code,
              'code',
              'auth_token_expired',
            ),
          ),
        );
      });

      expect(stack.to('/v1/me'), hasLength(2));
      expect(stack.session.state, isA<SignedIn>());
    },
  );

  test('a call with a re-auth token is never sent twice (ADR-0028)', () async {
    final stack = Stack(
      (request) => request.path == '/v1/auth/refresh'
          ? FakeHttpAdapter.json(tokenPairJson(n: 2))
          : unauthorized('auth_token_expired'),
    );
    await timed(() async {
      await stack.session.start(tokenPair());
      await expectLater(
        stack.api.deleteAccount(reauthToken: 'reauth-secret'),
        throwsA(isA<ApiProblem>()),
      );
    });

    final sent = stack.adapter.requests
        .where((r) => r.headers[reauthHeader] == 'reauth-secret')
        .toList();
    expect(sent, hasLength(1));
    expect(stack.to('/v1/auth/refresh'), isEmpty);
  });

  test('ten calls refused at once share one refresh', () async {
    var refreshes = 0;
    final stack = Stack((request) {
      if (request.path == '/v1/auth/refresh') {
        refreshes++;
        return FakeHttpAdapter.json(tokenPairJson(n: 2));
      }
      return request.headers['Authorization'] == 'Bearer access-token-1'
          ? unauthorized('auth_token_expired')
          : FakeHttpAdapter.json({'ok': true});
    });
    await timed(() async {
      await stack.session.start(tokenPair());
      await Future.wait([
        for (var i = 0; i < 10; i++) stack.dio.get<Object?>('/v1/me'),
      ]);
    });

    expect(refreshes, 1);
    expect(stack.to('/v1/me'), hasLength(20));
  });

  test('auth_session_revoked on any call signs this device out', () async {
    final stack = Stack((_) => unauthorized('auth_session_revoked'));
    await timed(() async {
      await stack.session.start(tokenPair());
      await expectLater(stack.api.me(), throwsA(isA<ApiProblem>()));
    });

    expect(
      stack.session.state,
      isA<SignedOut>().having(
        (s) => s.reason,
        'reason',
        SignOutReason.sessionEnded,
      ),
    );
    expect(stack.store.values.containsKey(AuthSession.sessionKey), isFalse);
  });

  test('auth_account_deactivated on any call ends it as deleted', () async {
    final stack = Stack((_) => unauthorized('auth_account_deactivated'));
    await timed(() async {
      await stack.session.start(tokenPair());
      await expectLater(stack.api.sessions(), throwsA(isA<ApiProblem>()));
    });

    expect(
      stack.session.state,
      isA<SignedOut>().having(
        (s) => s.reason,
        'reason',
        SignOutReason.accountDeleted,
      ),
    );
  });

  test('a refresh refused while retrying ends the session and reports that '
      'code', () async {
    final stack = Stack(
      (request) => request.path == '/v1/auth/refresh'
          ? unauthorized('auth_refresh_reuse_detected')
          : unauthorized('auth_token_expired'),
    );
    await timed(() async {
      await stack.session.start(tokenPair());
      await expectLater(
        stack.api.me(),
        throwsA(
          isA<ApiProblem>().having(
            (p) => p.code,
            'code',
            'auth_refresh_reuse_detected',
          ),
        ),
      );
    });

    expect(stack.session.state, isA<SignedOut>());
  });

  test('offline before the call: the refresh fails, the call is not sent, '
      'and the session stays', () async {
    final stack = Stack((request) {
      if (request.path == '/v1/auth/refresh') {
        throw DioException.connectionError(
          requestOptions: request,
          reason: 'offline',
        );
      }
      return FakeHttpAdapter.json(<String, Object?>{});
    });
    await timed(() async {
      await stack.session.start(tokenPair());
      now = authNow.add(const Duration(minutes: 20));
      await expectLater(
        stack.api.me(),
        throwsA(isA<ApiProblem>().having((p) => p.isNetwork, 'net', isTrue)),
      );
    });

    expect(stack.to('/v1/me'), isEmpty);
    expect(stack.to('/v1/auth/refresh'), hasLength(2));
    expect(stack.session.state, isA<SignedIn>());
  });

  test(
    'other errors pass through untouched; a 426 shows the forced update',
    () async {
      final stack = Stack(
        (request) => request.path == '/v1/old'
            ? FakeHttpAdapter.json({
                'code': 'app_version_unsupported',
              }, status: 426)
            : FakeHttpAdapter.json({'code': 'not_found'}, status: 404),
      );
      await timed(() async {
        await stack.session.start(tokenPair());
        await expectLater(
          stack.dio.get<Object?>('/v1/missing'),
          throwsA(isA<DioException>()),
        );
        await expectLater(
          stack.dio.get<Object?>('/v1/old'),
          throwsA(isA<DioException>()),
        );
      });

      expect(stack.versionUnsupported, 1);
      expect(stack.session.state, isA<SignedIn>());
      expect(stack.to('/v1/auth/refresh'), isEmpty);
    },
  );
}
