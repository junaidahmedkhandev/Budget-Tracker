import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/stored_session.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/map_auth_secret_store.dart';

/// The session on the device (2C plan §3, ADR-0012).
void main() {
  late MapAuthSecretStore store;
  late FakeTransport transport;
  late List<Object> reported;
  late DateTime now;

  setUp(() {
    store = MapAuthSecretStore();
    transport = FakeTransport();
    reported = [];
    now = authNow;
  });

  AuthSession newSession() => AuthSession(
    store: store,
    transport: transport,
    onError: (error, _) => reported.add(error),
  );

  /// Runs [body] with the test clock, which reads [now] each time.
  Future<void> timed(Future<void> Function() body) =>
      withClock(Clock(() => now), body);

  String? storedRefreshToken() {
    final stored = store.values[AuthSession.sessionKey];
    return stored == null ? null : StoredSession.tryParse(stored)?.refreshToken;
  }

  group('the device ID', () {
    test('is created once, as a random UUID, and kept', () async {
      final first = newSession();
      await first.load();
      final second = newSession();
      await second.load();

      expect(first.deviceId, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(second.deviceId, first.deviceId);
      expect(store.values[AuthSession.deviceIdKey], first.deviceId);
    });

    test('a damaged or unreadable ID is replaced, and its session goes '
        'too: that session is bound to the old ID', () async {
      store.unreadable[AuthSession.deviceIdKey] = 'read_null';
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      await timed(session.load);

      expect(session.deviceId, store.values[AuthSession.deviceIdKey]);
      expect(store.values.containsKey(AuthSession.sessionKey), isFalse);
      expect(session.state, isA<SignedOut>());

      store.values[AuthSession.deviceIdKey] = 'not-a-uuid';
      final again = newSession();
      await again.load();
      expect(again.deviceId, isNot('not-a-uuid'));
    });

    test(
      'an ID that cannot be saved lives in memory and is reported',
      () async {
        store.writeFailureCode = 'storage_full';
        final session = newSession();
        await session.load();

        expect(session.deviceId, matches(RegExp(r'^[0-9a-f-]{36}$')));
        expect(reported.single, isA<SecretStoreFailed>());
        expect('${reported.single}', 'SecretStoreFailed(storage_full)');
      },
    );

    test('is not readable before load', () {
      expect(() => newSession().deviceId, throwsStateError);
    });
  });

  group('the stored session', () {
    test('none means signed out, with no reason', () async {
      final session = newSession();
      expect(session.state, isA<AuthLoading>());
      await timed(session.load);

      expect(
        session.state,
        isA<SignedOut>().having((s) => s.reason, 'r', null),
      );
    });

    test('a stored one means signed in, offline too', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      await timed(session.load);

      expect(
        session.state,
        isA<SignedIn>().having((s) => s.userId, 'id', testUserId),
      );
      expect(transport.requests, isEmpty);
    });

    test('a damaged or unreadable one is deleted', () async {
      store.values[AuthSession.sessionKey] = '{"userId":1}';
      final damaged = newSession();
      await timed(damaged.load);
      expect(damaged.state, isA<SignedOut>());
      expect(store.values.containsKey(AuthSession.sessionKey), isFalse);

      store.unreadable[AuthSession.sessionKey] = 'BAD_DECRYPT';
      final unreadable = newSession();
      await timed(unreadable.load);
      expect(unreadable.state, isA<SignedOut>());
      expect(store.unreadable, isEmpty);
    });

    test('an expired one has ended', () async {
      store.values[AuthSession.sessionKey] = storedSession(
        life: const Duration(seconds: -1),
      );
      final session = newSession();
      await timed(session.load);

      expect(
        session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.sessionEnded,
        ),
      );
      expect(store.values.containsKey(AuthSession.sessionKey), isFalse);
    });

    test('a store that cannot delete is reported, never thrown', () async {
      store
        ..values[AuthSession.sessionKey] = 'damaged'
        ..deleteFailureCode = 'keystore';
      final session = newSession();
      await timed(session.load);

      expect(session.state, isA<SignedOut>());
      expect(reported.single, isA<SecretStoreFailed>());
    });
  });

  group('a sign-in', () {
    test('saves the session before it is used, and keeps the access token '
        'in memory only', () async {
      final session = newSession();
      final states = <AuthState>[];
      session.changes.listen(states.add);
      await timed(() async {
        await session.start(tokenPair(n: 7));
        expect(storedRefreshToken(), 'refresh-token-7');
        expect(
          store.values.values.any((v) => v.contains('access-token')),
          isFalse,
        );
        final authorization = await session.authorization();
        expect(authorization!.token, 'access-token-7');
      });

      expect(states.last, isA<SignedIn>());
      expect(transport.requests, isEmpty);
    });

    test('that cannot be saved is reported and works for this run', () async {
      final session = newSession();
      await session.load();
      store.writeFailureCode = 'keystore';
      await timed(() async {
        await session.start(tokenPair());
        expect((await session.authorization())!.token, 'access-token-1');
      });

      expect(reported.single, isA<SecretStoreFailed>());
    });
  });

  group('the refresh', () {
    test('runs when the access token has less than 60 s left, and saves the '
        'new pair before using it', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair());
        now = authNow.add(const Duration(minutes: 14, seconds: 1));
        transport
          ..answers.add(tokenPair(n: 2, now: now))
          ..onRefresh = () => expect(storedRefreshToken(), 'refresh-token-1');
        final authorization = await session.authorization();

        expect(authorization!.token, 'access-token-2');
        expect(storedRefreshToken(), 'refresh-token-2');
      });

      expect(transport.requests.single.refreshToken, 'refresh-token-1');
      expect(transport.requests.single.deviceId, session.deviceId);
    });

    test('is not needed while the token has more than 60 s left', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair());
        now = authNow.add(const Duration(minutes: 13, seconds: 59));
        await session.authorization();
      });

      expect(transport.requests, isEmpty);
    });

    test('after a restart, the first call refreshes (no access token is '
        'stored)', () async {
      store.values[AuthSession.sessionKey] = storedSession(n: 4);
      final session = newSession();
      transport.answers.add(tokenPair(n: 5));
      await timed(() async {
        expect((await session.authorization())!.token, 'access-token-5');
      });

      expect(transport.requests.single.refreshToken, 'refresh-token-4');
    });

    test('is one refresh for ten waiting calls', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      transport
        ..gate = Completer<void>()
        ..answers.add(tokenPair(n: 2));
      await timed(() async {
        final calls = [for (var i = 0; i < 10; i++) session.authorization()];
        await pumpEventQueue();
        transport.gate!.complete();
        final tokens = await Future.wait(calls);

        expect(tokens.map((a) => a!.token).toSet(), {'access-token-2'});
      });

      expect(transport.requests, hasLength(1));
    });

    test('a lost answer is retried at once with the same token, and the '
        'server gives the same successor (the 60 s grace)', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      transport.answers.addAll([
        const ApiProblem(ApiProblem.networkUnavailable),
        tokenPair(n: 2),
      ]);
      await timed(() async {
        expect((await session.authorization())!.token, 'access-token-2');
      });

      expect(transport.requests.map((r) => r.refreshToken), [
        'refresh-token-1',
        'refresh-token-1',
      ]);
      expect(storedRefreshToken(), 'refresh-token-2');
    });

    test('offline twice keeps the old token stored and the user signed in, '
        'so the next try uses it again', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      transport.answers.addAll([
        const ApiProblem(ApiProblem.networkUnavailable),
        const ApiProblem(ApiProblem.networkUnavailable),
        tokenPair(n: 2),
      ]);
      await timed(() async {
        await expectLater(
          session.authorization(),
          throwsA(isA<ApiProblem>().having((p) => p.isNetwork, 'net', isTrue)),
        );
        expect(session.state, isA<SignedIn>());
        expect(storedRefreshToken(), 'refresh-token-1');

        expect((await session.authorization())!.token, 'access-token-2');
      });

      expect(transport.requests.map((r) => r.refreshToken).toSet(), {
        'refresh-token-1',
      });
    });

    for (final code in [
      'auth_refresh_reuse_detected',
      'auth_refresh_invalid',
      'auth_session_revoked',
    ]) {
      test('$code ends the session: tokens deleted, "session ended"', () async {
        store.values[AuthSession.sessionKey] = storedSession();
        final session = newSession();
        transport.answers.add(ApiProblem(code, status: 401));
        await timed(() async {
          await expectLater(
            session.authorization(),
            throwsA(isA<ApiProblem>().having((p) => p.code, 'code', code)),
          );
        });

        expect(
          session.state,
          isA<SignedOut>().having(
            (s) => s.reason,
            'reason',
            SignOutReason.sessionEnded,
          ),
        );
        expect(store.values.containsKey(AuthSession.sessionKey), isFalse);
        expect(store.values.containsKey(AuthSession.deviceIdKey), isTrue);
      });
    }

    test('auth_account_deactivated ends it as a deleted account', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      transport.answers.add(
        const ApiProblem('auth_account_deactivated', status: 401),
      );
      await timed(() async {
        await expectLater(session.authorization(), throwsA(isA<ApiProblem>()));
      });

      expect(
        session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.accountDeleted,
        ),
      );
    });

    for (final problem in [
      const ApiProblem('internal_error', status: 500),
      const ApiProblem('rate_limited', status: 429),
      const ApiProblem('service_maintenance', status: 503),
    ]) {
      test('${problem.code} keeps the session', () async {
        store.values[AuthSession.sessionKey] = storedSession();
        final session = newSession();
        transport.answers.add(problem);
        await timed(() async {
          await expectLater(session.authorization(), throwsA(same(problem)));
        });

        expect(session.state, isA<SignedIn>());
        expect(storedRefreshToken(), 'refresh-token-1');
        expect(transport.requests, hasLength(1));
      });
    }

    test('a refresh token past its expiry ends the session without asking '
        'the server', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair(refreshLife: const Duration(hours: 1)));
        now = authNow.add(const Duration(hours: 2));
        await expectLater(session.refresh(), throwsA(isA<ApiProblem>()));
      });

      expect(transport.requests, isEmpty);
      expect(session.state, isA<SignedOut>());
    });

    test(
      'signed out, there is nothing to send and nothing to refresh',
      () async {
        final session = newSession();
        await timed(() async {
          expect(await session.authorization(), isNull);
          await expectLater(
            session.refresh(),
            throwsA(
              isA<ApiProblem>().having(
                (p) => p.code,
                'c',
                'auth_token_missing',
              ),
            ),
          );
        });
      },
    );

    test('an answer that arrives after a sign-out is thrown away', () async {
      store.values[AuthSession.sessionKey] = storedSession();
      final session = newSession();
      transport
        ..gate = Completer<void>()
        ..answers.add(tokenPair(n: 2));
      await timed(() async {
        final refresh = session.refresh();
        await pumpEventQueue();
        await session.signOut();
        transport.gate!.complete();
        await refresh;
      });

      expect(session.state, isA<SignedOut>());
      expect(store.values.containsKey(AuthSession.sessionKey), isFalse);
      expect(await session.authorization(), isNull);
    });

    test('a refused access token is refreshed once; one that was already '
        'replaced is not', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair());
        final first = (await session.authorization())!;
        transport.answers.add(tokenPair(n: 2));

        await session.refresh(rejectedVersion: first.accessVersion);
        expect((await session.authorization())!.token, 'access-token-2');

        await session.refresh(rejectedVersion: first.accessVersion);
      });

      expect(transport.requests, hasLength(1));
    });
  });

  group('ending a session for an answer', () {
    test('only ends the session the call was sent with', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair());
        final old = (await session.authorization())!.generation;
        await session.start(tokenPair(n: 2));

        expect(await session.endFor(old, 'auth_session_revoked'), isFalse);
        expect(session.state, isA<SignedIn>());

        final current = (await session.authorization())!.generation;
        expect(await session.endFor(current, 'auth_token_expired'), isFalse);
        expect(await session.endFor(current, 'auth_session_revoked'), isTrue);
        expect(session.state, isA<SignedOut>());
      });
    });

    test('auth_account_deactivated ends it as deleted', () async {
      final session = newSession();
      await timed(() async {
        await session.start(tokenPair());
        final generation = (await session.authorization())!.generation;
        await session.endFor(generation, 'auth_account_deactivated');
      });

      expect(
        session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.accountDeleted,
        ),
      );
    });
  });

  test('signing out deletes the session and keeps the device ID', () async {
    final session = newSession();
    await timed(() async {
      await session.start(tokenPair());
      await session.signOut();
    });

    expect(
      session.state,
      isA<SignedOut>().having(
        (s) => s.reason,
        'reason',
        SignOutReason.userSignedOut,
      ),
    );
    expect(store.values.keys, [AuthSession.deviceIdKey]);
  });

  test('a stored session never prints its token', () {
    final stored = StoredSession.tryParse(storedSession())!;
    expect('$stored', isNot(contains('refresh-token')));
    expect(StoredSession.tryParse('not json'), isNull);
    expect(StoredSession.tryParse('[]'), isNull);
  });
}
