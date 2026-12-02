import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/exchange_rate.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_rounding.dart';

/// Converts [amount] into [to] at [rate] (PLAN §6.2):
/// `round(minor_from × rate × 10^(exp_to − exp_from))`, computed exactly and
/// rounded half away from zero once. In v1 the rate is always "1".
Money convertMoney(Money amount, Currency to, ExchangeRate rate) {
  var numerator = BigInt.from(amount.amountMinor) * rate.scaledValue;
  var denominator = BigInt.from(10).pow(rate.decimalPlaces);
  final exponentShift = to.exponent - amount.currency.exponent;
  if (exponentShift >= 0) {
    numerator *= BigInt.from(10).pow(exponentShift);
  } else {
    denominator *= BigInt.from(10).pow(-exponentShift);
  }
  return Money.of(roundHalfAwayFromZero(numerator, denominator), to);
}
