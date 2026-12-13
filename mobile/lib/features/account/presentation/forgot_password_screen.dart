import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/check_email.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// "Forgot password" (the label the emails use). The server answers 202 for
/// every address; the next screen is the same for all of them.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with SubmitState<ForgotPasswordScreen> {
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: l10n.actionForgotPassword,
      children: [
        FormText(l10n.forgotPasswordBody),
        AppTextField(
          key: const Key('forgotPassword.email'),
          label: l10n.fieldEmail,
          controller: _email,
          error: fieldFailures['email'],
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          ltr: true,
          onSubmitted: (_) => unawaited(_submit()),
        ),
        if (failure != null)
          NoticeBanner(
            key: const Key('forgotPassword.failure'),
            tone: NoticeTone.error,
            message: failure!,
          ),
        ProgressButton(
          key: const Key('forgotPassword.submit'),
          label: l10n.actionSend,
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_submit()),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (busy) {
      return;
    }
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() {
        failure = null;
        fieldFailures = {'email': context.l10n.errorFieldRequired};
      });
      return;
    }
    final ok = await submit(
      () =>
          ref.read(authApiProvider).forgotPassword(EmailRequest(email: email)),
      fields: const {'email'},
    );
    if (!ok || !mounted) {
      return;
    }
    ref.read(checkEmailTargetProvider).request = CheckEmailRequest(
      email: email,
      reason: CheckEmailReason.forgotPassword,
    );
    context.pushReplacement(Routes.checkEmail);
  }
}
