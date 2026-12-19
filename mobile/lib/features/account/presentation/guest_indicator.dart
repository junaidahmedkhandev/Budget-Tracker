import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// Guest mode's persistent indicator (PLAN §19 Phase 2 item 6): "Not backed
/// up" in the header of every main screen while no one is signed in. It
/// opens a sheet whose buttons back up: Create account or Sign in.
class GuestIndicator extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(authStatusProvider) is! SignedOut) {
      return const SizedBox.shrink();
    }
    return HeaderChip(
      key: const Key('guest.indicator'),
      icon: LucideIcons.cloud_off,
      label: context.l10n.guestNotBackedUp,
      warning: true,
      onTap: () => unawaited(_showBackUp(context)),
    );
  }

  static Future<void> _showBackUp(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => const _BackUpSheet(),
      );
}

class _BackUpSheet extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = AppTextStyles.of(context);
    // The sheet closes first, so the sign-in chain returns to the screen
    // that showed the indicator.
    void open(String route) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      unawaited(router.push(route));
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          AppSpacing.gutter,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(l10n.guestBackupTitle, style: styles.title),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.guestBackupBody, style: styles.body),
            const SizedBox(height: AppSpacing.xxl),
            FilledButton(
              key: const Key('guest.createAccount'),
              onPressed: () => open(Routes.createAccount),
              child: Text(l10n.actionCreateAccount),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              key: const Key('guest.signIn'),
              onPressed: () => open(Routes.signIn),
              child: Text(l10n.actionSignIn),
            ),
          ],
        ),
      ),
    );
  }
}
