import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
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
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: branch < _addIndex ? branch : branch + 1,
        onDestinationSelected: (index) {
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
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: l10n.navTransactions,
          ),
          NavigationDestination(
            icon: const Icon(Icons.add_circle_outline),
            label: l10n.navAdd,
          ),
          NavigationDestination(
            icon: const Icon(Icons.pie_chart_outline),
            selectedIcon: const Icon(Icons.pie_chart),
            label: l10n.navReports,
          ),
          NavigationDestination(
            icon: const Icon(Icons.more_horiz),
            label: l10n.navMore,
          ),
        ],
      ),
    );
  }
}
