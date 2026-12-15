import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/api/problem_text.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:material_ui/material_ui.dart';

/// The account's notice for Home and Settings › Account, or nothing:
/// - signed in with an unconfirmed address: [VerifyEmailBanner];
/// - the server ended the session: sign in again;
/// - the account was deleted: what happened, and its screen.
class AccountNotice extends ConsumerWidget {
  const new({this.padding = EdgeInsetsDirectional.zero, super.key});

  /// Around the notice, only when there is one.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final auth = ref.watch(authStatusProvider);
    final profile = ref.watch(accountProfileProvider);
    final notice = switch (auth) {
      SignedIn() when profile != null && !profile.emailVerified =>
        VerifyEmailBanner(profile: profile),
      SignedOut(reason: SignOutReason.sessionEnded) => NoticeBanner(
        key: const Key('accountNotice.sessionEnded'),
        tone: NoticeTone.warning,
        message: l10n.errorAuthSessionEnded,
        actions: [
          TextButton(
            onPressed: () => unawaited(context.push(Routes.signIn)),
            child: Text(l10n.actionSignIn),
          ),
        ],
      ),
      SignedOut(reason: SignOutReason.accountDeleted) => NoticeBanner(
        key: const Key('accountNotice.deleted'),
        tone: NoticeTone.error,
        message: l10n.errorAuthAccountDeactivated,
        actions: [
          TextButton(
            key: const Key('accountNotice.deletedMore'),
            onPressed: () => unawaited(context.push(Routes.accountDeleted)),
            child: Text(l10n.actionWhatNow),
          ),
        ],
      ),
      _ => null,
    };
    return notice == null
        ? const SizedBox.shrink()
        : Padding(padding: padding, child: notice);
  }
}

/// Shown while the address isn't confirmed. It says why it matters: until
/// then, whoever can open that inbox can reset the password and take the
/// account (PLAN §10.2's accepted risk).
class VerifyEmailBanner extends ConsumerWidget {
  const new({required this.profile, super.key});

  final MeDto profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return NoticeBanner(
      key: const Key('accountNotice.verify'),
      tone: NoticeTone.warning,
      title: l10n.verifyBannerTitle,
      message: l10n.verifyBannerBody(ltrIsolate(profile.email)),
      actions: [
        TextButton(
          key: const Key('accountNotice.resend'),
          onPressed: () =>
              unawaited(resendVerification(context, ref, profile.email)),
          child: Text(l10n.actionSendLinkAgain),
        ),
        TextButton(
          key: const Key('accountNotice.paste'),
          onPressed: () => unawaited(context.push(Routes.pasteLink)),
          child: Text(l10n.actionPasteLink),
        ),
      ],
    );
  }
}

/// Asks for the verify link again. The answer is the same whether or not the
/// address still needs it (PLAN §10.2), so the message is too.
Future<void> resendVerification(
  BuildContext context,
  WidgetRef ref,
  String email,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  String message;
  try {
    await ref
        .read(authApiProvider)
        .resendVerification(EmailRequest(email: email));
    message = l10n.verifyLinkSent;
  } on ApiProblem catch (problem) {
    message = problemText(l10n, problem);
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
