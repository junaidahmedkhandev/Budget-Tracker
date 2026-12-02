// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_locale.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The language the app shows. Changing it applies immediately and is saved
/// for the next start (PLAN §13).

@ProviderFor(AppLocale)
final appLocaleProvider = AppLocaleProvider._();

/// The language the app shows. Changing it applies immediately and is saved
/// for the next start (PLAN §13).
final class AppLocaleProvider extends $NotifierProvider<AppLocale, Locale> {
  /// The language the app shows. Changing it applies immediately and is saved
  /// for the next start (PLAN §13).
  AppLocaleProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appLocaleProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appLocaleHash();

  @$internal
  @override
  AppLocale create() => AppLocale();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Locale value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Locale>(value),
    );
  }
}

String _$appLocaleHash() => r'ec3f41a6fc0dede762b36f4b635bc4d6556b11a1';

/// The language the app shows. Changing it applies immediately and is saved
/// for the next start (PLAN §13).

abstract class _$AppLocale extends $Notifier<Locale> {
  Locale build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Locale, Locale>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Locale, Locale>,
              Locale,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
