import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/check_email.dart';
import 'package:kitaab/features/account/presentation/continue_with_google.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:kitaab/features/account/presentation/sign_in_chain.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// Create an account, then sign in at once with the same email and password
/// (owner's answer 4). Register answers 202 for every address; if the
/// sign-in that follows fails for any reason, the "Check your email" screen
/// shows the same neutral text whatever the address (PLAN §10.2, "Register,
/// then sign in").
class CreateAccountScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() =>
      _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen>
    with SubmitState<CreateAccountScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    _password.addListener(_passwordChanged);
  }

  void _passwordChanged() => setState(() {});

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
      title: l10n.actionCreateAccount,
      children: [
        FormText(l10n.createAccountIntro),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                key: const Key('createAccount.email'),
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
                key: const Key('createAccount.password'),
                label: l10n.fieldPassword,
                controller: _password,
                newPassword: true,
                helper: newPasswordHelper(l10n, _password.text),
                error: fieldFailures['password'],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_submit()),
              ),
            ],
          ),
        ),
        if (failure != null)
          NoticeBanner(
            key: const Key('createAccount.failure'),
            tone: NoticeTone.error,
            message: failure!,
          ),
        ProgressButton(
          key: const Key('createAccount.submit'),
          label: l10n.actionCreateAccount,
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_submit()),
        ),
        if (ref.watch(googleIdTokensProvider).available)
          const ContinueWithGoogle(),
        TextButton(
          key: const Key('createAccount.signIn'),
          onPressed: () => context.pushReplacement(Routes.signIn),
          child: Text(l10n.createAccountHaveOne),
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
    final passwordProblem = newPasswordProblem(l10n, password);
    if (email.isEmpty || passwordProblem != null) {
      setState(() {
        failure = null;
        fieldFailures = {
          if (email.isEmpty) 'email': l10n.errorFieldRequired,
          'password': ?passwordProblem,
        };
      });
      return;
    }
    final service = ref.read(authServiceProvider);
    var signedIn = false;
    final ok = await submit(() async {
      await service.register(email: email, password: password);
      try {
        await service.signIn(
          email: email,
          password: password,
          afterSignUp: true,
        );
        signedIn = true;
      } on ApiProblem {
        // Whatever the reason, the next screen is the same for every
        // address; nothing of this failure is shown.
        signedIn = false;
      }
    }, fields: const {'email', 'password'});
    if (!ok || !mounted) {
      return;
    }
    TextInput.finishAutofillContext();
    if (signedIn) {
      closeSignInChain(context);
      return;
    }
    ref.read(checkEmailTargetProvider).request = CheckEmailRequest(
      email: email,
      reason: CheckEmailReason.signUp,
    );
    context.pushReplacement(Routes.checkEmail);
  }
}
