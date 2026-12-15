// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'set_aside_data.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The phone's set-aside data. `main` provides it (`app_startup.dart`);
/// tests override it.

@ProviderFor(setAsideData)
final setAsideDataProvider = SetAsideDataProvider._();

/// The phone's set-aside data. `main` provides it (`app_startup.dart`);
/// tests override it.

final class SetAsideDataProvider
    extends $FunctionalProvider<SetAsideData, SetAsideData, SetAsideData>
    with $Provider<SetAsideData> {
  /// The phone's set-aside data. `main` provides it (`app_startup.dart`);
  /// tests override it.
  SetAsideDataProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'setAsideDataProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$setAsideDataHash();

  @$internal
  @override
  $ProviderElement<SetAsideData> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SetAsideData create(Ref ref) {
    return setAsideData(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SetAsideData value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SetAsideData>(value),
    );
  }
}

String _$setAsideDataHash() => r'8680e766b1f9c5187d52c45c9bd0ea65a398616d';

/// The set-aside files, for Settings: its row shows only when there are any.

@ProviderFor(setAsideFiles)
final setAsideFilesProvider = SetAsideFilesProvider._();

/// The set-aside files, for Settings: its row shows only when there are any.

final class SetAsideFilesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SetAsideFile>>,
          List<SetAsideFile>,
          FutureOr<List<SetAsideFile>>
        >
    with
        $FutureModifier<List<SetAsideFile>>,
        $FutureProvider<List<SetAsideFile>> {
  /// The set-aside files, for Settings: its row shows only when there are any.
  SetAsideFilesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'setAsideFilesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$setAsideFilesHash();

  @$internal
  @override
  $FutureProviderElement<List<SetAsideFile>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<SetAsideFile>> create(Ref ref) {
    return setAsideFiles(ref);
  }
}

String _$setAsideFilesHash() => r'ec74569666accfe51106ba34cdc76f11a32dd7c5';
