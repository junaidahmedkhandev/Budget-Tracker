import 'package:dio/dio.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_session.dart';

/// Adds the session's access token to app calls (2C plan §3):
///
/// - before a call, a token close to expiry is refreshed (one refresh for
///   all waiting calls);
/// - after `401 auth_token_expired` or `auth_token_invalid`, it refreshes and
///   sends the call once more, unless the call carried a re-auth token
///   (ADR-0028: sent once, never retried);
/// - after an answer that ends the session (`auth_session_revoked`,
///   `auth_account_deactivated`, …), the session ends on this device.
///
/// Calls marked with [authSkipExtra] pass through untouched.
class AuthInterceptor extends Interceptor {
  new({required this.session, required this.dio});

  /// Read when needed, so the session and the client can refer to each
  /// other.
  final AuthSession Function() session;
  final Dio Function() dio;

  static const _generationExtra = 'kitaab.auth.generation';
  static const _versionExtra = 'kitaab.auth.accessVersion';
  static const _retriedExtra = 'kitaab.auth.retried';

  static const _refreshable = {'auth_token_expired', 'auth_token_invalid'};

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[authSkipExtra] == true) {
      handler.next(options);
      return;
    }
    try {
      final authorization = await session().authorization();
      if (authorization != null) {
        options.headers['Authorization'] = 'Bearer ${authorization.token}';
        options.extra[_generationExtra] = authorization.generation;
        options.extra[_versionExtra] = authorization.accessVersion;
      } else {
        options.headers.remove('Authorization');
      }
      handler.next(options);
    } on ApiProblem catch (problem) {
      handler.reject(DioException(requestOptions: options, error: problem));
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final generation = options.extra[_generationExtra];
    if (err.response?.statusCode != 401 || generation is! int) {
      handler.next(err);
      return;
    }
    final code = ApiProblem.fromDio(err).code;
    final current = session();
    if (_refreshable.contains(code) &&
        options.extra[_retriedExtra] != true &&
        !options.headers.containsKey(reauthHeader)) {
      try {
        await current.refresh(
          rejectedVersion: options.extra[_versionExtra] as int?,
        );
        options.extra[_retriedExtra] = true;
        handler.resolve(await dio().fetch<Object?>(options));
      } on DioException catch (retryError) {
        handler.next(retryError);
      } on ApiProblem catch (problem) {
        handler.next(
          DioException(
            requestOptions: options,
            response: err.response,
            error: problem,
          ),
        );
      }
      return;
    }
    await current.endFor(generation, code);
    handler.next(err);
  }
}
