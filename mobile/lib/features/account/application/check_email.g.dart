// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'check_email.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(checkEmailTarget)
final checkEmailTargetProvider = CheckEmailTargetProvider._();

final class CheckEmailTargetProvider
    extends
        $FunctionalProvider<
          CheckEmailTarget,
          CheckEmailTarget,
          CheckEmailTarget
        >
    with $Provider<CheckEmailTarget> {
  CheckEmailTargetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'checkEmailTargetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$checkEmailTargetHash();

  @$internal
  @override
  $ProviderElement<CheckEmailTarget> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  CheckEmailTarget create(Ref ref) {
    return checkEmailTarget(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CheckEmailTarget value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CheckEmailTarget>(value),
    );
  }
}

String _$checkEmailTargetHash() => r'3018e9a6349b1c38785267950efc792799430cb9';
