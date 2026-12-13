import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/check_email.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// "Check your email", after Create account (when the automatic sign-in
/// failed) and after Forgot password. It reads the same for every address:
/// it doesn't say whether an email was sent, which one, or how long its
/// link lasts, because that depends on the address (PLAN §10.2; the emails
/// state their own deadlines).
class CheckEmailScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CheckEmailScreen> createState() => _CheckEmailScreenState();
}

class _CheckEmailScreenState extends ConsumerState<CheckEmailScreen>
    with SubmitState<CheckEmailScreen> {
  CheckEmailRequest? _request;

  @override
  void initState() {
    super.initState();
    final target = ref.read(checkEmailTargetProvider);
    _request = target.request;
    // The address stays in this screen only.
    target.request = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final request = _request;
    return FormPage(
      title: l10n.checkEmailTitle,
      children: [
        if (request != null)
          FormText(l10n.checkEmailBody(ltrIsolate(request.email))),
        FormText(l10n.checkEmailNothing),
        if (failure != null)
          NoticeBanner(
            key: const Key('checkEmail.failure'),
            tone: NoticeTone.error,
            message: failure!,
          ),
        if (request != null)
          ProgressButton(
            key: const Key('checkEmail.sendAgain'),
            label: l10n.actionSendAgain,
            busy: busy,
            waitSeconds: waitSeconds,
            onPressed: () => unawaited(_sendAgain(request)),
          ),
        OutlinedButton(
          key: const Key('checkEmail.paste'),
          onPressed: () => unawaited(context.push(Routes.pasteLink)),
          child: Text(l10n.actionHaveLink),
        ),
        TextButton(
          key: const Key('checkEmail.signIn'),
          onPressed: () => context.pushReplacement(Routes.signIn),
          child: Text(l10n.actionBackToSignIn),
        ),
      ],
    );
  }

  Future<void> _sendAgain(CheckEmailRequest request) async {
    if (busy) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final sent = context.l10n.checkEmailSentAgain;
    final ok = await submit(
      () => sendAgain(ref.read(authApiProvider), request),
    );
    if (ok) {
      messenger.showSnackBar(SnackBar(content: Text(sent)));
    }
  }
}
