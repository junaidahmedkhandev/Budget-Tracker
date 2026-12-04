// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'crash_reporting.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(crashBackend)
final crashBackendProvider = CrashBackendProvider._();

final class CrashBackendProvider
    extends $FunctionalProvider<CrashBackend, CrashBackend, CrashBackend>
    with $Provider<CrashBackend> {
  CrashBackendProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'crashBackendProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$crashBackendHash();

  @$internal
  @override
  $ProviderElement<CrashBackend> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  CrashBackend create(Ref ref) {
    return crashBackend(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CrashBackend value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CrashBackend>(value),
    );
  }
}

String _$crashBackendHash() => r'5362d1b5a081ab443b6679a308ae4aa7b2e1e525';

/// Crash reporting: on by default, can be turned off (ADR-0003). The choice
/// is a device-local setting (PLAN §8).

@ProviderFor(CrashReporting)
final crashReportingProvider = CrashReportingProvider._();

/// Crash reporting: on by default, can be turned off (ADR-0003). The choice
/// is a device-local setting (PLAN §8).
final class CrashReportingProvider
    extends $NotifierProvider<CrashReporting, bool> {
  /// Crash reporting: on by default, can be turned off (ADR-0003). The choice
  /// is a device-local setting (PLAN §8).
  CrashReportingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'crashReportingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$crashReportingHash();

  @$internal
  @override
  CrashReporting create() => CrashReporting();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$crashReportingHash() => r'7c712bd35296c6013dd70c25bc5c6b5c8e4c813a';

/// Crash reporting: on by default, can be turned off (ADR-0003). The choice
/// is a device-local setting (PLAN §8).

abstract class _$CrashReporting extends $Notifier<bool> {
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
