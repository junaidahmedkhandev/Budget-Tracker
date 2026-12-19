@Tags(['api'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/api/guest_allow_list.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_interceptor.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/features/account/application/account_actions.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:uuid/uuid.dart';

import '../helpers/map_auth_secret_store.dart';

/// The app's real client stack (the guest allow-list, device headers, tokens,
/// refresh) and session against the real API from docker compose (2C plan
/// §9), with Mailpit's API for the email links. Run with
/// `KITAAB_API_URL=http://localhost:8080 flutter test --tags api`; skipped
/// without it. One account goes through the whole flow, so the tests run in
/// order and share it.
///
/// The server's rate limits are left as they are: a 429 is waited out
/// (`Retry-After`, at most 65 s) and the call sent again. Each run makes
/// three calls to endpoints under the account-email limit: the register, and
/// `POST /v1/me/email` twice (the limiter counts the second call before the
/// re-auth check refuses it). That limit is 5 an hour per IP address and 3 an
/// hour per email address, so a second run within the hour goes over the
/// per-IP limit: locally, restart the api container first (`docker compose -f
/// infra/docker-compose.yml restart api`). CI starts a new one every run.
void main() {
  final apiUrl = Platform.environment['KITAAB_API_URL'];
  final mailpitUrl =
      Platform.environment['KITAAB_MAILPIT_URL'] ?? 'http://localhost:8025';
  final skip = apiUrl == null || apiUrl.isEmpty
      ? 'Set KITAAB_API_URL (the API from docker compose) to run.'
      : null;

  final run = const Uuid().v4().substring(0, 8);
  final email = 'api-test-$run@example.com';
  final newEmail = 'api-test-$run-new@example.com';
  const password = 'first password for the api test';
  const newPassword = 'second password for the api test';

  late Device a;
  late Device b;
  late Mailpit mailpit;

  setUpAll(() {
    if (skip != null) {
      return;
    }
    a = Device(apiUrl!, 'Phone A');
    b = Device(apiUrl, 'Phone B');
    mailpit = Mailpit(mailpitUrl);
  });

  group('the app against the API', skip: skip, () {
    test("a guest's account call stops on the phone; its public calls "
        'reach the API', () async {
      final guest = Device(apiUrl!, 'Phone C');

      await expectLater(
        guest.dio.get<void>('/v1/me'),
        throwsA(
          isA<DioException>().having(
            (e) => ApiProblem.fromDio(e).code,
            'code',
            GuestAllowListInterceptor.guestCallRefused,
          ),
        ),
      );

      final config = await guest.dio.get<Map<String, Object?>>(
        '/v1/config',
        queryParameters: {'platform': 'android', 'appVersion': '1.4.0'},
        options: Options(extra: const {authSkipExtra: true}),
      );
      expect(config.statusCode, 200);
    });

    test('signs up, signs in, and verifies the address with the email '
        'link, signed in', () async {
      await patiently(
        () => a.service.register(email: email, password: password),
      );
      await patiently(() => a.service.signIn(email: email, password: password));
      expect(a.session.state, isA<SignedIn>());

      final link = await mailpit.link(to: email, page: 'verify-email');
      await patiently(
        () => a.api.verifyEmail(
          EmailLinkRequest(userId: link.userId, token: link.token),
          signedIn: true,
        ),
      );

      final me = await a.api.me();
      expect(me.email, email);
      expect(me.emailVerified, isTrue);
      expect(me.hasPassword, isTrue);
      expect(link.userId, me.id);
      expect(
        [for (final p in me.providers) (p.provider, p.inboxProven)],
        [('password', false)],
      );
    });

    test('reads the free plan from GET /v1/entitlements, signed in (PLAN '
        '§19 Phase 2 item 8)', () async {
      final entitlements = await a.api.entitlements();

      expect(entitlements.plan, 'free');
      expect(entitlements.features, isEmpty);
      expect(entitlements.quotas, isEmpty);
    });

    test('rotates the refresh token, and a lost answer gets the same '
        'successor (the 60 s grace)', () async {
      final old = a.storedRefreshToken();
      final request = RefreshRequest(
        refreshToken: old,
        deviceId: a.session.deviceId,
      );
      final first = await patiently(() => a.api.refresh(request));
      final again = await patiently(() => a.api.refresh(request));

      expect(first.refreshToken, isNot(old));
      expect(again.refreshToken, first.refreshToken);
      await a.session.start(again);

      // The session's own refresh, through the interceptor.
      await a.session.refresh();
      expect(a.storedRefreshToken(), isNot(first.refreshToken));
      expect((await a.api.me()).email, email);
    });

    test('changes the password after a re-auth; nothing else is '
        'removed', () async {
      final step = await patientStep(
        () => a.actions.withPassword(
          ReauthPurpose.changePassword,
          password,
          (token) => a.actions.changePassword(newPassword, token),
        ),
      );

      final result = (step as ReauthDone<ChangePasswordResult>).value;
      expect(result.removedSignInMethods, isEmpty);
      expect(a.session.state, isA<SignedIn>());
      expect(a.profiles.single.hasPassword, isTrue);
    });

    test('a re-auth token works once', () async {
      final token = await patiently(
        () => a.service.reauthWithPassword(
          ReauthPurpose.changeEmail,
          newPassword,
        ),
      );
      await a.api.changeEmail(
        ChangeEmailRequest(newEmail: newEmail),
        reauthToken: token,
      );
      await expectLater(
        a.api.changeEmail(
          ChangeEmailRequest(newEmail: newEmail),
          reauthToken: token,
        ),
        throwsA(
          isA<ApiProblem>().having(
            (p) => p.code,
            'code',
            'auth_reauth_required',
          ),
        ),
      );
    });

    test('confirms the new address from its email', () async {
      final link = await mailpit.link(to: newEmail, page: 'confirm-email');
      await patiently(
        () => a.api.confirmEmailChange(
          EmailLinkRequest(userId: link.userId, token: link.token),
          signedIn: true,
        ),
      );

      expect((await a.api.me()).email, newEmail);
    });

    test('a refresh token used again after its successor was used ends that '
        'session (reuse)', () async {
      await patiently(
        () => b.service.signIn(email: newEmail, password: newPassword),
      );
      final sessions = await b.api.sessions();
      expect(sessions, hasLength(2));
      expect(sessions.where((s) => s.current).single.deviceName, 'Phone B');

      final stolen = b.storedRefreshToken();
      final next = await patiently(
        () => b.api.refresh(
          RefreshRequest(refreshToken: stolen, deviceId: b.session.deviceId),
        ),
      );
      await patiently(
        () => b.api.refresh(
          RefreshRequest(
            refreshToken: next.refreshToken,
            deviceId: b.session.deviceId,
          ),
        ),
      );
      await expectLater(
        patiently(
          () => b.api.refresh(
            RefreshRequest(refreshToken: stolen, deviceId: b.session.deviceId),
          ),
        ),
        throwsA(
          isA<ApiProblem>().having(
            (p) => p.code,
            'code',
            'auth_refresh_reuse_detected',
          ),
        ),
      );
      // The app's session finds out on its next call.
      await expectLater(b.api.me(), throwsA(isA<ApiProblem>()));
      expect(b.session.state, isA<SignedOut>());
    });

    test('five wrong re-auth passwords end the session', () async {
      await patiently(
        () => b.service.signIn(email: newEmail, password: newPassword),
      );
      final codes = <String>[];
      for (var i = 0; i < 5; i++) {
        try {
          await patiently(
            () => b.service.reauthWithPassword(
              ReauthPurpose.deleteAccount,
              'a wrong password $i',
            ),
          );
        } on ApiProblem catch (problem) {
          codes.add(problem.code);
        }
      }

      expect(codes, [
        ...List.filled(4, 'auth_invalid_credentials'),
        'auth_session_revoked',
      ]);
      expect(
        b.session.state,
        isA<SignedOut>().having(
          (s) => s.reason,
          'reason',
          SignOutReason.sessionEnded,
        ),
      );
    });

    test(
      'deleting the account signs out its other devices as deleted',
      () async {
        await patiently(
          () => b.service.signIn(email: newEmail, password: newPassword),
        );
        final step = await patientStep(
          () => a.actions.withPassword<void>(
            ReauthPurpose.deleteAccount,
            newPassword,
            a.actions.deleteAccount,
          ),
        );
        expect(step, isA<ReauthDone<void>>());
        await a.actions.finishDeletion();
        expect(
          a.session.state,
          isA<SignedOut>().having(
            (s) => s.reason,
            'reason',
            SignOutReason.accountDeleted,
          ),
        );

        await expectLater(
          b.api.me(),
          throwsA(
            isA<ApiProblem>().having(
              (p) => p.code,
              'code',
              'auth_account_deactivated',
            ),
          ),
        );
        expect(
          b.session.state,
          isA<SignedOut>().having(
            (s) => s.reason,
            'reason',
            SignOutReason.accountDeleted,
          ),
        );
      },
    );
  });
}

/// [patiently] for a re-auth step: a 429 on the re-auth itself is waited out
/// too (nothing was sent with a re-auth token then).
Future<ReauthStep<T>> patientStep<T>(Future<ReauthStep<T>> Function() call) =>
    patiently(() async {
      final step = await call();
      if (step case ReauthFailed(:final problem, fromAction: false)
          when problem.code == 'rate_limited') {
        throw problem;
      }
      return step;
    });

/// Sends [call] again after a 429, waiting `Retry-After` (at most 65 s), up
/// to three times.
Future<T> patiently<T>(Future<T> Function() call) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await call();
    } on ApiProblem catch (problem) {
      if (problem.code != 'rate_limited' || attempt == 3) {
        rethrow;
      }
      final wait = problem.retryAfter ?? const Duration(seconds: 5);
      await Future<void>.delayed(
        wait > const Duration(seconds: 65) ? const Duration(seconds: 65) : wait,
      );
    }
  }
}

/// One install of the app: its own secure storage, device ID and session.
final class Device {
  new(String baseUrl, String deviceName) {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    api = AuthApi(dio);
    session = AuthSession(store: store, transport: api);
    dio.interceptors.addAll([
      GuestAllowListInterceptor(session: () => session),
      AppRequestInterceptor(
        deviceId: () async {
          await session.load();
          return session.deviceId;
        },
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'en',
        onVersionUnsupported: () {},
        onServiceMaintenance: () {},
      ),
      AuthInterceptor(session: () => session, dio: () => dio),
    ]);
    service = AuthService(
      api: api,
      session: session,
      appVersion: '1.4.0',
      platform: 'android',
      language: () => 'en',
      readDeviceName: () async =>
          (userName: deviceName, manufacturer: 'Xiaomi', model: 'Redmi'),
    );
    actions = AccountActions(
      service: service,
      api: api,
      session: session,
      refreshProfile: () async => profiles.add(await api.me()),
    );
  }

  final store = MapAuthSecretStore();
  late final Dio dio;
  late final AuthApi api;
  late final AuthSession session;
  late final AuthService service;
  late final AccountActions actions;

  /// Each `GET /v1/me` the account actions fetched afterwards.
  final profiles = <MeDto>[];

  String storedRefreshToken() {
    final stored = store.values[AuthSession.sessionKey]!;
    return RegExp('"refreshToken":"([^"]+)"').firstMatch(stored)!.group(1)!;
  }
}

/// Mailpit's API (the local SMTP catcher in docker compose).
final class Mailpit {
  new(String baseUrl) : _dio = Dio(BaseOptions(baseUrl: baseUrl));

  final Dio _dio;

  /// The `{LinkBaseUrl}/<page>#u=<userId>&t=<token>` link in the newest
  /// email to [to], waiting up to 30 s for it. It's read with the app's own
  /// parser ([EmailLink.fromUri]), so the parser meets the real links.
  Future<({String userId, String token})> link({
    required String to,
    required String page,
  }) async {
    final pattern = RegExp('https?://[^\\s<>"]+/$page#[^\\s<>"]+');
    for (var i = 0; i < 30; i++) {
      final list = await _dio.get<Map<String, Object?>>(
        '/api/v1/messages',
        queryParameters: {'limit': 200},
      );
      final messages = (list.data!['messages']! as List<Object?>)
          .cast<Map<String, Object?>>();
      for (final message in messages) {
        final recipients = (message['To']! as List<Object?>)
            .cast<Map<String, Object?>>()
            .map((r) => '${r['Address']}'.toLowerCase());
        if (!recipients.contains(to.toLowerCase())) {
          continue;
        }
        final full = await _dio.get<Map<String, Object?>>(
          '/api/v1/message/${message['ID']}',
        );
        final match = pattern.firstMatch('${full.data!['Text']}');
        if (match != null) {
          final link = EmailLink.fromUri(Uri.parse(match.group(0)!));
          if (link == null || link.page.path != page) {
            throw StateError('The app refused the emailed $page link');
          }
          return (userId: link.userId, token: link.token);
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw StateError('No $page email for the test address in Mailpit');
  }
}
