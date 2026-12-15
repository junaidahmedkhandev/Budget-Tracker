import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/platform/clipboard_cleaner.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'email_link_actions.g.dart';

/// What each email link does in the app (2C plan §2.1), the same as the
/// website will (2F). Each throws the call's ApiProblem on failure. After a
/// success, a pasted link's clipboard is emptied (owner's addition b); a
/// failed one leaves it, so the user can try again.
class EmailLinkActions {
  new({
    required this.api,
    required this.session,
    required this.clipboard,
    required this.refreshProfile,
  });

  final AuthApi api;
  final AuthSession session;
  final ClipboardCleaner clipboard;
  final Future<void> Function() refreshProfile;

  /// `POST /v1/auth/email/verify`, with this device's access token when it's
  /// signed in to the link's account: that also confirms the password and
  /// proves the Google links (PLAN §10.2). The interceptor refreshes a token
  /// that is about to expire first.
  Future<void> verifyEmail(EmailLink link) async {
    final signedIn = await _signedInAs(link);
    await api.verifyEmail(_request(link), signedIn: signedIn);
    await _succeeded(link);
    if (signedIn) {
      await _refreshQuietly();
    }
  }

  /// `POST /v1/auth/password/reset`. Every session of the account ends, so
  /// this device signs out too when it was signed in to it.
  Future<void> resetPassword(EmailLink link, String newPassword) async {
    await api.resetPassword(
      ResetPasswordRequest(
        userId: link.userId,
        token: link.token,
        newPassword: newPassword,
      ),
    );
    await _succeeded(link);
    await _signOutIfSignedInAs(link);
  }

  /// `POST /v1/me/email/confirm`, signed in when this device is signed in to
  /// the link's account.
  Future<void> confirmEmail(EmailLink link) async {
    final signedIn = await _signedInAs(link);
    await api.confirmEmailChange(_request(link), signedIn: signedIn);
    await _succeeded(link);
    if (signedIn) {
      await _refreshQuietly();
    }
  }

  /// `POST /v1/me/email/revert`: the old address back, the password and
  /// Google removed, every session ended (ADR-0029).
  Future<void> revertEmail(EmailLink link) async {
    await api.revertEmailChange(_request(link));
    await _succeeded(link);
    await _signOutIfSignedInAs(link);
  }

  /// `POST /v1/auth/account/restore` ("keep my account", with a new password).
  Future<void> restoreAccount(EmailLink link, String newPassword) async {
    await api.restoreAccount(
      RestoreAccountRequest(
        userId: link.userId,
        token: link.token,
        newPassword: newPassword,
      ),
    );
    await _succeeded(link);
  }

  static EmailLinkRequest _request(EmailLink link) =>
      EmailLinkRequest(userId: link.userId, token: link.token);

  Future<bool> _signedInAs(EmailLink link) async {
    await session.load();
    return switch (session.state) {
      SignedIn(:final userId) =>
        userId.toLowerCase() == link.userId.toLowerCase(),
      _ => false,
    };
  }

  Future<void> _signOutIfSignedInAs(EmailLink link) async {
    if (await _signedInAs(link)) {
      await session.signOut();
    }
  }

  Future<void> _succeeded(EmailLink link) async {
    if (link.pasted) {
      await clipboard.clear();
    }
  }

  Future<void> _refreshQuietly() async {
    try {
      await refreshProfile();
    } on Exception {
      // The account screen fetches it again.
    }
  }
}

@Riverpod(keepAlive: true)
EmailLinkActions emailLinkActions(Ref ref) => EmailLinkActions(
  api: ref.watch(authApiProvider),
  session: ref.watch(authSessionProvider),
  clipboard: ref.watch(clipboardCleanerProvider),
  refreshProfile: () => ref.read(accountProfileProvider.notifier).refresh(),
);
