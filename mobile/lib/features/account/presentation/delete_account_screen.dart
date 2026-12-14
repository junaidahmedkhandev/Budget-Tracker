import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/account_actions.dart';
import 'package:kitaab/features/account/presentation/account_gate.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/reauth_sheet.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Settings › Account › Delete account (PLAN §11.2 wireframe 10, SPEC F37):
/// what happens, then a re-auth and `DELETE /v1/me`. On success this device
/// signs out as deleted, and the router opens the deleted-account screen.
/// "Download my data first" joins in Phase 6, with the export (F30).
///
/// The re-auth needs the server, so offline the sheet says so and nothing is
/// sent: the account can't be deleted offline.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen>
    with SubmitState<DeleteAccountScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = AppTextStyles.of(context);
    return AccountGate(
      title: l10n.accountDelete,
      child: FormPage(
        title: l10n.accountDelete,
        children: [
          Text(l10n.deleteAccountWhat, style: styles.titleSmall),
          FormText(l10n.deleteAccountNow),
          FormText(l10n.deleteAccountLater),
          FormText(l10n.deleteAccountKeep),
          if (failure != null)
            NoticeBanner(
              key: const Key('deleteAccount.failure'),
              tone: NoticeTone.error,
              message: failure!,
            ),
          ProgressButton(
            key: const Key('deleteAccount.submit'),
            label: l10n.actionDeleteAccount,
            destructive: true,
            busy: busy,
            waitSeconds: waitSeconds,
            onPressed: () => unawaited(_delete()),
          ),
        ],
      ),
    );
  }

  Future<void> _delete() async {
    if (busy) {
      return;
    }
    setState(() => failure = null);
    final actions = ref.read(accountActionsProvider);
    final step = await showReauthSheet<void>(
      context,
      purpose: ReauthPurpose.deleteAccount,
      call: actions.deleteAccount,
    );
    switch (step) {
      case ReauthDone():
        await actions.finishDeletion();
      case ReauthFailed(:final problem) when mounted:
        showProblem(problem);
      case ReauthFailed() || ReauthSignedOut() || null:
        break;
    }
  }
}
