import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/continue_with_google.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Sign in with email and password (2C plan §2). A wrong email or password
/// gets one message that says nothing about which (PLAN §10.2). On success
/// the screen closes with `true`, back to the screen that opened it.
class SignInScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen>
    with SubmitState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: l10n.actionSignIn,
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                key: const Key('signIn.email'),
                label: l10n.fieldEmail,
                controller: _email,
                error: fieldFailures['email'],
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                ltr: true,
              ),
              const SizedBox(height: 16),
              PasswordField(
                key: const Key('signIn.password'),
                label: l10n.fieldPassword,
                controller: _password,
                error: fieldFailures['password'],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_submit()),
              ),
            ],
          ),
        ),
        if (failure != null)
          NoticeBanner(
            key: const Key('signIn.failure'),
            tone: NoticeTone.error,
            message: failure!,
          ),
        ProgressButton(
          key: const Key('signIn.submit'),
          label: l10n.actionSignIn,
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_submit()),
        ),
        TextButton(
          key: const Key('signIn.forgot'),
          onPressed: () => unawaited(context.push(Routes.forgotPassword)),
          child: Text(l10n.actionForgotPassword),
        ),
        if (ref.watch(googleIdTokensProvider).available)
          const ContinueWithGoogle(),
        OutlinedButton(
          key: const Key('signIn.create'),
          onPressed: () => context.pushReplacement(Routes.createAccount),
          child: Text(l10n.actionCreateAccount),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (busy) {
      return;
    }
    final l10n = context.l10n;
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        failure = null;
        fieldFailures = {
          if (email.isEmpty) 'email': l10n.errorFieldRequired,
          if (password.isEmpty) 'password': l10n.errorFieldRequired,
        };
      });
      return;
    }
    final ok = await submit(
      () => ref
          .read(authServiceProvider)
          .signIn(email: email, password: password),
      fields: const {'email', 'password'},
    );
    if (ok && mounted) {
      TextInput.finishAutofillContext();
      leaveSignedIn(context);
    } else if (problem?.code == _accountDeactivated && mounted) {
      // Only after the right password (PLAN §10.2): what to do next.
      context.pushReplacement(Routes.accountDeleted);
    }
  }

  static const _accountDeactivated = 'auth_account_deactivated';
}

/// After a sign-in: back to the screen that opened it, or Home.
void leaveSignedIn(BuildContext context) {
  if (context.canPop()) {
    context.pop(true);
  } else {
    context.go(Routes.home);
  }
}
