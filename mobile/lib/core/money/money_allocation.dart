import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/money/money.dart';

/// Splits [total] by non-negative 32-bit integer [weights] with a positive sum,
/// using the largest-remainder method (PLAN §6.2):
/// 1. Part i gets floor(|total| × wᵢ / Σw).
/// 2. The leftover minor units go one each to the largest remainders.
/// 3. Ties go to the lower index.
/// 4. A negative total is allocated as |total|, then every part is negated.
///
/// The parts always sum to [total], and a zero weight always gets zero.
List<Money> allocateMoney(Money total, List<int> weights) {
  if (weights.isEmpty) {
    throw _invalidWeights('At least one weight is needed.');
  }
  var weightSum = 0;
  for (final weight in weights) {
    if (weight < 0 || weight > 0x7FFFFFFF) {
      throw _invalidWeights('Weights must be integers from 0 to 2^31 − 1.');
    }
    weightSum += weight;
  }
  if (weightSum == 0) {
    throw _invalidWeights('The weights must not all be zero.');
  }

  // |total| × weight can reach 2^84, so the products are exact BigInts.
  final magnitude = BigInt.from(total.amountMinor.abs());
  final sum = BigInt.from(weightSum);
  final parts = List<int>.filled(weights.length, 0);
  final remainders = List<BigInt>.filled(weights.length, BigInt.zero);
  var allocated = 0;
  for (var i = 0; i < weights.length; i++) {
    final product = magnitude * BigInt.from(weights[i]);
    parts[i] = (product ~/ sum).toInt();
    remainders[i] = product.remainder(sum);
    allocated += parts[i];
  }

  final order = List<int>.generate(weights.length, (i) => i)
    ..sort((a, b) {
      final byRemainder = remainders[b].compareTo(remainders[a]);
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });
  final leftover = total.amountMinor.abs() - allocated;
  for (var k = 0; k < leftover; k++) {
    parts[order[k]]++;
  }

  final sign = total.isNegative ? -1 : 1;
  return [for (final p in parts) Money.of(sign * p, total.currency)];
}

DomainRuleException _invalidWeights(String message) =>
    DomainRuleException(DomainErrorCodes.invalidWeights, message);
