// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'forced_update.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(remoteConfigRepository)
final remoteConfigRepositoryProvider = RemoteConfigRepositoryProvider._();

final class RemoteConfigRepositoryProvider
    extends
        $FunctionalProvider<
          RemoteConfigRepository,
          RemoteConfigRepository,
          RemoteConfigRepository
        >
    with $Provider<RemoteConfigRepository> {
  RemoteConfigRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'remoteConfigRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$remoteConfigRepositoryHash();

  @$internal
  @override
  $ProviderElement<RemoteConfigRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RemoteConfigRepository create(Ref ref) {
    return remoteConfigRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RemoteConfigRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RemoteConfigRepository>(value),
    );
  }
}

String _$remoteConfigRepositoryHash() =>
    r'b711f21dd18020ea0b1035b06ceb2389ee5b74c0';

/// Whether this app version must be updated before it can be used
/// (PLAN §3.4: the first route guard). True when the remote config's minimum
/// is above this version, or when the server answered 426 to any call
/// (`/v1/config` included, PLAN §10.4).

@ProviderFor(ForcedUpdate)
final forcedUpdateProvider = ForcedUpdateProvider._();

/// Whether this app version must be updated before it can be used
/// (PLAN §3.4: the first route guard). True when the remote config's minimum
/// is above this version, or when the server answered 426 to any call
/// (`/v1/config` included, PLAN §10.4).
final class ForcedUpdateProvider extends $NotifierProvider<ForcedUpdate, bool> {
  /// Whether this app version must be updated before it can be used
  /// (PLAN §3.4: the first route guard). True when the remote config's minimum
  /// is above this version, or when the server answered 426 to any call
  /// (`/v1/config` included, PLAN §10.4).
  ForcedUpdateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'forcedUpdateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$forcedUpdateHash();

  @$internal
  @override
  ForcedUpdate create() => ForcedUpdate();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$forcedUpdateHash() => r'bc39ecd7a6ef4fdebcd9c4107274475007ac4598';

/// Whether this app version must be updated before it can be used
/// (PLAN §3.4: the first route guard). True when the remote config's minimum
/// is above this version, or when the server answered 426 to any call
/// (`/v1/config` included, PLAN §10.4).

abstract class _$ForcedUpdate extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
