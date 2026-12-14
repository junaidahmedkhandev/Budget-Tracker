import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_actions.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/presentation/account_gate.dart';
import 'package:kitaab/features/account/presentation/account_notice.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/reauth_sheet.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Settings › Account › Change email (2C plan §2): `POST /v1/me/email` after a
/// re-auth. The server answers 202 whatever the new address is (PLAN §10.2),
/// and only a free address gets a link, so the text afterwards is the same
/// for every address and promises no link: it says to look there, that the
/// address stays the same until the change is confirmed, and that the
/// current address got a notice (it always does).
class ChangeEmailScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen>
    with SubmitState<ChangeEmailScreen> {
  final _email = TextEditingController();

  /// The new address after the request was accepted.
  String? _requested;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = ref.watch(accountProfileProvider);
    return AccountGate(
      title: l10n.accountChangeEmail,
      child: FormPage(
        title: l10n.accountChangeEmail,
        children: switch (profile) {
          null => const [],
          _ when _requested != null => _finished(l10n, profile, _requested!),
          MeDto(emailVerified: false) => [VerifyEmailBanner(profile: profile)],
          _ => _form(l10n),
        },
      ),
    );
  }

  List<Widget> _form(AppLocalizations l10n) => [
    FormText(l10n.changeEmailBody),
    AppTextField(
      key: const Key('changeEmail.email'),
      label: l10n.fieldNewEmail,
      controller: _email,
      error: fieldFailures['newEmail'],
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.email],
      autocorrect: false,
      ltr: true,
      onSubmitted: (_) => unawaited(_submit()),
    ),
    if (failure != null)
      NoticeBanner(
        key: const Key('changeEmail.failure'),
        tone: NoticeTone.error,
        message: failure!,
      ),
    ProgressButton(
      key: const Key('changeEmail.submit'),
      label: l10n.actionContinue,
      busy: busy,
      waitSeconds: waitSeconds,
      onPressed: () => unawaited(_submit()),
    ),
  ];

  List<Widget> _finished(
    AppLocalizations l10n,
    MeDto profile,
    String requested,
  ) => [
    NoticeBanner(
      key: const Key('changeEmail.done'),
      message: l10n.changeEmailSent(
        ltrIsolate(requested),
        ltrIsolate(profile.email),
      ),
    ),
    FilledButton(
      key: const Key('changeEmail.close'),
      onPressed: () => context.pop(),
      child: Text(l10n.actionDone),
    ),
  ];

  Future<void> _submit() async {
    if (busy) {
      return;
    }
    final l10n = context.l10n;
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() {
        failure = null;
        fieldFailures = {'newEmail': l10n.errorFieldRequired};
      });
      return;
    }
    setState(() {
      failure = null;
      fieldFailures = const {};
    });
    final actions = ref.read(accountActionsProvider);
    final step = await showReauthSheet<void>(
      context,
      purpose: ReauthPurpose.changeEmail,
      call: (reauthToken) => actions.changeEmail(email, reauthToken),
    );
    if (!mounted) {
      return;
    }
    switch (step) {
      case ReauthDone():
        setState(() => _requested = email);
      case ReauthFailed(:final problem):
        showProblem(problem, fields: const {'newEmail'});
        if (problem.code == 'auth_email_not_verified') {
          unawaited(refreshProfileQuietly(ref));
        }
      case ReauthSignedOut() || null:
        break;
    }
  }
}
