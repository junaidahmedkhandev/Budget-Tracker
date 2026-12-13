import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/dev/gallery/component_gallery.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/app_update/presentation/forced_update_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app.g.dart';

/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update first.
/// Onboarding and app lock join in Phase 2.
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(forcedUpdateProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  String? forcedUpdateGuard(GoRouterState state) {
    if (ref.read(forcedUpdateProvider)) {
      return Routes.update;
    }
    return state.matchedLocation == Routes.update ? Routes.home : null;
  }

  final pendingLink = ref.read(pendingEmailLinkProvider);
  final router = buildRouter(
    rootNavigatorKey: GlobalKey<NavigatorState>(debugLabel: 'root'),
    // An email link's token leaves the location before any page is built
    // (2C plan §2.1). The router keeps no history or restoration data
    // (MaterialApp.router has no restorationScopeId) and logs nothing
    // (debugLogDiagnostics stays off).
    captureLink: (location) => captureEmailLink(location, pendingLink),
    guards: [forcedUpdateGuard],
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
  ref.onDispose(router.dispose);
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
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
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
