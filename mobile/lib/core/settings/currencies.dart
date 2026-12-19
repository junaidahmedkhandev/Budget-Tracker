import 'package:flutter/services.dart' show rootBundle;
import 'package:kitaab/core/money/currency.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'currencies.g.dart';

/// The bundled currency table (assets/seed/currencies.json, a byte-identical
/// copy of contracts/reference/currencies.json), read once when first
/// needed. This provider keeps it, so the asset bundle doesn't cache it too.
@Riverpod(keepAlive: true)
Future<CurrencyTable> currencyTable(Ref ref) async => CurrencyTable.fromJson(
  await rootBundle.loadString('assets/seed/currencies.json', cache: false),
);
