import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:meta/meta.dart';

/// An amount in integer minor units of one currency (SPEC §8.1, PLAN §6.2).
/// Never a float or a double. The amount is limited to ±(2^53 − 1) so that it
/// survives JSON and every client exactly.
@immutable
final class Money {
  /// Creates an amount, or throws `money_out_of_range`.
  factory of(int amountMinor, Currency currency) {
    _ensureInRange(amountMinor);
    return Money._(amountMinor, currency);
  }

  /// An exact result, range-checked before it becomes an `int`.
  factory fromExact(BigInt amountMinor, Currency currency) {
    ensureInRangeBig(amountMinor);
    return Money._(amountMinor.toInt(), currency);
  }

  /// Zero in [currency].
  const new zero(this.currency) : amountMinor = 0;

  const new _(this.amountMinor, this.currency);

  /// 2^53 − 1.
  static const maxAmountMinor = 9007199254740991;

  static final BigInt _maxBig = BigInt.from(maxAmountMinor);

  final int amountMinor;
  final Currency currency;

  bool get isZero => amountMinor == 0;
  bool get isNegative => amountMinor < 0;

  Money operator +(Money other) {
    _ensureSameCurrency(other);
    return Money.of(amountMinor + other.amountMinor, currency);
  }

  Money operator -(Money other) {
    _ensureSameCurrency(other);
    return Money.of(amountMinor - other.amountMinor, currency);
  }

  /// Integer multiplication by a 32-bit [factor]. There is no general
  /// division; use `allocateMoney`.
  Money multiply(int factor) {
    if (factor < -0x80000000 || factor > 0x7FFFFFFF) {
      throw ArgumentError.value(factor, 'factor', 'must be a 32-bit integer');
    }
    return Money.fromExact(
      BigInt.from(amountMinor) * BigInt.from(factor),
      currency,
    );
  }

  Money operator -() => Money._(-amountMinor, currency);

  /// Throws `money_out_of_range` unless |[value]| ≤ 2^53 − 1.
  static void ensureInRangeBig(BigInt value) {
    if (value > _maxBig || value < -_maxBig) {
      throw outOfRange();
    }
  }

  static void _ensureInRange(int value) {
    if (value > maxAmountMinor || value < -maxAmountMinor) {
      throw outOfRange();
    }
  }

  static DomainRuleException outOfRange() => const DomainRuleException(
    DomainErrorCodes.moneyOutOfRange,
    'The amount is outside ±(2^53 − 1) minor units.',
  );

  void _ensureSameCurrency(Money other) {
    if (other.currency.code != currency.code) {
      throw DomainRuleException(
        DomainErrorCodes.currencyMismatch,
        "Can't combine ${currency.code} with ${other.currency.code}.",
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.amountMinor == amountMinor &&
      other.currency.code == currency.code;

  @override
  int get hashCode => Object.hash(amountMinor, currency.code);

  /// For debugging only; the UI uses `formatMoney`.
  @override
  String toString() => '$amountMinor ${currency.code}';
}
