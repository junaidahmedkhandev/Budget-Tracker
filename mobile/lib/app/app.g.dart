// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the app opens: Home, or the screen that says the data was set aside
/// ([Routes.restoreFromAccount]) after the database error screen's "Sign in
/// to restore" (2C plan §2.3). The
/// startup sets it.

@ProviderFor(launchLocation)
final launchLocationProvider = LaunchLocationProvider._();

/// Where the app opens: Home, or the screen that says the data was set aside
/// ([Routes.restoreFromAccount]) after the database error screen's "Sign in
/// to restore" (2C plan §2.3). The
/// startup sets it.

final class LaunchLocationProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// Where the app opens: Home, or the screen that says the data was set aside
  /// ([Routes.restoreFromAccount]) after the database error screen's "Sign in
  /// to restore" (2C plan §2.3). The
  /// startup sets it.
  LaunchLocationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'launchLocationProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$launchLocationHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return launchLocation(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$launchLocationHash() => r'e86e7da42580187c971308b014ad4ebaa6ee5056';

/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update first.
/// Onboarding and app lock join in Phase 2. A deleted account opens its
/// screen.

@ProviderFor(appRouter)
final appRouterProvider = AppRouterProvider._();

/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update first.
/// Onboarding and app lock join in Phase 2. A deleted account opens its
/// screen.

final class AppRouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// The app's router: an email link's token is taken out first, then the
  /// redirect guards run in order (PLAN §3.4): forced update first.
  /// Onboarding and app lock join in Phase 2. A deleted account opens its
  /// screen.
  AppRouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appRouterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appRouterHash();

  @$internal
  @override
  $ProviderElement<GoRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoRouter create(Ref ref) {
    return appRouter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoRouter>(value),
    );
  }
}

String _$appRouterHash() => r'354ac0528ecd650bc2504d9d724a458dcfcf3613';
