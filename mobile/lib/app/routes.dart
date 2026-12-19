import 'package:go_router/go_router.dart';
import 'package:kitaab/app/app_shell.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/account/presentation/account_deleted_screen.dart';
import 'package:kitaab/features/account/presentation/account_gate.dart';
import 'package:kitaab/features/account/presentation/account_screen.dart';
import 'package:kitaab/features/account/presentation/change_email_screen.dart';
import 'package:kitaab/features/account/presentation/change_password_screen.dart';
import 'package:kitaab/features/account/presentation/check_email_screen.dart';
import 'package:kitaab/features/account/presentation/create_account_screen.dart';
import 'package:kitaab/features/account/presentation/delete_account_screen.dart';
import 'package:kitaab/features/account/presentation/email_link_screen.dart';
import 'package:kitaab/features/account/presentation/forgot_password_screen.dart';
import 'package:kitaab/features/account/presentation/google_account_screen.dart';
import 'package:kitaab/features/account/presentation/paste_link_screen.dart';
import 'package:kitaab/features/account/presentation/sessions_screen.dart';
import 'package:kitaab/features/account/presentation/sign_in_screen.dart';
import 'package:kitaab/features/app_start/presentation/restore_from_account_screen.dart';
import 'package:kitaab/features/app_start/presentation/set_aside_data_screen.dart';
import 'package:kitaab/features/entry/presentation/add_transaction_screen.dart';
import 'package:kitaab/features/home/presentation/home_screen.dart';
import 'package:kitaab/features/notices/presentation/maintenance_frame.dart';
import 'package:kitaab/features/onboarding/presentation/onboarding_screen.dart';
import 'package:kitaab/features/reports/presentation/reports_screen.dart';
import 'package:kitaab/features/settings/presentation/more_screen.dart';
import 'package:kitaab/features/settings/presentation/settings_screen.dart';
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

  /// Settings › Account, inside the More tab ("Settings, then Account" in
  /// the emails).
  static const settings = '/more/settings';
  static const account = '/more/settings/account';
  static const sessions = '/more/settings/account/sessions';
  static const changePassword = '/more/settings/account/password';
  static const changeEmail = '/more/settings/account/email';
  static const googleAccount = '/more/settings/account/google';
  static const deleteAccount = '/more/settings/account/delete';

  /// The data set aside on this phone (2C plan §2.3).
  static const setAsideData = '/more/settings/set-aside';

  /// Where the app opens after "Set aside and sign in" on the database error
  /// screen.
  static const restoreFromAccount = '/restore-from-account';

  /// After the account was deleted, here or elsewhere.
  static const accountDeleted = '/account-deleted';

  static const signIn = '/sign-in';
  static const createAccount = '/create-account';
  static const forgotPassword = '/forgot-password';
  static const checkEmail = '/check-email';
  static const pasteLink = '/paste-link';

  /// Dev flavor only.
  static const gallery = '/dev/gallery';

  /// Onboarding (PLAN §11.2 wireframe 1), until it is finished.
  static const onboarding = '/onboarding';

  /// The screens that open before onboarding is finished (2D plan §3): the
  /// sign-in chain (onboarding's account step opens it), the email-link
  /// screens, "Account deleted", and the screen after "Set aside and sign
  /// in". The forced-update screen comes before them all (its own guard).
  static final Set<String> beforeOnboarding = {
    signIn,
    createAccount,
    forgotPassword,
    checkEmail,
    pasteLink,
    accountDeleted,
    restoreFromAccount,
    for (final page in EmailLinkPage.values) page.route,
  };
}

/// The redirect guards, in order (PLAN §3.4): forced update, then onboarding,
/// then app lock (Phase 2). Each returns a location to send the
/// user to, or null to let the navigation through.
typedef RouteGuard = String? Function(GoRouterState state);

/// Builds the router. [captureLink] runs first, on the whole location: it
/// takes an email link's token out of it before any page is built (2C plan
/// §2.1). Then [guards] run in order; the first non-null result wins.
GoRouter buildRouter({
  required GlobalKey<NavigatorState> rootNavigatorKey,
  String initialLocation = Routes.home,
  String? Function(Uri location)? captureLink,
  List<RouteGuard> guards = const [],
  Listenable? refreshListenable,
  List<RouteBase> extraRoutes = const [],
}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      if (captureLink?.call(state.uri) case final bare?) {
        return bare;
      }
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
          _branch(
            Routes.more,
            const MoreScreen(),
            routes: [
              GoRoute(
                path: 'settings',
                builder: (context, state) => const SettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'set-aside',
                    builder: (context, state) => const SetAsideDataRoute(),
                  ),
                  GoRoute(
                    path: 'account',
                    builder: (context, state) => const AccountScreen(),
                    routes: [
                      GoRoute(
                        path: 'sessions',
                        builder: (context, state) => const AccountGate(
                          location: Routes.sessions,
                          child: SessionsScreen(),
                        ),
                      ),
                      GoRoute(
                        path: 'password',
                        builder: (context, state) => const AccountGate(
                          location: Routes.changePassword,
                          child: ChangePasswordScreen(),
                        ),
                      ),
                      GoRoute(
                        path: 'email',
                        builder: (context, state) => const AccountGate(
                          location: Routes.changeEmail,
                          child: ChangeEmailScreen(),
                        ),
                      ),
                      GoRoute(
                        path: 'google',
                        builder: (context, state) => const AccountGate(
                          location: Routes.googleAccount,
                          child: GoogleAccountScreen(),
                        ),
                      ),
                      GoRoute(
                        path: 'delete',
                        builder: (context, state) => const AccountGate(
                          location: Routes.deleteAccount,
                          child: DeleteAccountScreen(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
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
      // The sign-in screens show the maintenance banner (2D plan §5): they
      // are where the server not answering is felt.
      _page(
        rootNavigatorKey,
        Routes.signIn,
        const MaintenanceFrame(child: SignInScreen()),
      ),
      _page(
        rootNavigatorKey,
        Routes.createAccount,
        const MaintenanceFrame(child: CreateAccountScreen()),
      ),
      _page(
        rootNavigatorKey,
        Routes.forgotPassword,
        const MaintenanceFrame(child: ForgotPasswordScreen()),
      ),
      _page(
        rootNavigatorKey,
        Routes.checkEmail,
        const MaintenanceFrame(child: CheckEmailScreen()),
      ),
      _page(
        rootNavigatorKey,
        Routes.pasteLink,
        const MaintenanceFrame(child: PasteLinkScreen()),
      ),
      _page(
        rootNavigatorKey,
        Routes.accountDeleted,
        const AccountDeletedScreen(),
      ),
      _page(
        rootNavigatorKey,
        Routes.restoreFromAccount,
        const RestoreFromAccountScreen(),
      ),
      for (final page in EmailLinkPage.values)
        _page(
          rootNavigatorKey,
          page.route,
          MaintenanceFrame(child: EmailLinkScreen(page: page)),
        ),
      _page(rootNavigatorKey, Routes.onboarding, const OnboardingScreen()),
      ...extraRoutes,
    ],
  );
}

StatefulShellBranch _branch(
  String path,
  Widget screen, {
  List<RouteBase> routes = const [],
}) => StatefulShellBranch(
  routes: [
    GoRoute(path: path, builder: (context, state) => screen, routes: routes),
  ],
);

/// A full-screen route over the tabs.
GoRoute _page(GlobalKey<NavigatorState> root, String path, Widget screen) =>
    GoRoute(
      path: path,
      parentNavigatorKey: root,
      builder: (context, state) => screen,
    );
