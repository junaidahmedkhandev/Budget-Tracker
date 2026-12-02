import 'dart:collection';
import 'dart:convert';

import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:meta/meta.dart';

/// An ISO 4217 currency: code, minor-unit exponent, default display symbol and
/// English name (PLAN §6.2).
@immutable
final class Currency {
  const new({
    required this.code,
    required this.exponent,
    required this.symbol,
    required this.name,
  });

  /// The uppercase ISO 4217 code, for example `PKR`.
  final String code;

  /// The number of minor-unit digits: 2 for PKR, 0 for JPY, 3 for KWD.
  final int exponent;

  /// The default display symbol (CLDR narrow symbol), for example `Rs`.
  final String symbol;

  /// The English name.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is Currency &&
      other.code == code &&
      other.exponent == exponent &&
      other.symbol == symbol &&
      other.name == name;

  @override
  int get hashCode => Object.hash(code, exponent, symbol, name);

  @override
  String toString() => code;
}

/// The currency table. Its source of truth is
/// contracts/reference/currencies.json; the app bundles a byte-identical copy
/// at assets/seed/currencies.json, which a test checks.
final class CurrencyTable {
  new _(List<Currency> currencies)
    : all = UnmodifiableListView(currencies),
      _byCode = {for (final c in currencies) c.code: c};

  /// Parses the JSON document `{ "currencies": [ { code, exponent, symbol,
  /// name }, … ] }`.
  factory fromJson(String json) {
    final root = jsonDecode(json) as Map<String, Object?>;
    final items = root['currencies']! as List<Object?>;
    return CurrencyTable._([
      for (final item in items.cast<Map<String, Object?>>())
        Currency(
          code: item['code']! as String,
          exponent: item['exponent']! as int,
          symbol: item['symbol']! as String,
          name: item['name']! as String,
        ),
    ]);
  }

  /// Every currency, in file order (by code).
  final List<Currency> all;

  final Map<String, Currency> _byCode;

  /// The currency with this exact, uppercase code, or null.
  Currency? tryGet(String? code) => code == null ? null : _byCode[code];

  /// The currency with this exact, uppercase code, or throws
  /// `unknown_currency`.
  Currency get(String? code) =>
      tryGet(code) ??
      (throw DomainRuleException(
        DomainErrorCodes.unknownCurrency,
        "Unknown currency code '$code'.",
      ));
}
