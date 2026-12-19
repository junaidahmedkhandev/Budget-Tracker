import 'package:dio/dio.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_session.dart';

/// Guests talk to the API only for what they start themselves (PLAN §19
/// Phase 2 item 6, 2D plan §3): while no one is signed in, a call goes out
/// only if it is public (marked [authSkipExtra]): `GET /v1/config`, and the
/// sign-in, account and email-link calls of 2C's screens. Anything else
/// fails here, before it leaves the phone, as [guestCallRefused].
class GuestAllowListInterceptor extends Interceptor {
  new({required this.session});

  /// Read when needed, so the session and the client can refer to each
  /// other.
  final AuthSession Function() session;

  /// A call a guest may not make. App-only; a bug if it is ever seen.
  static const guestCallRefused = 'guest_call_refused';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[authSkipExtra] == true) {
      handler.next(options);
      return;
    }
    final current = session();
    await current.load();
    if (current.state is SignedIn) {
      handler.next(options);
      return;
    }
    handler.reject(
      DioException(
        requestOptions: options,
        error: const ApiProblem(guestCallRefused),
      ),
    );
  }
}
