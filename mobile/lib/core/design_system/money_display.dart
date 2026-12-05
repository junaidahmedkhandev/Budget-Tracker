import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/money_format.dart';

/// Currencies whose decimals are off by default (SPEC F33, PLAN §6.2: off for
/// PKR). Every other currency with minor units shows them.
const Set<String> decimalsOffByDefault = {'PKR'};

/// Whether amounts in [currency] show their minor-unit digits when the user
/// hasn't chosen: off for PKR, on for other currencies with minor units, and
/// never for a currency without them (exponent 0).
///
/// The one place this default lives. AmountText, TransactionRow, StatTile and
/// AmountKeypad use it when a screen passes no setting; from Phase 2 the
/// `decimals_by_currency` setting overrides it per currency, and a currency
/// missing from that map falls back to this.
bool defaultShowsDecimals(Currency currency) =>
    currency.exponent > 0 && !decimalsOffByDefault.contains(currency.code);

/// The formatting options for [currency] when a screen passes none: the
/// [defaultShowsDecimals] default, international grouping, the currency's own
/// symbol.
MoneyFormatOptions defaultMoneyFormatOptions(Currency currency) =>
    MoneyFormatOptions(decimals: defaultShowsDecimals(currency));
