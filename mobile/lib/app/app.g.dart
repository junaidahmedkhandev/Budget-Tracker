// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update first.
/// Onboarding and app lock join in Phase 2.

@ProviderFor(appRouter)
final appRouterProvider = AppRouterProvider._();

/// The app's router: an email link's token is taken out first, then the
/// redirect guards run in order (PLAN §3.4): forced update first.
/// Onboarding and app lock join in Phase 2.

final class AppRouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// The app's router: an email link's token is taken out first, then the
  /// redirect guards run in order (PLAN §3.4): forced update first.
  /// Onboarding and app lock join in Phase 2.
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

String _$appRouterHash() => r'ed0236a7728b3e9a93e961f0516fb2c86d177521';
