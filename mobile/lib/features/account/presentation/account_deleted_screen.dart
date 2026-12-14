import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:material_ui/material_ui.dart';

/// The account was deleted (2C plan §2): shown after this device deletes it,
/// and whenever the server answers `auth_account_deactivated` (a refresh, any
/// call, a sign-in). The device has already signed out and removed the
/// account's cached details. The text is true in every case: the account is
/// removed for good 30 days after it was deleted, the deletion email's link
/// keeps it with a new password, and Forgot password sends that link again.
class AccountDeletedScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: l10n.accountDeletedTitle,
      children: [
        NoticeBanner(
          key: const Key('accountDeleted.notice'),
          tone: NoticeTone.warning,
          message: l10n.accountDeletedBody,
        ),
        FormText(l10n.accountDeletedNotYou),
        FormText(l10n.accountDeletedNoEmail),
        OutlinedButton(
          key: const Key('accountDeleted.forgot'),
          onPressed: () => unawaited(context.push(Routes.forgotPassword)),
          child: Text(l10n.actionForgotPassword),
        ),
        FilledButton(
          key: const Key('accountDeleted.close'),
          onPressed: () => context.go(Routes.home),
          child: Text(l10n.actionClose),
        ),
      ],
    );
  }
}
