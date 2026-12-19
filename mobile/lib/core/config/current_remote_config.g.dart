// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_remote_config.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The remote config the app goes by (PLAN §10.3): the cached one from the
/// first frame, then each answer from the server. Null until the server has
/// answered once on this install.
///
/// Every answer notifies, a `304` (the same config) included: "until the
/// next config says maintenance is off" must hear it.

@ProviderFor(CurrentRemoteConfig)
final currentRemoteConfigProvider = CurrentRemoteConfigProvider._();

/// The remote config the app goes by (PLAN §10.3): the cached one from the
/// first frame, then each answer from the server. Null until the server has
/// answered once on this install.
///
/// Every answer notifies, a `304` (the same config) included: "until the
/// next config says maintenance is off" must hear it.
final class CurrentRemoteConfigProvider
    extends $NotifierProvider<CurrentRemoteConfig, RemoteConfigDto?> {
  /// The remote config the app goes by (PLAN §10.3): the cached one from the
  /// first frame, then each answer from the server. Null until the server has
  /// answered once on this install.
  ///
  /// Every answer notifies, a `304` (the same config) included: "until the
  /// next config says maintenance is off" must hear it.
  CurrentRemoteConfigProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentRemoteConfigProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentRemoteConfigHash();

  @$internal
  @override
  CurrentRemoteConfig create() => CurrentRemoteConfig();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RemoteConfigDto? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RemoteConfigDto?>(value),
    );
  }
}

String _$currentRemoteConfigHash() =>
    r'9c11245c1f1c22db276fc3cdf61cd773f8e7b355';

/// The remote config the app goes by (PLAN §10.3): the cached one from the
/// first frame, then each answer from the server. Null until the server has
/// answered once on this install.
///
/// Every answer notifies, a `304` (the same config) included: "until the
/// next config says maintenance is off" must hear it.

abstract class _$CurrentRemoteConfig extends $Notifier<RemoteConfigDto?> {
  RemoteConfigDto? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RemoteConfigDto?, RemoteConfigDto?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RemoteConfigDto?, RemoteConfigDto?>,
              RemoteConfigDto?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
