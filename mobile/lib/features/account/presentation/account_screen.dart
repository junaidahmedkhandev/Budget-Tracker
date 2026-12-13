import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/api/problem_text.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/empty_state.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/account/presentation/account_notice.dart';
import 'package:material_ui/material_ui.dart';

/// Settings › Account (the label the emails use): the address and whether
/// it's confirmed, the sign-in methods, Sessions and Sign out; signed out,
/// Sign in and Create account. Read-only in 2C push 3: changing the
/// password, the address and Google, and deleting the account, come in
/// pushes 4 and 5. It works offline from the cached profile.
class AccountScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  ApiProblem? _loadProblem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_refresh()));
  }

  Future<void> _refresh() async {
    if (ref.read(authStatusProvider) is! SignedIn) {
      return;
    }
    try {
      await ref.read(accountProfileProvider.notifier).refresh();
      if (mounted) {
        setState(() => _loadProblem = null);
      }
    } on ApiProblem catch (problem) {
      if (mounted) {
        setState(() => _loadProblem = problem);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final auth = ref.watch(authStatusProvider);
    final profile = ref.watch(accountProfileProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsAccount)),
      body: switch (auth) {
        AuthLoading() => const Skeleton(),
        SignedOut() => _signedOut(l10n),
        SignedIn() when profile != null => RefreshIndicator(
          onRefresh: _refresh,
          child: _signedIn(l10n, profile),
        ),
        SignedIn() when _loadProblem != null => ErrorState(
          message: problemText(l10n, _loadProblem!),
          onRetry: () => unawaited(_refresh()),
        ),
        SignedIn() => const Skeleton(),
      },
    );
  }

  Widget _signedOut(AppLocalizations l10n) => ListView(
    padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
    children: [
      const AccountNotice(),
      const SizedBox(height: AppSpacing.lg),
      Text(l10n.accountSignedOutBody),
      const SizedBox(height: AppSpacing.lg),
      FilledButton(
        key: const Key('account.signIn'),
        onPressed: () => unawaited(context.push(Routes.signIn)),
        child: Text(l10n.actionSignIn),
      ),
      const SizedBox(height: AppSpacing.sm),
      OutlinedButton(
        key: const Key('account.create'),
        onPressed: () => unawaited(context.push(Routes.createAccount)),
        child: Text(l10n.actionCreateAccount),
      ),
    ],
  );

  Widget _signedIn(AppLocalizations l10n, MeDto profile) {
    final google = [
      for (final method in profile.providers)
        if (method.provider == 'google') method,
    ];
    return ListView(
      children: [
        const AccountNotice(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.gutter,
            AppSpacing.lg,
            AppSpacing.gutter,
            0,
          ),
        ),
        SectionHeader(l10n.fieldEmail),
        SettingsTile(
          key: const Key('account.email'),
          icon: LucideIcons.mail,
          title: ltrIsolate(profile.email),
          subtitle: profile.emailVerified
              ? l10n.accountEmailConfirmed
              : l10n.accountEmailNotConfirmed,
        ),
        SectionHeader(l10n.accountSignInMethods),
        SettingsTile(
          key: const Key('account.password'),
          icon: LucideIcons.key_round,
          title: l10n.fieldPassword,
          subtitle: profile.hasPassword
              ? l10n.accountPasswordSet
              : l10n.accountPasswordNotSet,
        ),
        SettingsTile(
          key: const Key('account.google'),
          icon: LucideIcons.globe,
          title: l10n.accountGoogle,
          subtitle: google.isEmpty
              ? l10n.accountGoogleNotAdded
              : firstStrongIsolate(
                  google.first.displayName ?? l10n.accountGoogleAdded,
                ),
        ),
        SectionHeader(l10n.accountDevices),
        SettingsTile(
          key: const Key('account.sessions'),
          icon: LucideIcons.monitor_smartphone,
          title: l10n.sessionsTitle,
          subtitle: l10n.sessionsDetail,
          onTap: () => unawaited(context.push(Routes.sessions)),
        ),
        SettingsTile(
          key: const Key('account.signOut'),
          icon: LucideIcons.log_out,
          title: l10n.actionSignOut,
          onTap: () => unawaited(_signOut()),
        ),
      ],
    );
  }

  Future<void> _signOut() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signOutConfirmTitle),
        content: Text(l10n.signOutConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: const Key('account.signOut.confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionSignOut),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false)) {
      return;
    }
    await ref.read(authServiceProvider).signOut();
    messenger.showSnackBar(SnackBar(content: Text(l10n.signedOut)));
  }
}
