import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'check_email.g.dart';

/// Why the "Check your email" screen is shown. Each can mean several emails,
/// or none, depending on the address (PLAN §10.2: no account enumeration),
/// so the screen reads the same for every address and promises no lifetime.
enum CheckEmailReason {
  /// After Create account when the automatic sign-in failed. Register sends
  /// a verify link (24 h), a finish-sign-up link, an "already registered"
  /// notice, a "keep my account" link, or nothing (Register.cs).
  signUp,

  /// After Forgot password: a reset link (1 h), a "keep my account" link, or
  /// nothing (PasswordReset.cs).
  forgotPassword,
}

/// The address and reason the "Check your email" screen shows, in memory
/// only (not in the route, where the router could report it).
@immutable
final class CheckEmailRequest {
  const new({required this.email, required this.reason});

  final String email;
  final CheckEmailReason reason;

  @override
  String toString() => 'CheckEmailRequest(${reason.name})';
}

/// Holds the request between the form that made it and the screen.
class CheckEmailTarget {
  CheckEmailRequest? request;
}

@Riverpod(keepAlive: true)
CheckEmailTarget checkEmailTarget(Ref ref) => CheckEmailTarget();

/// "Send again" on the "Check your email" screen: the same kind of request
/// again. Always 202 for every address (PLAN §10.2).
Future<void> sendAgain(AuthApi api, CheckEmailRequest request) {
  final body = EmailRequest(email: request.email);
  return switch (request.reason) {
    CheckEmailReason.signUp => api.resendVerification(body),
    CheckEmailReason.forgotPassword => api.forgotPassword(body),
  };
}
