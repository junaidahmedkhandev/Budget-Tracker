import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_rounding.dart';

/// How digits are grouped (PLAN §6.2).
enum DigitGrouping {
  /// 1,234,567
  international,

  /// 12,34,567: the last three digits, then groups of two.
  southAsian,
}

/// When a sign is shown.
enum SignDisplay {
  /// Only a negative amount has a sign.
  negative,

  /// A positive amount shows '+' too, for example income. Zero never has a
  /// sign.
  always,
}

/// Display options for [formatMoney].
final class MoneyFormatOptions {
  const new({
    this.grouping = DigitGrouping.international,
    this.symbol,
    this.decimals = true,
    this.sign = SignDisplay.negative,
    this.isolate = false,
  });

  final DigitGrouping grouping;

  /// Overrides the currency table's symbol, for example `PKR` or `₨`.
  final String? symbol;

  /// Show the minor-unit digits. When false, the amount is rounded half away
  /// from zero to whole units, for display only.
  final bool decimals;

  final SignDisplay sign;

  /// Wrap the result in an LTR isolate (U+2066 … U+2069) for use inside RTL
  /// text.
  final bool isolate;
}

const _minusSign = '\u2212';
const _noBreakSpace = '\u00a0';
const _leftToRightIsolate = '\u2066';
const _popDirectionalIsolate = '\u2069';

/// Formats [money] for display (PLAN §6.2, pinned by the `money.format`
/// vectors): `[sign]symbol` + no-break space + number. Digits are always
/// ASCII, in English and in Urdu.
String formatMoney(Money money, MoneyFormatOptions options) {
  final exponent = money.currency.exponent;
  final showDecimals = options.decimals && exponent > 0;

  // The magnitude in display units: minor units, or whole units after
  // rounding. The sign is decided after rounding, so −0.49 shows as "Rs 0".
  final int displayed;
  if (showDecimals || exponent == 0) {
    displayed = money.amountMinor;
  } else {
    displayed = roundHalfAwayFromZero(
      BigInt.from(money.amountMinor),
      BigInt.from(10).pow(exponent),
    );
  }

  final digits = displayed.abs().toString();
  final String integerDigits;
  final String fraction;
  if (showDecimals) {
    final padded = digits.padLeft(exponent + 1, '0');
    integerDigits = padded.substring(0, padded.length - exponent);
    fraction = '.${padded.substring(padded.length - exponent)}';
  } else {
    integerDigits = digits;
    fraction = '';
  }

  final String sign;
  if (displayed < 0) {
    sign = _minusSign;
  } else if (displayed > 0 && options.sign == SignDisplay.always) {
    sign = '+';
  } else {
    sign = '';
  }

  final symbol = options.symbol ?? money.currency.symbol;
  final text =
      '$sign$symbol$_noBreakSpace'
      '${_group(integerDigits, options.grouping)}$fraction';
  return options.isolate
      ? '$_leftToRightIsolate$text$_popDirectionalIsolate'
      : text;
}

String _group(String digits, DigitGrouping grouping) {
  if (digits.length <= 3) {
    return digits;
  }
  final head = digits.substring(0, digits.length - 3);
  final tail = digits.substring(digits.length - 3);
  final groupSize = grouping == DigitGrouping.southAsian ? 2 : 3;

  final groups = <String>[];
  var end = head.length;
  while (end > 0) {
    final start = end - groupSize < 0 ? 0 : end - groupSize;
    groups.insert(0, head.substring(start, end));
    end = start;
  }
  return '${groups.join(',')},$tail';
}
