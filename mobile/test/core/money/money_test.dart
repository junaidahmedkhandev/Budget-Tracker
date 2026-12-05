import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/exchange_rate.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_rounding.dart';

/// Value semantics and guards that the shared vectors don't reach. The rules
/// themselves are pinned by test/test_vectors.
void main() {
  final table = CurrencyTable.fromJson(
    File('assets/seed/currencies.json').readAsStringSync(),
  );
  final pkr = table.get('PKR');
  final usd = table.get('USD');

  group('CurrencyTable', () {
    test('loads all 155 currencies with their exponents and symbols', () {
      expect(table.all, hasLength(155));
      expect(pkr.exponent, 2);
      expect(pkr.symbol, 'Rs');
      expect(table.get('JPY').exponent, 0);
      expect(table.get('KWD').exponent, 3);
    });

    test('tryGet returns null for null and unknown codes', () {
      expect(table.tryGet(null), isNull);
      expect(table.tryGet('XYZ'), isNull);
    });

    test('the list cannot be modified', () {
      expect(() => table.all.add(pkr), throwsUnsupportedError);
    });
  });

  group('Currency', () {
    test('is a value', () {
      const copy = Currency(
        code: 'PKR',
        exponent: 2,
        symbol: 'Rs',
        name: 'Pakistani Rupee',
      );
      expect(copy, pkr);
      expect(copy.hashCode, pkr.hashCode);
      expect(copy, isNot(usd));
      expect(pkr.toString(), 'PKR');
    });
  });

  group('Money', () {
    test('is a value of amount and currency', () {
      expect(Money.of(100, pkr), Money.of(100, pkr));
      expect(Money.of(100, pkr).hashCode, Money.of(100, pkr).hashCode);
      expect(Money.of(100, pkr), isNot(Money.of(100, usd)));
      expect(Money.of(100, pkr), isNot(Money.of(101, pkr)));
      expect(Money.of(-5, pkr).toString(), '-5 PKR');
    });

    test('zero, sign and negation', () {
      const zero = Money.zero(
        Currency(
          code: 'PKR',
          exponent: 2,
          symbol: 'Rs',
          name: 'Pakistani Rupee',
        ),
      );
      expect(zero.isZero, isTrue);
      expect(zero.isNegative, isFalse);
      expect(-Money.of(250, pkr), Money.of(-250, pkr));
      expect((-Money.of(250, pkr)).isNegative, isTrue);
    });

    test('multiply accepts only a 32-bit factor', () {
      expect(() => Money.of(1, pkr).multiply(0x80000000), throwsArgumentError);
      expect(() => Money.of(1, pkr).multiply(-0x80000001), throwsArgumentError);
      expect(Money.of(1, pkr).multiply(-0x80000000).amountMinor, -0x80000000);
    });

    test('fromExact range-checks a BigInt result', () {
      expect(
        Money.fromExact(BigInt.from(Money.maxAmountMinor), pkr).amountMinor,
        Money.maxAmountMinor,
      );
      expect(
        () => Money.fromExact(
          BigInt.from(Money.maxAmountMinor) + BigInt.one,
          pkr,
        ),
        throwsA(
          isA<DomainRuleException>().having(
            (e) => e.code,
            'code',
            DomainErrorCodes.moneyOutOfRange,
          ),
        ),
      );
    });
  });

  group('ExchangeRate', () {
    test('identity is "1" and rates compare by their text', () {
      expect(ExchangeRate.identity.text, '1');
      expect(ExchangeRate.identity.scaledValue, BigInt.one);
      expect(ExchangeRate.parse('278.45'), ExchangeRate.parse('278.45'));
      expect(
        ExchangeRate.parse('278.45').hashCode,
        ExchangeRate.parse('278.45').hashCode,
      );
      expect(ExchangeRate.parse('278.45').toString(), '278.45');
      expect(ExchangeRate.parse('278.45').decimalPlaces, 2);
    });

    test('rejects letters in the fraction', () {
      expect(
        () => ExchangeRate.parse('1.2a'),
        throwsA(isA<DomainRuleException>()),
      );
    });
  });

  test('roundHalfAwayFromZero needs a positive denominator', () {
    expect(
      () => roundHalfAwayFromZero(BigInt.one, BigInt.zero),
      throwsArgumentError,
    );
  });

  test('DomainRuleException shows its code', () {
    const e = DomainRuleException('empty_name', 'The name is empty.');
    expect(e.toString(), 'DomainRuleException(empty_name): The name is empty.');
  });
}
