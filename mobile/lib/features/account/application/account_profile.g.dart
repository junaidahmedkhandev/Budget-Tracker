// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account_profile.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The signed-in account (`GET /v1/me`), or null when signed out or not
/// loaded yet (2C plan §2, §3).
///
/// - The answer is cached in the encrypted database, so Settings › Account
///   works offline; the cache is removed at sign-out, and ignored when it's
///   another account's.
/// - It's fetched again when the app starts signed in, when a session
///   starts, and when a screen asks.
/// - A language change while signed in is sent with `PATCH /v1/me`, so the
///   account's emails follow it; offline, it's kept and sent with the next
///   refresh.

@ProviderFor(AccountProfile)
final accountProfileProvider = AccountProfileProvider._();

/// The signed-in account (`GET /v1/me`), or null when signed out or not
/// loaded yet (2C plan §2, §3).
///
/// - The answer is cached in the encrypted database, so Settings › Account
///   works offline; the cache is removed at sign-out, and ignored when it's
///   another account's.
/// - It's fetched again when the app starts signed in, when a session
///   starts, and when a screen asks.
/// - A language change while signed in is sent with `PATCH /v1/me`, so the
///   account's emails follow it; offline, it's kept and sent with the next
///   refresh.
final class AccountProfileProvider
    extends $NotifierProvider<AccountProfile, MeDto?> {
  /// The signed-in account (`GET /v1/me`), or null when signed out or not
  /// loaded yet (2C plan §2, §3).
  ///
  /// - The answer is cached in the encrypted database, so Settings › Account
  ///   works offline; the cache is removed at sign-out, and ignored when it's
  ///   another account's.
  /// - It's fetched again when the app starts signed in, when a session
  ///   starts, and when a screen asks.
  /// - A language change while signed in is sent with `PATCH /v1/me`, so the
  ///   account's emails follow it; offline, it's kept and sent with the next
  ///   refresh.
  AccountProfileProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'accountProfileProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$accountProfileHash();

  @$internal
  @override
  AccountProfile create() => AccountProfile();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MeDto? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MeDto?>(value),
    );
  }
}

String _$accountProfileHash() => r'7d9d6be71f3f53f6eeba90d4db42a43320aaf584';

/// The signed-in account (`GET /v1/me`), or null when signed out or not
/// loaded yet (2C plan §2, §3).
///
/// - The answer is cached in the encrypted database, so Settings › Account
///   works offline; the cache is removed at sign-out, and ignored when it's
///   another account's.
/// - It's fetched again when the app starts signed in, when a session
///   starts, and when a screen asks.
/// - A language change while signed in is sent with `PATCH /v1/me`, so the
///   account's emails follow it; offline, it's kept and sent with the next
///   refresh.

abstract class _$AccountProfile extends $Notifier<MeDto?> {
  MeDto? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MeDto?, MeDto?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MeDto?, MeDto?>,
              MeDto?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
