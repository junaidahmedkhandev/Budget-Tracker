// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_info.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Set in `main` from package_info_plus; tests override it.

@ProviderFor(appInfo)
final appInfoProvider = AppInfoProvider._();

/// Set in `main` from package_info_plus; tests override it.

final class AppInfoProvider
    extends $FunctionalProvider<AppInfo, AppInfo, AppInfo>
    with $Provider<AppInfo> {
  /// Set in `main` from package_info_plus; tests override it.
  AppInfoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appInfoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appInfoHash();

  @$internal
  @override
  $ProviderElement<AppInfo> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppInfo create(Ref ref) {
    return appInfo(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppInfo value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppInfo>(value),
    );
  }
}

String _$appInfoHash() => r'605ac88a9553d68cf530952a4ddd6d9add72929e';
