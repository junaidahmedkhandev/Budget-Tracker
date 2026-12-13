// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'clipboard_cleaner.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(clipboardCleaner)
final clipboardCleanerProvider = ClipboardCleanerProvider._();

final class ClipboardCleanerProvider
    extends
        $FunctionalProvider<
          ClipboardCleaner,
          ClipboardCleaner,
          ClipboardCleaner
        >
    with $Provider<ClipboardCleaner> {
  ClipboardCleanerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clipboardCleanerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clipboardCleanerHash();

  @$internal
  @override
  $ProviderElement<ClipboardCleaner> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ClipboardCleaner create(Ref ref) {
    return clipboardCleaner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClipboardCleaner value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClipboardCleaner>(value),
    );
  }
}

String _$clipboardCleanerHash() => r'bc12e44b40636957d1754301eb9fdbafc82f0a4c';
