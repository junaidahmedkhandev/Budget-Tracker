import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/account/application/email_link_actions.dart';

import '../../helpers/account_app.dart';
import '../../helpers/auth_fixtures.dart';
import '../../helpers/auth_stack.dart';
import '../../helpers/test_app.dart';

void main() {
  const otherUser = '0190a1b2-c3d4-7e5f-8a9b-ffffffffffff';

  EmailLink link(
    EmailLinkPage page, {
    String userId = testUserId,
    bool pasted = false,
  }) => EmailLink(page: page, userId: userId, token: 'tok', pasted: pasted);

  late Stack stack;
  late CountingClipboard clipboard;
  late EmailLinkActions actions;
  late int refreshes;
  ResponseBody Function(RequestOptions)? answer;

  setUp(() {
    answer = null;
    refreshes = 0;
    clipboard = CountingClipboard();
    stack = Stack(
      (request) => answer?.call(request) ?? FakeHttpAdapter.empty(204),
    );
    actions = EmailLinkActions(
      api: stack.api,
      session: stack.session,
      clipboard: clipboard,
      refreshProfile: () async => refreshes++,
    );
  });

  Future<void> run(Future<void> Function() body) =>
      withClock(Clock.fixed(authNow), body);

  Future<void> signIn() => run(() => stack.session.start(tokenPair()));

  ResponseBody tokenInvalid(RequestOptions _) => FakeHttpAdapter.json({
    'status': 400,
    'code': 'validation_failed',
    'errors': {
      'token': ['token_invalid'],
    },
  }, status: 400);

  group('verify', () {
    test(
      'signed in as the link user, sends the session and refreshes',
      () async {
        await signIn();

        await run(() => actions.verifyEmail(link(EmailLinkPage.verifyEmail)));

        final request = stack.to('/v1/auth/email/verify').single;
        expect(request.headers['Authorization'], 'Bearer access-token-1');
        expect(request.data, {'userId': testUserId, 'token': 'tok'});
        expect(refreshes, 1);
      },
    );

    test('compares the user ID without case', () async {
      await signIn();

      await run(
        () => actions.verifyEmail(
          link(EmailLinkPage.verifyEmail, userId: testUserId.toUpperCase()),
        ),
      );

      expect(
        stack.to('/v1/auth/email/verify').single.headers['Authorization'],
        isNotNull,
      );
    });

    test('for another user, or signed out, sends no session', () async {
      await run(() => actions.verifyEmail(link(EmailLinkPage.verifyEmail)));
      await signIn();
      await run(
        () => actions.verifyEmail(
          link(EmailLinkPage.verifyEmail, userId: otherUser),
        ),
      );

      for (final request in stack.to('/v1/auth/email/verify')) {
        expect(request.headers.containsKey('Authorization'), isFalse);
      }
      expect(refreshes, 0);
    });
  });

  group('reset', () {
    test('signs this device out when it was the link user', () async {
      await signIn();

      await run(
        () => actions.resetPassword(
          link(EmailLinkPage.resetPassword),
          'new password 1',
        ),
      );

      expect(stack.to('/v1/auth/password/reset').single.data, {
        'userId': testUserId,
        'token': 'tok',
        'newPassword': 'new password 1',
      });
      expect(stack.session.state, isA<SignedOut>());
    });

    test('keeps another account signed in', () async {
      await signIn();

      await run(
        () => actions.resetPassword(
          link(EmailLinkPage.resetPassword, userId: otherUser),
          'new password 1',
        ),
      );

      expect(stack.session.state, isA<SignedIn>());
    });

    test('a refused link keeps the session', () async {
      await signIn();
      answer = tokenInvalid;

      await expectLater(
        run(
          () => actions.resetPassword(
            link(EmailLinkPage.resetPassword),
            'new password 1',
          ),
        ),
        throwsA(isA<ApiProblem>()),
      );
      expect(stack.session.state, isA<SignedIn>());
    });
  });

  test('confirm sends the session for the link user only', () async {
    await signIn();

    await run(() => actions.confirmEmail(link(EmailLinkPage.confirmEmail)));
    await run(
      () => actions.confirmEmail(
        link(EmailLinkPage.confirmEmail, userId: otherUser),
      ),
    );

    final [mine, other] = stack.to('/v1/me/email/confirm');
    expect(mine.headers['Authorization'], 'Bearer access-token-1');
    expect(other.headers.containsKey('Authorization'), isFalse);
    expect(refreshes, 1);
  });

  test('revert signs the link user out', () async {
    await signIn();

    await run(() => actions.revertEmail(link(EmailLinkPage.revertEmail)));

    expect(
      stack
          .to('/v1/me/email/revert')
          .single
          .headers
          .containsKey('Authorization'),
      isFalse,
    );
    expect(stack.session.state, isA<SignedOut>());
  });

  test('restore sends the new password', () async {
    await run(
      () => actions.restoreAccount(
        link(EmailLinkPage.restoreAccount),
        'kept password 2',
      ),
    );

    expect(stack.to('/v1/auth/account/restore').single.data, {
      'userId': testUserId,
      'token': 'tok',
      'newPassword': 'kept password 2',
    });
  });

  group('the clipboard', () {
    test('is cleared after a pasted link succeeds, on every page', () async {
      await run(() async {
        await actions.verifyEmail(
          link(EmailLinkPage.verifyEmail, pasted: true),
        );
        await actions.resetPassword(
          link(EmailLinkPage.resetPassword, pasted: true),
          'new password 1',
        );
        await actions.confirmEmail(
          link(EmailLinkPage.confirmEmail, pasted: true),
        );
        await actions.revertEmail(
          link(EmailLinkPage.revertEmail, pasted: true),
        );
        await actions.restoreAccount(
          link(EmailLinkPage.restoreAccount, pasted: true),
          'kept password 2',
        );
      });

      expect(clipboard.clears, 5);
    });

    test('is left alone after a failure', () async {
      answer = tokenInvalid;

      await expectLater(
        run(
          () => actions.verifyEmail(
            link(EmailLinkPage.verifyEmail, pasted: true),
          ),
        ),
        throwsA(isA<ApiProblem>()),
      );
      expect(clipboard.clears, 0);
    });

    test('is left alone for a link opened from the email', () async {
      await run(() => actions.verifyEmail(link(EmailLinkPage.verifyEmail)));

      expect(clipboard.clears, 0);
    });
  });
}
