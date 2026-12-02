import 'package:kitaab/core/money/money.dart';

/// Rounds the exact ratio [numerator] / [denominator] to a whole number,
/// with an exact half rounding away from zero (PLAN §6.2). [denominator] must
/// be positive. The result must fit in ±(2^53 − 1), otherwise this throws
/// `money_out_of_range`.
///
/// Every calculation in this app rounds once, at the end, with this function.
int roundHalfAwayFromZero(BigInt numerator, BigInt denominator) {
  if (denominator <= BigInt.zero) {
    throw ArgumentError.value(denominator, 'denominator', 'must be positive');
  }
  var quotient = numerator.abs() ~/ denominator;
  final remainder = numerator.abs().remainder(denominator);
  if (remainder * BigInt.two >= denominator) {
    quotient += BigInt.one;
  }
  final result = numerator.isNegative ? -quotient : quotient;
  Money.ensureInRangeBig(result);
  return result.toInt();
}
