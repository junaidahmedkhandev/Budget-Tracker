import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:meta/meta.dart';

/// An exact, positive exchange rate with at most 10 decimal places
/// (PLAN §6.2). Rates travel as decimal strings and are never floating point.
@immutable
final class ExchangeRate {
  const new _(this.text, this.scaledValue, this.decimalPlaces);

  /// Parses ASCII digits with an optional '.' followed by 1–10 digits. No
  /// sign, exponent or spaces. Zero is rejected. Otherwise throws
  /// `invalid_rate`.
  factory parse(String text) {
    final dot = text.indexOf('.');
    final integerPart = dot < 0 ? text : text.substring(0, dot);
    final fractionPart = dot < 0 ? '' : text.substring(dot + 1);

    if (integerPart.isEmpty || !_digitsOnly.hasMatch(integerPart)) {
      throw _invalid(text);
    }
    if (dot >= 0 &&
        (fractionPart.isEmpty ||
            fractionPart.length > maxDecimalPlaces ||
            !_digitsOnly.hasMatch(fractionPart))) {
      throw _invalid(text);
    }

    final scaled = BigInt.parse(integerPart + fractionPart);
    if (scaled == BigInt.zero) {
      throw _invalid(text);
    }
    return ExchangeRate._(text, scaled, fractionPart.length);
  }

  static const maxDecimalPlaces = 10;

  /// The rate used for every conversion in v1.
  static final identity = ExchangeRate.parse('1');

  static final _digitsOnly = RegExp(r'^[0-9]+$');

  /// The rate as written, for example `278.45`.
  final String text;

  /// The rate times 10^[decimalPlaces].
  final BigInt scaledValue;

  final int decimalPlaces;

  static DomainRuleException _invalid(String text) => DomainRuleException(
    DomainErrorCodes.invalidRate,
    "'$text' is not a positive rate with at most $maxDecimalPlaces decimal "
    'places.',
  );

  @override
  bool operator ==(Object other) => other is ExchangeRate && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => text;
}
