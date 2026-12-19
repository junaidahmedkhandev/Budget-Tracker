import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/l10n/money_labels.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/onboarding/presentation/currency_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Currency names, labels and number-format samples (PLAN §11.2 steps 2
/// and 3), and the currency search.
void main() {
  final table = CurrencyTable.fromJson(
    File('assets/seed/currencies.json').readAsStringSync(),
  );
  final english = lookupAppLocalizations(AppLocales.english);
  final urdu = lookupAppLocalizations(AppLocales.urdu);
  const named = ['PKR', 'USD', 'EUR', 'GBP', 'AED', 'SAR', 'CNY', 'INR'];

  group('currencyName', () {
    test("English names are the table's", () {
      for (final code in named) {
        final currency = table.get(code);
        expect(currencyName(english, currency), currency.name, reason: code);
      }
    });

    test('the eight have Urdu names; the rest keep the English name', () {
      for (final code in named) {
        final currency = table.get(code);
        expect(currencyName(urdu, currency), isNot(currency.name));
      }
      expect(currencyName(urdu, table.get('PKR')), urdu.currencyNamePkr);
      expect(currencyName(urdu, table.get('CHF')), 'Swiss Franc');
    });
  });

  group('currencyCodeAndSymbol', () {
    test('code and symbol, isolated left to right', () {
      expect(currencyCodeAndSymbol(table.get('PKR')), ltrIsolate('PKR · Rs'));
    });

    test('the code alone when the symbol is the code', () {
      expect(currencyCodeAndSymbol(table.get('BHD')), ltrIsolate('BHD'));
    });
  });

  test('numberGroupingName', () {
    expect(
      numberGroupingName(english, DigitGrouping.southAsian),
      'Lakh and crore',
    );
    expect(
      numberGroupingName(urdu, DigitGrouping.international),
      urdu.numberGroupingInternational,
    );
  });

  group('numberFormatSample', () {
    Future<String> sample(
      WidgetTester tester,
      String code,
      DigitGrouping grouping, {
      TextDirection direction = TextDirection.ltr,
    }) async {
      late String result;
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: Builder(
            builder: (context) {
              result = numberFormatSample(context, table.get(code), grouping);
              return const SizedBox();
            },
          ),
        ),
      );
      return result;
    }

    testWidgets('1,234,567 whole units, in each grouping', (tester) async {
      expect(
        await sample(tester, 'PKR', DigitGrouping.southAsian),
        'Rs\u00a012,34,567',
      );
      expect(
        await sample(tester, 'PKR', DigitGrouping.international),
        'Rs\u00a01,234,567',
      );
    });

    testWidgets('whole units whatever the exponent', (tester) async {
      final yen = await sample(tester, 'JPY', DigitGrouping.international);
      final dinar = await sample(tester, 'KWD', DigitGrouping.international);

      expect(yen, contains('1,234,567'));
      expect(dinar, contains('1,234,567'));
      expect(dinar, isNot(contains('.')));
    });

    testWidgets('isolated in right-to-left text', (tester) async {
      final rtl = await sample(
        tester,
        'PKR',
        DigitGrouping.international,
        direction: TextDirection.rtl,
      );
      final ltr = await sample(tester, 'PKR', DigitGrouping.international);

      expect(rtl, isNot(ltr));
      expect(rtl, contains(ltr));
    });
  });

  group('filterCurrencies', () {
    List<String> codes(String query, {AppLocalizations? l10n}) => [
      for (final c in filterCurrencies(
        table.all,
        query,
        (c) => currencyName(l10n ?? english, c),
      ))
        c.code,
    ];

    test('an empty or blank query keeps every currency', () {
      expect(codes(''), hasLength(table.all.length));
      expect(codes('   '), hasLength(table.all.length));
    });

    test('matches the code, case and spaces ignored', () {
      expect(codes(' pkr '), ['PKR']);
    });

    test('matches the English name', () {
      expect(codes('us dollar'), ['USD']);
      expect(codes('franc'), contains('CHF'));
    });

    test('matches the Urdu name too', () {
      expect(codes(urdu.currencyNamePkr, l10n: urdu), ['PKR']);
    });

    test('nothing matches nonsense', () {
      expect(codes('zzzz'), isEmpty);
    });
  });
}
