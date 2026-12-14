import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/centered_scroll_view.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// Where the app opens after "Sign in to restore" on the database error
/// screen (2C plan §2.3): the data was set aside and the app started empty.
/// Signed out, it offers Sign in; signed in (the session lives in secure
/// storage, not in the database), it says so. Either way it says that books
/// can't come back from the account yet (that needs sync, Phase 3) and that
/// the set-aside data stays on this phone, under Settings › Set-aside data.
class RestoreFromAccountScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authStatusProvider);
    return Scaffold(
      body: SafeArea(
        child: CenteredScrollView(
          padding: const EdgeInsetsDirectional.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(LucideIcons.cloud_download, size: 48),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.restoreFromAccountTitle,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              ...switch (auth) {
                AuthLoading() => [
                  const Center(child: CircularProgressIndicator()),
                ],
                SignedIn() => [
                  Text(
                    l10n.restoreFromAccountSignedIn,
                    key: const Key('restoreFromAccount.signedIn'),
                    style: textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  FilledButton(
                    key: const Key('restoreFromAccount.continue'),
                    onPressed: () => context.go(Routes.home),
                    child: Text(l10n.actionContinue),
                  ),
                ],
                SignedOut() => [
                  Text(
                    l10n.restoreFromAccountBody,
                    key: const Key('restoreFromAccount.signedOut'),
                    style: textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  FilledButton(
                    key: const Key('restoreFromAccount.signIn'),
                    onPressed: () => unawaited(context.push(Routes.signIn)),
                    child: Text(l10n.actionSignIn),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('restoreFromAccount.notNow'),
                    onPressed: () => context.go(Routes.home),
                    child: Text(l10n.actionNotNow),
                  ),
                ],
              },
            ],
          ),
        ),
      ),
    );
  }
}
