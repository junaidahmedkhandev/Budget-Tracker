// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'analytics_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Builds the transport when analytics starts. Tests override it with a
/// fake, so no test ever sends a real event.

@ProviderFor(analyticsTransportFactory)
final analyticsTransportFactoryProvider = AnalyticsTransportFactoryProvider._();

/// Builds the transport when analytics starts. Tests override it with a
/// fake, so no test ever sends a real event.

final class AnalyticsTransportFactoryProvider
    extends
        $FunctionalProvider<
          AnalyticsTransport Function(String projectKey),
          AnalyticsTransport Function(String projectKey),
          AnalyticsTransport Function(String projectKey)
        >
    with $Provider<AnalyticsTransport Function(String projectKey)> {
  /// Builds the transport when analytics starts. Tests override it with a
  /// fake, so no test ever sends a real event.
  AnalyticsTransportFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'analyticsTransportFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$analyticsTransportFactoryHash();

  @$internal
  @override
  $ProviderElement<AnalyticsTransport Function(String projectKey)>
  $createElement($ProviderPointer pointer) => $ProviderElement(pointer);

  @override
  AnalyticsTransport Function(String projectKey) create(Ref ref) {
    return analyticsTransportFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(
    AnalyticsTransport Function(String projectKey) value,
  ) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<AnalyticsTransport Function(String projectKey)>(
            value,
          ),
    );
  }
}

String _$analyticsTransportFactoryHash() =>
    r'6ad344b2528dd4888aa87234dfeceed294ed2124';

/// Reads PLAN §14.2's `os_major`. Tests override it.

@ProviderFor(osMajorReader)
final osMajorReaderProvider = OsMajorReaderProvider._();

/// Reads PLAN §14.2's `os_major`. Tests override it.

final class OsMajorReaderProvider
    extends
        $FunctionalProvider<
          Future<int?> Function(),
          Future<int?> Function(),
          Future<int?> Function()
        >
    with $Provider<Future<int?> Function()> {
  /// Reads PLAN §14.2's `os_major`. Tests override it.
  OsMajorReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'osMajorReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$osMajorReaderHash();

  @$internal
  @override
  $ProviderElement<Future<int?> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<int?> Function() create(Ref ref) {
    return osMajorReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<int?> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<int?> Function()>(value),
    );
  }
}

String _$osMajorReaderHash() => r'f5f88eb40b1b0b9812b27487c1d97b4fd698d300';

/// The analytics client. It does nothing until the user consents
/// ([Analytics.start]), and nothing at all without the build's project key.

@ProviderFor(analytics)
final analyticsProvider = AnalyticsProvider._();

/// The analytics client. It does nothing until the user consents
/// ([Analytics.start]), and nothing at all without the build's project key.

final class AnalyticsProvider
    extends $FunctionalProvider<Analytics, Analytics, Analytics>
    with $Provider<Analytics> {
  /// The analytics client. It does nothing until the user consents
  /// ([Analytics.start]), and nothing at all without the build's project key.
  AnalyticsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'analyticsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$analyticsHash();

  @$internal
  @override
  $ProviderElement<Analytics> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Analytics create(Ref ref) {
    return analytics(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Analytics value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Analytics>(value),
    );
  }
}

String _$analyticsHash() => r'2add71af18f28c471d0aa78062ee0bcb4d87d3e0';
