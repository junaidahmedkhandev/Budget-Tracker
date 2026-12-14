import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:material_ui/material_ui.dart';

/// The minimal Settings screen (owner's answer 5), so "Settings, then
/// Account" in the emails matches the app. The complete Settings screen
/// comes in Phase 6 (F33).
class SettingsScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final auth = ref.watch(authStatusProvider);
    final profile = ref.watch(accountProfileProvider);
    // Shown only while something is set aside; a failed listing hides it.
    final setAside = ref.watch(setAsideFilesProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          SettingsTile(
            key: const Key('settings.account'),
            icon: LucideIcons.user_round,
            title: l10n.settingsAccount,
            subtitle: switch (auth) {
              SignedIn() when profile != null => ltrIsolate(profile.email),
              SignedIn() || AuthLoading() => null,
              SignedOut() => l10n.accountNotSignedIn,
            },
            onTap: () => unawaited(context.push(Routes.account)),
          ),
          if (setAside.isNotEmpty)
            SettingsTile(
              key: const Key('settings.setAside'),
              icon: LucideIcons.archive,
              title: l10n.setAsideTitle,
              onTap: () => unawaited(context.push(Routes.setAsideData)),
            ),
        ],
      ),
    );
  }
}
