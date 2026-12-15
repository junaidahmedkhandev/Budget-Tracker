import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/sign_in_chain.dart';
import 'package:kitaab/features/account/presentation/submit_state.dart';
import 'package:material_ui/material_ui.dart';

/// "Continue with Google" on Sign in and Create account (2C plan §2): Google's
/// chooser on the phone, then `POST /v1/auth/google`, which signs in, links
/// or creates the account (the server decides, PLAN §10.2). Screens show it
/// only when this build has Google sign-in (`GoogleIdTokens.available`).
///
/// Closing the chooser shows nothing. Every failure shows its code's own
/// text, which says no more than the code does (no enumeration, PLAN §10.2);
/// a deleted account opens the deleted-account screen, as a password sign-in
/// does.
class ContinueWithGoogle extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ContinueWithGoogle> createState() => _ContinueWithGoogleState();
}

class _ContinueWithGoogleState extends ConsumerState<ContinueWithGoogle>
    with SubmitState<ContinueWithGoogle> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.orSeparator,
          textAlign: TextAlign.center,
          style: AppTextStyles.of(context).body,
        ),
        const SizedBox(height: AppSpacing.lg),
        ProgressButton(
          key: const Key('google.continue'),
          label: l10n.actionContinueWithGoogle,
          outlined: true,
          busy: busy,
          waitSeconds: waitSeconds,
          onPressed: () => unawaited(_continue()),
        ),
        if (failure != null) ...[
          const SizedBox(height: AppSpacing.md),
          NoticeBanner(
            key: const Key('google.failure'),
            tone: NoticeTone.error,
            message: failure!,
          ),
        ],
      ],
    );
  }

  Future<void> _continue() async {
    if (busy) {
      return;
    }
    var signedIn = false;
    final ok = await submit(() async {
      // The token lives only here, for this one call.
      final idToken = await ref.read(googleIdTokensProvider).pick();
      if (idToken == null) {
        return; // The chooser was closed: nothing to say.
      }
      await ref.read(authServiceProvider).signInWithGoogle(idToken);
      signedIn = true;
    });
    if (!mounted) {
      return;
    }
    if (ok && signedIn) {
      closeSignInChain(context);
    } else if (problem?.code == _accountDeactivated) {
      // The token proves the caller holds that Google account and its
      // address, so this tells a stranger nothing (GoogleSignIn.cs).
      context.pushReplacement(Routes.accountDeleted);
    }
  }

  static const _accountDeactivated = 'auth_account_deactivated';
}
