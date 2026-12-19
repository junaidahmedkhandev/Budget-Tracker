import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/app_material_localizations.dart';
import 'package:kitaab/dev/gallery/component_gallery.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/app_update/presentation/forced_update_screen.dart';
import 'package:kitaab/features/onboarding/application/onboarding.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app.g.dart';

/// Where the app opens: Home, or the screen that says the data was set aside
/// ([Routes.restoreFromAccount]) after the database error screen's "Sign in
/// to restore" (2C plan §2.3). The
/// startup sets it.
@Riverpod(keepAlive: true)
String launchLocation(Ref ref) => Routes.home;

/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update, then onboarding
/// (app lock joins in Phase 2). A deleted account opens its screen.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(forcedUpdateProvider, (_, _) => refresh.value++)
    ..listen(onboardingCompletedProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  String? forcedUpdateGuard(GoRouterState state) {
    if (ref.read(forcedUpdateProvider)) {
      return Routes.update;
    }
    return state.matchedLocation == Routes.update ? Routes.home : null;
  }

  // Until onboarding is finished, every screen but [Routes.beforeOnboarding]
  // goes to it; afterwards it goes Home.
  String? onboardingGuard(GoRouterState state) {
    final location = state.matchedLocation;
    if (ref.read(onboardingCompletedProvider)) {
      return location == Routes.onboarding ? Routes.home : null;
    }
    return Routes.beforeOnboarding.contains(location)
        ? null
        : Routes.onboarding;
  }

  final pendingLink = ref.read(pendingEmailLinkProvider);
  final router = buildRouter(
    rootNavigatorKey: GlobalKey<NavigatorState>(debugLabel: 'root'),
    initialLocation: ref.read(launchLocationProvider),
    // An email link's token leaves the location before any page is built
    // (2C plan §2.1). The router keeps no history or restoration data
    // (MaterialApp.router has no restorationScopeId) and logs nothing
    // (debugLogDiagnostics stays off).
    captureLink: (location) => captureEmailLink(location, pendingLink),
    guards: [forcedUpdateGuard, onboardingGuard],
    refreshListenable: refresh,
    extraRoutes: [
      GoRoute(
        path: Routes.update,
        builder: (context, state) => const ForcedUpdateScreen(),
      ),
      // The component gallery exists only in the dev flavor (PLAN §11.1).
      if (ref.read(appConfigProvider).flavor == Flavor.dev)
        GoRoute(
          path: Routes.gallery,
          builder: (context, state) => const ComponentGallery(),
        ),
    ],
  );
  // A deleted account (deleted here, or found out from a refresh or any
  // call) gets its own screen, after the session and the account's cached
  // details are gone (2C plan §2), over the screen that was open; the screens
  // under Account close by themselves (AccountGate). A sign-in refused as
  // deleted opens it from the sign-in screen: there was no session.
  ref
    ..listen(authStatusProvider, (previous, next) {
      if (next case SignedOut(reason: SignOutReason.accountDeleted)
          when previous is! SignedOut) {
        if (router.routerDelegate.currentConfiguration.isEmpty) {
          router.go(Routes.accountDeleted); // The app is still starting.
        } else {
          // After the account screens heard of it and closed.
          scheduleMicrotask(() {
            if (ref.mounted) {
              unawaited(router.push(Routes.accountDeleted));
            }
          });
        }
      }
    })
    ..onDispose(router.dispose);
  return router;
}

/// The root widget: theme, language (English or Urdu, RTL) and routes.
class KitaabApp extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(appLocaleProvider);
    return MaterialApp.router(
      // No DEBUG ribbon in debug builds: it covers the app bar's corner, and
      // the screen goldens would capture it.
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.l10n.appName,
      routerConfig: ref.watch(appRouterProvider),
      locale: locale,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: appLocalizationsDelegates,
      theme: buildAppTheme(
        brightness: Brightness.light,
        languageCode: locale.languageCode,
      ),
      darkTheme: buildAppTheme(
        brightness: Brightness.dark,
        languageCode: locale.languageCode,
      ),
    );
  }
}
