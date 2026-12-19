import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/presentation/guest_indicator.dart';
import 'package:material_ui/material_ui.dart';

/// The More tab: Settings, and the component gallery in dev builds.
class MoreScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navMore),
        actions: const [GuestIndicator()],
      ),
      body: ListView(
        children: [
          SettingsTile(
            key: const Key('more.settings'),
            icon: LucideIcons.settings,
            title: l10n.settingsTitle,
            onTap: () => unawaited(context.push(Routes.settings)),
          ),
          // Dev builds only; not user-facing, so not localized.
          if (ref.watch(appConfigProvider).flavor == Flavor.dev)
            SettingsTile(
              key: const Key('more.gallery'),
              icon: LucideIcons.layout_grid,
              title: 'Component gallery',
              onTap: () => unawaited(context.push(Routes.gallery)),
            ),
        ],
      ),
    );
  }
}
