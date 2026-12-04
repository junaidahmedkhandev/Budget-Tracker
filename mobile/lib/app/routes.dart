import 'package:go_router/go_router.dart';
import 'package:kitaab/app/app_shell.dart';
import 'package:kitaab/features/entry/presentation/add_transaction_screen.dart';
import 'package:kitaab/features/home/presentation/home_screen.dart';
import 'package:kitaab/features/reports/presentation/reports_screen.dart';
import 'package:kitaab/features/settings/presentation/more_screen.dart';
import 'package:kitaab/features/transactions/presentation/transactions_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Route paths.
abstract final class Routes {
  static const home = '/home';
  static const transactions = '/transactions';
  static const add = '/add';
  static const reports = '/reports';
  static const more = '/more';
  static const update = '/update';

  /// Dev flavor only.
  static const gallery = '/dev/gallery';
}

/// The redirect guards, in order (PLAN §3.4): forced update, then onboarding
/// (Phase 2), then app lock (Phase 2). Each returns a location to send the
/// user to, or null to let the navigation through.
typedef RouteGuard = String? Function(GoRouterState state);

/// Builds the router. [guards] run in order; the first non-null result wins.
GoRouter buildRouter({
  required GlobalKey<NavigatorState> rootNavigatorKey,
  List<RouteGuard> guards = const [],
  Listenable? refreshListenable,
  List<RouteBase> extraRoutes = const [],
}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.home,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      for (final guard in guards) {
        final target = guard(state);
        if (target != null) {
          return target == state.matchedLocation ? null : target;
        }
      }
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          _branch(Routes.home, const HomeScreen()),
          _branch(Routes.transactions, const TransactionsScreen()),
          _branch(Routes.reports, const ReportsScreen()),
          _branch(Routes.more, const MoreScreen()),
        ],
      ),
      GoRoute(
        path: Routes.add,
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => const MaterialPage(
          fullscreenDialog: true,
          child: AddTransactionScreen(),
        ),
      ),
      ...extraRoutes,
    ],
  );
}

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (context, state) => screen)],
);
