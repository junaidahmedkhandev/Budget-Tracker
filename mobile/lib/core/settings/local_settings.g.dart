// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_settings.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(localSettingsStore)
final localSettingsStoreProvider = LocalSettingsStoreProvider._();

final class LocalSettingsStoreProvider
    extends
        $FunctionalProvider<
          LocalSettingsStore,
          LocalSettingsStore,
          LocalSettingsStore
        >
    with $Provider<LocalSettingsStore> {
  LocalSettingsStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localSettingsStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localSettingsStoreHash();

  @$internal
  @override
  $ProviderElement<LocalSettingsStore> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  LocalSettingsStore create(Ref ref) {
    return localSettingsStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LocalSettingsStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LocalSettingsStore>(value),
    );
  }
}

String _$localSettingsStoreHash() =>
    r'f0f822ef3480cfecb0fab16f804cda95e8b8a2a4';

/// The settings as read once before the first frame (PLAN §3.4), so the first
/// frame already has the right language. The app overrides it at startup;
/// empty means nothing has been saved.

@ProviderFor(initialSettings)
final initialSettingsProvider = InitialSettingsProvider._();

/// The settings as read once before the first frame (PLAN §3.4), so the first
/// frame already has the right language. The app overrides it at startup;
/// empty means nothing has been saved.

final class InitialSettingsProvider
    extends
        $FunctionalProvider<
          Map<String, String>,
          Map<String, String>,
          Map<String, String>
        >
    with $Provider<Map<String, String>> {
  /// The settings as read once before the first frame (PLAN §3.4), so the first
  /// frame already has the right language. The app overrides it at startup;
  /// empty means nothing has been saved.
  InitialSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'initialSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$initialSettingsHash();

  @$internal
  @override
  $ProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Map<String, String> create(Ref ref) {
    return initialSettings(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, String>>(value),
    );
  }
}

String _$initialSettingsHash() => r'd024818e6ec4a4ee813868b5f75a2a841db3020b';
