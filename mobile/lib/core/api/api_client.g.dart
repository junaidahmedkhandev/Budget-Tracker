// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'api_client.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The HTTP client for the API. Timeouts suit slow prepaid connections. It
/// sends the device headers, then the session's access token
/// ([AuthInterceptor]). Nothing logs requests or bodies (2C plan §3).

@ProviderFor(apiClient)
final apiClientProvider = ApiClientProvider._();

/// The HTTP client for the API. Timeouts suit slow prepaid connections. It
/// sends the device headers, then the session's access token
/// ([AuthInterceptor]). Nothing logs requests or bodies (2C plan §3).

final class ApiClientProvider extends $FunctionalProvider<Dio, Dio, Dio>
    with $Provider<Dio> {
  /// The HTTP client for the API. Timeouts suit slow prepaid connections. It
  /// sends the device headers, then the session's access token
  /// ([AuthInterceptor]). Nothing logs requests or bodies (2C plan §3).
  ApiClientProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'apiClientProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$apiClientHash();

  @$internal
  @override
  $ProviderElement<Dio> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Dio create(Ref ref) {
    return apiClient(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Dio value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Dio>(value),
    );
  }
}

String _$apiClientHash() => r'6b364af830be36248ad690727b41b67c0e29f1f1';
