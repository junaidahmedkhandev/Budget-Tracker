import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/notices/presentation/maintenance_frame.dart';
import 'package:material_ui/material_ui.dart';

/// The bottom navigation around the tabs (PLAN §3.4, §11.1): Home,
/// Transactions, Add (opens over the tabs), Reports, More.
class AppShell extends StatelessWidget {
  const new({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// The Add destination sits in the middle but isn't a branch.
  static const _addIndex = 2;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final branch = navigationShell.currentIndex;
    return Scaffold(
      // The maintenance banner sits above every tab (2D plan §5).
      body: MaintenanceFrame(child: navigationShell),
      bottomNavigationBar: AppBottomNav(
        selectedIndex: branch < _addIndex ? branch : branch + 1,
        onSelected: (index) {
          if (index == _addIndex) {
            unawaited(context.push(Routes.add));
            return;
          }
          final target = index < _addIndex ? index : index - 1;
          navigationShell.goBranch(
            target,
            initialLocation: target == navigationShell.currentIndex,
          );
        },
        destinations: [
          AppNavDestination(
            id: 'home',
            icon: LucideIcons.house,
            label: l10n.navHome,
          ),
          AppNavDestination(
            id: 'transactions',
            icon: LucideIcons.receipt,
            label: l10n.navTransactions,
          ),
          AppNavDestination(
            id: 'add',
            icon: LucideIcons.plus,
            label: l10n.navAdd,
            isAdd: true,
          ),
          AppNavDestination(
            id: 'reports',
            icon: LucideIcons.chart_pie,
            label: l10n.navReports,
          ),
          AppNavDestination(
            id: 'more',
            icon: LucideIcons.ellipsis,
            label: l10n.navMore,
          ),
        ],
      ),
    );
  }
}
