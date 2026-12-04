import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/money_display.dart';
import 'package:kitaab/core/money/currency.dart';

void main() {
  group('the decimals default (SPEC F33, PLAN §6.2)', () {
    const pkr = Currency(code: 'PKR', exponent: 2, symbol: 'Rs', name: 'x');
    const usd = Currency(code: 'USD', exponent: 2, symbol: r'$', name: 'x');
    const kwd = Currency(code: 'KWD', exponent: 3, symbol: 'KD', name: 'x');
    const jpy = Currency(code: 'JPY', exponent: 0, symbol: '¥', name: 'x');

    test('off for PKR', () {
      expect(defaultShowsDecimals(pkr), isFalse);
      expect(defaultMoneyFormatOptions(pkr).decimals, isFalse);
    });

    test('on for other currencies with minor units', () {
      expect(defaultShowsDecimals(usd), isTrue);
      expect(defaultShowsDecimals(kwd), isTrue);
      expect(defaultMoneyFormatOptions(usd).decimals, isTrue);
    });

    test('never for a currency without minor units', () {
      expect(defaultShowsDecimals(jpy), isFalse);
    });
  });
}
