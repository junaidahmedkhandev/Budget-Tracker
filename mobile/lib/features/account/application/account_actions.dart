import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'account_actions.g.dart';

/// What one re-auth and the call it authorizes came to (ADR-0028).
sealed class ReauthStep<T> {
  const new();
}

/// The call succeeded.
final class ReauthDone<T> extends ReauthStep<T> {
  const new(this.value);

  final T value;
}

/// The re-auth or the call failed. With [fromAction] false the re-auth
/// itself failed (a wrong password, a 429, offline), and nothing was sent
/// with a re-auth token. With [fromAction] true the call was sent once and
/// refused; [problem]'s `auth_reauth_required` means "confirm again".
final class ReauthFailed<T> extends ReauthStep<T> {
  const new(this.problem, {required this.fromAction});

  final ApiProblem problem;
  final bool fromAction;

  /// The password typed into the re-auth isn't the account's.
  bool get wrongPassword =>
      !fromAction && problem.code == 'auth_invalid_credentials';

  /// The call refused the token: a new re-auth is needed, never the old token.
  bool get confirmAgain => fromAction && problem.code == _reauthRequired;

  static const _reauthRequired = 'auth_reauth_required';
}

/// The session ended while it ran: the fifth wrong password
/// (`auth_session_revoked`), a session revoked elsewhere, or a deleted
/// account. The session already signed this device out.
final class ReauthSignedOut<T> extends ReauthStep<T> {
  const new();
}

/// The account actions behind a re-auth (2C plan §2): change or add the
/// password, change the address, delete the account.
///
/// A re-auth token lives in one local variable for one call: it's sent once
/// in `X-Reauth-Token`, never stored, and never sent again, whatever the
/// answer (the interceptor doesn't retry a call that carries one either).
class AccountActions {
  new({
    required this.service,
    required this.api,
    required this.session,
    required this.refreshProfile,
  });

  final AuthService service;
  final AuthApi api;
  final AuthSession session;
  final Future<void> Function() refreshProfile;

  /// Re-authenticates with [password] for [purpose], then runs [call] once
  /// with the token. Never throws an [ApiProblem]: every outcome is a step.
  Future<ReauthStep<T>> withPassword<T>(
    ReauthPurpose purpose,
    String password,
    Future<T> Function(String reauthToken) call,
  ) async {
    final generation = session.generation;
    final String reauthToken;
    try {
      reauthToken = await service.reauthWithPassword(purpose, password);
    } on ApiProblem catch (problem) {
      return _failed(problem, generation, fromAction: false);
    }
    try {
      return ReauthDone(await call(reauthToken));
    } on ApiProblem catch (problem) {
      return _failed(problem, generation, fromAction: true);
    }
  }

  /// `POST /v1/me/password`: adds or changes the password. Every other
  /// session ends, and the Google links that aren't inbox-proven are removed
  /// (the answer names them). The account is fetched again afterwards.
  Future<ChangePasswordResult> changePassword(
    String newPassword,
    String reauthToken,
  ) async {
    final result = await api.changePassword(
      ChangePasswordRequest(newPassword: newPassword),
      reauthToken: reauthToken,
    );
    await _refreshQuietly();
    return result;
  }

  /// `POST /v1/me/email`: always 202, whether or not the new address can be
  /// used (no enumeration, PLAN §10.2). The address changes only when the
  /// new one confirms it.
  Future<void> changeEmail(String newEmail, String reauthToken) =>
      api.changeEmail(
        ChangeEmailRequest(newEmail: newEmail),
        reauthToken: reauthToken,
      );

  /// `DELETE /v1/me` → 202: the server deactivated the account and ended
  /// every session, this one too. [finishDeletion] then signs this device
  /// out.
  Future<void> deleteAccount(String reauthToken) =>
      api.deleteAccount(reauthToken: reauthToken);

  /// Signs this device out as deleted, so the app shows what happens next
  /// and removes the account's data (its cached details).
  Future<void> finishDeletion() =>
      session.signOut(SignOutReason.accountDeleted);

  ReauthStep<T> _failed<T>(
    ApiProblem problem,
    int generation, {
    required bool fromAction,
  }) {
    if (session.state is SignedOut || session.generation != generation) {
      return ReauthSignedOut<T>();
    }
    return ReauthFailed<T>(problem, fromAction: fromAction);
  }

  Future<void> _refreshQuietly() async {
    try {
      await refreshProfile();
    } on ApiProblem {
      // The account screen fetches it again.
    }
  }
}

@Riverpod(keepAlive: true)
AccountActions accountActions(Ref ref) => AccountActions(
  service: ref.watch(authServiceProvider),
  api: ref.watch(authApiProvider),
  session: ref.watch(authSessionProvider),
  refreshProfile: () => ref.read(accountProfileProvider.notifier).refresh(),
);
