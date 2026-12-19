import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:material_ui/material_ui.dart';

/// A currency's name in the app's language: the eight most used in Pakistan
/// have Urdu names; the others keep the table's English name in both
/// languages (owner, 2D answer 7).
String currencyName(AppLocalizations l10n, Currency currency) =>
    switch (currency.code) {
      'PKR' => l10n.currencyNamePkr,
      'USD' => l10n.currencyNameUsd,
      'EUR' => l10n.currencyNameEur,
      'GBP' => l10n.currencyNameGbp,
      'AED' => l10n.currencyNameAed,
      'SAR' => l10n.currencyNameSar,
      'CNY' => l10n.currencyNameCny,
      'INR' => l10n.currencyNameInr,
      _ => currency.name,
    };

/// `PKR · Rs`, kept left to right inside Urdu text.
String currencyCodeAndSymbol(Currency currency) => ltrIsolate(
  currency.symbol == currency.code
      ? currency.code
      : '${currency.code} · ${currency.symbol}',
);

String numberGroupingName(AppLocalizations l10n, DigitGrouping grouping) =>
    switch (grouping) {
      DigitGrouping.southAsian => l10n.numberGroupingSouthAsian,
      DigitGrouping.international => l10n.numberGroupingInternational,
    };

/// 1,234,567 whole units of [currency] in [grouping], as the choice's live
/// sample: `Rs 12,34,567` or `Rs 1,234,567`.
String numberFormatSample(
  BuildContext context,
  Currency currency,
  DigitGrouping grouping,
) {
  var minor = 1234567;
  for (var i = 0; i < currency.exponent; i++) {
    minor *= 10;
  }
  return formatMoney(
    Money.of(minor, currency),
    MoneyFormatOptions(
      grouping: grouping,
      decimals: false,
      isolate: Directionality.of(context) == TextDirection.rtl,
    ),
  );
}
