// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'forced_update_screen.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(storeLauncher)
final storeLauncherProvider = StoreLauncherProvider._();

final class StoreLauncherProvider
    extends $FunctionalProvider<StoreLauncher, StoreLauncher, StoreLauncher>
    with $Provider<StoreLauncher> {
  StoreLauncherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'storeLauncherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$storeLauncherHash();

  @$internal
  @override
  $ProviderElement<StoreLauncher> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StoreLauncher create(Ref ref) {
    return storeLauncher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StoreLauncher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StoreLauncher>(value),
    );
  }
}

String _$storeLauncherHash() => r'54da2beb5833fd6ba5262ecaa177ff7f13e83f61';
