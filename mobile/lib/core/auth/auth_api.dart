import 'package:dio/dio.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_session.dart';

/// The `Options.extra` key that keeps the auth interceptor off a call: the
/// calls made before there is a session (sign-in, sign-up, email links) and
/// the refresh itself.
const authSkipExtra = 'kitaab.auth.skip';

/// The `X-Reauth-Token` header (ADR-0028): sent once, never retried.
const reauthHeader = 'X-Reauth-Token';

/// The API's sign-in and account calls (PLAN §10.2–§10.3). Every failure is
/// an [ApiProblem]; nothing here keeps a password or a token.
class AuthApi implements SessionTransport {
  new(this._dio);

  final Dio _dio;

  static final _public = Options(extra: const {authSkipExtra: true});

  Future<void> register(RegisterRequest request) => _send(
    () => _dio.post<void>(
      '/v1/auth/register',
      data: request.toJson(),
      options: _public,
    ),
  );

  Future<TokenPair> login(LoginRequest request) => _json(
    () => _dio.post<Map<String, Object?>>(
      '/v1/auth/login',
      data: request.toJson(),
      options: _public,
    ),
    TokenPair.fromJson,
  );

  Future<TokenPair> signInWithGoogle(GoogleSignInRequest request) => _json(
    () => _dio.post<Map<String, Object?>>(
      '/v1/auth/google',
      data: request.toJson(),
      options: _public,
    ),
    TokenPair.fromJson,
  );

  /// Never through the auth interceptor: it's the interceptor's own call.
  @override
  Future<TokenPair> refresh(RefreshRequest request) => _json(
    () => _dio.post<Map<String, Object?>>(
      '/v1/auth/refresh',
      data: request.toJson(),
      options: _public,
    ),
    TokenPair.fromJson,
  );

  Future<void> logout() => _send(() => _dio.post<void>('/v1/auth/logout'));

  Future<ReauthResult> reauth(ReauthRequest request) => _json(
    () => _dio.post<Map<String, Object?>>(
      '/v1/auth/reauth',
      data: request.toJson(),
    ),
    ReauthResult.fromJson,
  );

  /// Signed in, this proves the inbox owner holds the session (PLAN §10.2).
  Future<void> verifyEmail(
    EmailLinkRequest request, {
    required bool signedIn,
  }) => _send(
    () => _dio.post<void>(
      '/v1/auth/email/verify',
      data: request.toJson(),
      options: signedIn ? null : _public,
    ),
  );

  Future<void> resendVerification(EmailRequest request) => _send(
    () => _dio.post<void>(
      '/v1/auth/email/resend',
      data: request.toJson(),
      options: _public,
    ),
  );

  Future<void> forgotPassword(EmailRequest request) => _send(
    () => _dio.post<void>(
      '/v1/auth/password/forgot',
      data: request.toJson(),
      options: _public,
    ),
  );

  Future<void> resetPassword(ResetPasswordRequest request) => _send(
    () => _dio.post<void>(
      '/v1/auth/password/reset',
      data: request.toJson(),
      options: _public,
    ),
  );

  Future<void> restoreAccount(RestoreAccountRequest request) => _send(
    () => _dio.post<void>(
      '/v1/auth/account/restore',
      data: request.toJson(),
      options: _public,
    ),
  );

  Future<MeDto> me() =>
      _json(() => _dio.get<Map<String, Object?>>('/v1/me'), MeDto.fromJson);

  /// The account's plan, features and quotas (PLAN §19 Phase 2 item 8).
  Future<EntitlementsDto> entitlements() => _json(
    () => _dio.get<Map<String, Object?>>('/v1/entitlements'),
    EntitlementsDto.fromJson,
  );

  Future<void> updateMe(UpdateMeRequest request) =>
      _send(() => _dio.patch<void>('/v1/me', data: request.toJson()));

  Future<ChangePasswordResult> changePassword(
    ChangePasswordRequest request, {
    required String reauthToken,
  }) => _json(
    () => _dio.post<Map<String, Object?>>(
      '/v1/me/password',
      data: request.toJson(),
      options: _reauth(reauthToken),
    ),
    ChangePasswordResult.fromJson,
  );

  Future<void> changeEmail(
    ChangeEmailRequest request, {
    required String reauthToken,
  }) => _send(
    () => _dio.post<void>(
      '/v1/me/email',
      data: request.toJson(),
      options: _reauth(reauthToken),
    ),
  );

  /// With the session when [signedIn] (the link's user is this device's).
  Future<void> confirmEmailChange(
    EmailLinkRequest request, {
    required bool signedIn,
  }) => _send(
    () => _dio.post<void>(
      '/v1/me/email/confirm',
      data: request.toJson(),
      options: signedIn ? null : _public,
    ),
  );

  Future<void> revertEmailChange(EmailLinkRequest request) => _send(
    () => _dio.post<void>(
      '/v1/me/email/revert',
      data: request.toJson(),
      options: _public,
    ),
  );

  /// `POST /v1/me/google` → 204, after a password re-auth (`link_google`).
  Future<void> linkGoogle(
    LinkGoogleRequest request, {
    required String reauthToken,
  }) => _send(
    () => _dio.post<void>(
      '/v1/me/google',
      data: request.toJson(),
      options: _reauth(reauthToken),
    ),
  );

  /// `DELETE /v1/me/google` → 204, after a re-auth (`unlink_google`).
  Future<void> unlinkGoogle({required String reauthToken}) => _send(
    () => _dio.delete<void>('/v1/me/google', options: _reauth(reauthToken)),
  );

  Future<void> deleteAccount({required String reauthToken}) =>
      _send(() => _dio.delete<void>('/v1/me', options: _reauth(reauthToken)));

  Future<List<SessionDto>> sessions() => _json(
    () => _dio.get<List<Object?>>('/v1/sessions'),
    (list) => [
      for (final item in list.cast<Map<String, Object?>>())
        SessionDto.fromJson(item),
    ],
  );

  Future<void> revokeSession(String sessionId) => _send(
    () => _dio.delete<void>('/v1/sessions/${Uri.encodeComponent(sessionId)}'),
  );

  Future<void> revokeOtherSessions() =>
      _send(() => _dio.delete<void>('/v1/sessions'));

  /// A re-auth token goes out once (ADR-0028): a call that carries one is
  /// never retried by the interceptor.
  static Options _reauth(String token) =>
      Options(headers: {reauthHeader: token});

  static Future<void> _send(Future<Response<void>> Function() call) async {
    try {
      await call();
    } on DioException catch (error) {
      throw ApiProblem.fromDio(error);
    }
  }

  static Future<R> _json<T extends Object, R>(
    Future<Response<T>> Function() call,
    R Function(T body) read,
  ) async {
    final Response<T> response;
    try {
      response = await call();
    } on DioException catch (error) {
      throw ApiProblem.fromDio(error);
    }
    final body = response.data;
    if (body == null) {
      throw ApiProblem(
        ApiProblem.unexpectedResponse,
        status: response.statusCode,
      );
    }
    try {
      return read(body);
    } on Object {
      // A body that doesn't match the contract (a TypeError or a
      // FormatException whose message could quote the body).
      throw ApiProblem(
        ApiProblem.unexpectedResponse,
        status: response.statusCode,
      );
    }
  }
}
