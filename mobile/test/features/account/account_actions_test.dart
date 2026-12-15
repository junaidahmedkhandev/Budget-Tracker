import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/features/account/application/account_actions.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

void main() {
  const reauthToken = 'reauth-token-secret';

  late Stack stack;
  late AccountActions actions;
  late int refreshes;
  ResponseBody? Function(RequestOptions)? answer;

  setUp(() {
    answer = null;
    refreshes = 0;
    stack = Stack(
      (request) =>
          answer?.call(request) ??
          switch (request.path) {
            '/v1/auth/reauth' => FakeHttpAdapter.json({
              'reauthToken': reauthToken,
              'expiresAt': authNow
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
            }),
            '/v1/me/password' => FakeHttpAdapter.json({
              'removedSignInMethods': <Object?>[],
            }),
            _ => FakeHttpAdapter.empty(204),
          },
    );
    actions = AccountActions(
      service: AuthService(
        api: stack.api,
        session: stack.session,
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'en',
      ),
      api: stack.api,
      session: stack.session,
      refreshProfile: () async => refreshes++,
    );
  });

  Future<T> run<T>(Future<T> Function() body) =>
      withClock(Clock.fixed(authNow), body);

  Future<void> signIn() => run(() => stack.session.start(tokenPair()));

  /// Every request that carried a re-auth token.
  List<RequestOptions> withToken() => [
    for (final request in stack.adapter.requests)
      if (request.headers.containsKey(reauthHeader)) request,
  ];

  Future<ReauthStep<void>> changeEmail([String password = 'my password']) =>
      run(
        () => actions.withPassword<void>(
          ReauthPurpose.changeEmail,
          password,
          (token) => actions.changeEmail('new@example.com', token),
        ),
      );

  group('re-auth, then the call once', () {
    test('sends the password for the purpose, then the token once', () async {
      await signIn();

      final step = await changeEmail();

      expect(step, isA<ReauthDone<void>>());
      expect(stack.to('/v1/auth/reauth').single.data, {
        'purpose': 'change_email',
        'password': 'my password',
        'googleIdToken': null,
      });
      final sent = withToken().single;
      expect(sent.path, '/v1/me/email');
      expect(sent.headers[reauthHeader], reauthToken);
      expect(sent.data, {'newEmail': 'new@example.com'});
    });

    test(
      'a wrong password says so, and nothing is sent with a token',
      () async {
        await signIn();
        answer = (request) => request.path == '/v1/auth/reauth'
            ? unauthorized('auth_invalid_credentials')
            : null;

        final step = await changeEmail();

        expect(
          step,
          isA<ReauthFailed<void>>()
              .having((s) => s.wrongPassword, 'wrongPassword', isTrue)
              .having((s) => s.fromAction, 'fromAction', isFalse),
        );
        expect(withToken(), isEmpty);
        expect(stack.session.state, isA<SignedIn>());
      },
    );

    test('the fifth wrong password ends the session on this device', () async {
      await signIn();
      answer = (request) => request.path == '/v1/auth/reauth'
          ? unauthorized('auth_session_revoked')
          : null;

      final step = await changeEmail();

      expect(step, isA<ReauthSignedOut<void>>());
      expect(
        stack.session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.sessionEnded,
        ),
      );
      expect(withToken(), isEmpty);
    });

    test('a call that refuses the token asks for a new re-auth, and the old '
        'token is never sent again', () async {
      await signIn();
      answer = (request) => request.path == '/v1/me/email'
          ? problemBody(403, 'auth_reauth_required')
          : null;

      final step = await changeEmail();

      expect(
        step,
        isA<ReauthFailed<void>>().having(
          (s) => s.confirmAgain,
          'confirmAgain',
          isTrue,
        ),
      );
      expect(withToken(), hasLength(1));
    });

    test('a call whose answer is lost is not sent again', () async {
      await signIn();
      answer = (request) => request.path == '/v1/me/email'
          ? throw DioException.connectionError(
              requestOptions: request,
              reason: 'reset',
            )
          : null;

      final step = await changeEmail();

      expect(
        step,
        isA<ReauthFailed<void>>()
            .having((s) => s.fromAction, 'fromAction', isTrue)
            .having((s) => s.problem.isNetwork, 'isNetwork', isTrue),
      );
      expect(withToken(), hasLength(1));
    });

    test('an expired access token on the call is not refreshed and sent '
        'again with the same re-auth token', () async {
      await signIn();
      answer = (request) => request.path == '/v1/me/email'
          ? unauthorized('auth_token_expired')
          : null;

      final step = await changeEmail();

      expect(step, isA<ReauthFailed<void>>());
      expect(withToken(), hasLength(1));
      expect(stack.to('/v1/auth/refresh'), isEmpty);
    });

    test('a 429 on the re-auth keeps its wait, with nothing sent', () async {
      await signIn();
      answer = (request) => request.path == '/v1/auth/reauth'
          ? problemBody(
              429,
              'rate_limited',
              headers: {
                'retry-after': ['12'],
              },
            )
          : null;

      final step = await changeEmail();

      expect(
        step,
        isA<ReauthFailed<void>>().having(
          (s) => s.problem.retryAfter,
          'retryAfter',
          const Duration(seconds: 12),
        ),
      );
      expect(withToken(), isEmpty);
    });

    test('offline, the re-auth fails and nothing is sent', () async {
      await signIn();
      answer = (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'offline',
      );

      final step = await changeEmail();

      expect(
        step,
        isA<ReauthFailed<void>>()
            .having((s) => s.fromAction, 'fromAction', isFalse)
            .having((s) => s.problem.isNetwork, 'isNetwork', isTrue),
      );
      expect(withToken(), isEmpty);
    });

    test('an account deleted elsewhere ends as signed out', () async {
      await signIn();
      answer = (request) => request.path == '/v1/auth/reauth'
          ? unauthorized('auth_account_deactivated')
          : null;

      expect(await changeEmail(), isA<ReauthSignedOut<void>>());
      expect(
        stack.session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.accountDeleted,
        ),
      );
    });
  });

  group('the actions', () {
    test('a password change names what it removed and fetches the account '
        'again', () async {
      await signIn();
      answer = (request) => request.path == '/v1/me/password'
          ? FakeHttpAdapter.json({
              'removedSignInMethods': [
                {
                  'provider': 'google',
                  'displayName': 'other@gmail.com',
                  'inboxProven': false,
                },
              ],
            })
          : null;

      final step = await run(
        () => actions.withPassword<ChangePasswordResult>(
          ReauthPurpose.changePassword,
          'my password',
          (token) => actions.changePassword('a new password!', token),
        ),
      );

      final done = step as ReauthDone<ChangePasswordResult>;
      expect(
        done.value.removedSignInMethods.single.displayName,
        'other@gmail.com',
      );
      expect(withToken().single.data, {'newPassword': 'a new password!'});
      expect(refreshes, 1);
    });

    test(
      'a refused password change is an action failure with its field',
      () async {
        await signIn();
        answer = (request) => request.path == '/v1/me/password'
            ? fieldProblem('newPassword', 'password_breached')
            : null;

        final step = await run(
          () => actions.withPassword(
            ReauthPurpose.changePassword,
            'my password',
            (token) => actions.changePassword('a breached one', token),
          ),
        );

        expect(
          step,
          isA<ReauthFailed<Object?>>()
              .having((s) => s.fromAction, 'fromAction', isTrue)
              .having(
                (s) => s.problem.fieldCode('newPassword'),
                'field',
                'password_breached',
              ),
        );
        expect(refreshes, 0);
      },
    );

    test('deleting sends DELETE /v1/me with the token; finishing signs this '
        'device out as deleted', () async {
      await signIn();

      final step = await run(
        () => actions.withPassword<void>(
          ReauthPurpose.deleteAccount,
          'my password',
          actions.deleteAccount,
        ),
      );
      await run(actions.finishDeletion);

      expect(step, isA<ReauthDone<void>>());
      expect(
        stack.to('/v1/auth/reauth').single.data,
        containsPair('purpose', 'delete_account'),
      );
      final sent = withToken().single;
      expect((sent.method, sent.path), ('DELETE', '/v1/me'));
      expect(
        stack.session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.accountDeleted,
        ),
      );
      expect(stack.to('/v1/auth/logout'), isEmpty);
    });

    test(
      'a profile refresh that fails after a password change is ignored',
      () async {
        await signIn();
        actions = AccountActions(
          service: actions.service,
          api: actions.api,
          session: actions.session,
          refreshProfile: () async =>
              throw const ApiProblem(ApiProblem.networkUnavailable),
        );

        final step = await run(
          () => actions.withPassword(
            ReauthPurpose.changePassword,
            'my password',
            (token) => actions.changePassword('a new password!', token),
          ),
        );

        expect(step, isA<ReauthDone<Object?>>());
      },
    );
  });

  group('Google (push 5)', () {
    const idToken = 'google-id-token-secret';

    test('re-auth with Google sends the ID token, not a password, then the '
        'token once', () async {
      await signIn();

      final step = await run(
        () => actions.withGoogle<void>(
          ReauthPurpose.deleteAccount,
          idToken,
          actions.deleteAccount,
        ),
      );

      expect(step, isA<ReauthDone<void>>());
      expect(stack.to('/v1/auth/reauth').single.data, {
        'purpose': 'delete_account',
        'password': null,
        'googleIdToken': idToken,
      });
      expect(withToken().single.headers[reauthHeader], reauthToken);
    });

    test('another Google account is "not the linked one", not a wrong '
        'password', () async {
      await signIn();
      answer = (request) => request.path == '/v1/auth/reauth'
          ? unauthorized('auth_invalid_credentials')
          : null;

      final step = await run(
        () => actions.withGoogle<void>(
          ReauthPurpose.unlinkGoogle,
          idToken,
          actions.unlinkGoogle,
        ),
      );

      expect(
        step,
        isA<ReauthFailed<void>>()
            .having((s) => s.wrongGoogleAccount, 'wrongGoogleAccount', isTrue)
            .having((s) => s.wrongPassword, 'wrongPassword', isFalse)
            .having((s) => s.withGoogle, 'withGoogle', isTrue),
      );
      expect(withToken(), isEmpty);
      expect(stack.session.state, isA<SignedIn>());
    });

    test('a wrong password is never "the wrong Google account"', () async {
      await signIn();
      answer = (request) => request.path == '/v1/auth/reauth'
          ? unauthorized('auth_invalid_credentials')
          : null;

      final step = await changeEmail();

      expect(
        step,
        isA<ReauthFailed<void>>().having(
          (s) => s.wrongGoogleAccount,
          'wrongGoogleAccount',
          isFalse,
        ),
      );
    });

    test('adding Google sends the ID token with the re-auth token once, '
        'then fetches the account', () async {
      await signIn();

      final step = await run(
        () => actions.withPassword<void>(
          ReauthPurpose.linkGoogle,
          'my password',
          (token) => actions.linkGoogle(idToken, token),
        ),
      );

      expect(step, isA<ReauthDone<void>>());
      expect(
        stack.to('/v1/auth/reauth').single.data,
        containsPair('purpose', 'link_google'),
      );
      final sent = withToken().single;
      expect((sent.method, sent.path), ('POST', '/v1/me/google'));
      expect(sent.data, {'idToken': idToken});
      expect(sent.headers[reauthHeader], reauthToken);
      expect(refreshes, 1);
    });

    test("a refused add is the call's problem, sent once", () async {
      await signIn();
      answer = (request) => request.path == '/v1/me/google'
          ? problemBody(409, 'auth_provider_conflict')
          : null;

      final step = await run(
        () => actions.withPassword<void>(
          ReauthPurpose.linkGoogle,
          'my password',
          (token) => actions.linkGoogle(idToken, token),
        ),
      );

      expect(
        step,
        isA<ReauthFailed<void>>()
            .having((s) => s.fromAction, 'fromAction', isTrue)
            .having((s) => s.problem.code, 'code', 'auth_provider_conflict'),
      );
      expect(withToken(), hasLength(1));
      expect(refreshes, 0);
    });

    test('removing Google sends DELETE /v1/me/google with the token, then '
        'fetches the account', () async {
      await signIn();

      final step = await run(
        () => actions.withPassword<void>(
          ReauthPurpose.unlinkGoogle,
          'my password',
          actions.unlinkGoogle,
        ),
      );

      expect(step, isA<ReauthDone<void>>());
      final sent = withToken().single;
      expect((sent.method, sent.path), ('DELETE', '/v1/me/google'));
      expect(refreshes, 1);
    });
  });
}
