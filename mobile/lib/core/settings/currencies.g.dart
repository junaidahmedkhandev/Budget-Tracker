// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'currencies.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The bundled currency table (assets/seed/currencies.json, a byte-identical
/// copy of contracts/reference/currencies.json), read once when first
/// needed. This provider keeps it, so the asset bundle doesn't cache it too.

@ProviderFor(currencyTable)
final currencyTableProvider = CurrencyTableProvider._();

/// The bundled currency table (assets/seed/currencies.json, a byte-identical
/// copy of contracts/reference/currencies.json), read once when first
/// needed. This provider keeps it, so the asset bundle doesn't cache it too.

final class CurrencyTableProvider
    extends
        $FunctionalProvider<
          AsyncValue<CurrencyTable>,
          CurrencyTable,
          FutureOr<CurrencyTable>
        >
    with $FutureModifier<CurrencyTable>, $FutureProvider<CurrencyTable> {
  /// The bundled currency table (assets/seed/currencies.json, a byte-identical
  /// copy of contracts/reference/currencies.json), read once when first
  /// needed. This provider keeps it, so the asset bundle doesn't cache it too.
  CurrencyTableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currencyTableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currencyTableHash();

  @$internal
  @override
  $FutureProviderElement<CurrencyTable> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CurrencyTable> create(Ref ref) {
    return currencyTable(ref);
  }
}

String _$currencyTableHash() => r'9b8eac5a8c91d8b042bb81d3a293a3658482e005';
