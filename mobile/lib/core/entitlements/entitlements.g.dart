// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'entitlements.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// What this user may use (F36; PLAN §19 Phase 2 item 8).
///
/// - A guest has [freePlan]; nothing is fetched.
/// - Signed in, `GET /v1/entitlements` is fetched when the app starts (after
///   the remote config) and after each sign-in. The answer is cached with the
///   account's ID in `account.entitlements`, so it holds offline; another
///   account's cache is ignored.
/// - At sign-out and account deletion the cache is removed.

@ProviderFor(Entitlements)
final entitlementsProvider = EntitlementsProvider._();

/// What this user may use (F36; PLAN §19 Phase 2 item 8).
///
/// - A guest has [freePlan]; nothing is fetched.
/// - Signed in, `GET /v1/entitlements` is fetched when the app starts (after
///   the remote config) and after each sign-in. The answer is cached with the
///   account's ID in `account.entitlements`, so it holds offline; another
///   account's cache is ignored.
/// - At sign-out and account deletion the cache is removed.
final class EntitlementsProvider
    extends $NotifierProvider<Entitlements, EntitlementsDto> {
  /// What this user may use (F36; PLAN §19 Phase 2 item 8).
  ///
  /// - A guest has [freePlan]; nothing is fetched.
  /// - Signed in, `GET /v1/entitlements` is fetched when the app starts (after
  ///   the remote config) and after each sign-in. The answer is cached with the
  ///   account's ID in `account.entitlements`, so it holds offline; another
  ///   account's cache is ignored.
  /// - At sign-out and account deletion the cache is removed.
  EntitlementsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'entitlementsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$entitlementsHash();

  @$internal
  @override
  Entitlements create() => Entitlements();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EntitlementsDto value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EntitlementsDto>(value),
    );
  }
}

String _$entitlementsHash() => r'97ddeb3be8389fbc83c1b5813ca169b287335689';

/// What this user may use (F36; PLAN §19 Phase 2 item 8).
///
/// - A guest has [freePlan]; nothing is fetched.
/// - Signed in, `GET /v1/entitlements` is fetched when the app starts (after
///   the remote config) and after each sign-in. The answer is cached with the
///   account's ID in `account.entitlements`, so it holds offline; another
///   account's cache is ignored.
/// - At sign-out and account deletion the cache is removed.

abstract class _$Entitlements extends $Notifier<EntitlementsDto> {
  EntitlementsDto build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<EntitlementsDto, EntitlementsDto>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<EntitlementsDto, EntitlementsDto>,
              EntitlementsDto,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
