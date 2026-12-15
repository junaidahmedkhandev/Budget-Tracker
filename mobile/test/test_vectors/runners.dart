import 'package:kitaab/core/auth/device_name.dart';
import 'package:kitaab/core/auth/password_rule.dart';
import 'package:kitaab/core/ids/deterministic_ids.dart';
import 'package:kitaab/core/ids/uuid_v5.dart';
import 'package:kitaab/core/money/currency.dart';
import 'package:kitaab/core/money/currency_conversion.dart';
import 'package:kitaab/core/money/exchange_rate.dart';
import 'package:kitaab/core/money/money.dart';
import 'package:kitaab/core/money/money_allocation.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/money/money_rounding.dart';
import 'package:kitaab/core/text/text_normalizer.dart';
import 'package:kitaab/core/time/local_date.dart';
import 'package:kitaab/core/time/periods.dart';

import 'vectors.dart';

/// The Dart runner for every suite marked "dart" in catalog.json. The catalog
/// test checks that these keys match the catalog exactly (ADR-0022).
final Map<String, VectorRunner> dartRunners = {
  'money.rounding': _rounding,
  'money.conversion': _conversion,
  'money.allocation': _allocation,
  'money.limits': _limits,
  'money.format': _format,
  'time.local_date': _localDate,
  'time.periods': _periods,
  'ids.uuidv5': _uuidV5,
  'ids.deterministic': _deterministic,
  'text.normalize': _normalize,
  'auth.password_policy': _passwordPolicy,
  'auth.device_name': _deviceName,
  'auth.device_name_chars': _deviceNameChars,
};

/// Expected errors a Dart runner doesn't check, by suite, with the reason.
/// Those cases are reported as skipped, never as passed.
const Map<String, Map<String, String>> dartSkippedErrors = {
  'auth.password_policy': {
    'password_common':
        'Only the server has the common-password list (PLAN §17.2).',
  },
};

final CurrencyTable currencies = CurrencyTable.fromJson(
  Vectors.file('../reference/currencies.json').readAsStringSync(),
);

Map<String, Object?> _rounding(Map<String, Object?> input) {
  // The vector's decimal string as an exact ratio: "-12.345" → -12345 / 1000.
  final text = input['value']! as String;
  final dot = text.indexOf('.');
  final digits = dot < 0 ? text : text.replaceFirst('.', '');
  final places = dot < 0 ? 0 : text.length - dot - 1;
  return {
    'value': roundHalfAwayFromZero(
      BigInt.parse(digits),
      BigInt.from(10).pow(places),
    ),
  };
}

Map<String, Object?> _conversion(Map<String, Object?> input) {
  final from = currencies.get(input['from'] as String?);
  final to = currencies.get(input['to'] as String?);
  final amount = Money.of(input['amountMinor']! as int, from);
  final rate = ExchangeRate.parse(input['rate']! as String);
  return {'amountMinor': convertMoney(amount, to, rate).amountMinor};
}

Map<String, Object?> _allocation(Map<String, Object?> input) {
  final total = Money.of(input['totalMinor']! as int, currencies.get('PKR'));
  final weights = (input['weights']! as List<Object?>).cast<int>();
  return {
    'parts': [for (final p in allocateMoney(total, weights)) p.amountMinor],
  };
}

Money _money(Object? json) {
  final map = json! as Map<String, Object?>;
  return Money.of(
    map['amountMinor']! as int,
    currencies.get(map['currency'] as String?),
  );
}

Map<String, Object?> _limits(Map<String, Object?> input) {
  final result = switch (input['op']) {
    'create' => _money(input),
    'add' => _money(input['a']) + _money(input['b']),
    'subtract' => _money(input['a']) - _money(input['b']),
    'multiply' => _money(input['a']).multiply(input['factor']! as int),
    final op => throw ArgumentError('unknown op $op'),
  };
  return {'amountMinor': result.amountMinor, 'currency': result.currency.code};
}

Map<String, Object?> _format(Map<String, Object?> input) {
  final money = Money.of(
    input['amountMinor']! as int,
    currencies.get(input['currency'] as String?),
  );
  final options = MoneyFormatOptions(
    grouping: switch (input['grouping']) {
      'international' => DigitGrouping.international,
      'south_asian' => DigitGrouping.southAsian,
      final g => throw ArgumentError('unknown grouping $g'),
    },
    symbol: input['symbol'] as String?,
    decimals: input['decimals']! as bool,
    sign: switch (input['sign']) {
      'negative' => SignDisplay.negative,
      'always' => SignDisplay.always,
      final s => throw ArgumentError('unknown sign $s'),
    },
    isolate: input['isolate']! as bool,
  );
  return {'text': formatMoney(money, options)};
}

Map<String, Object?> _localDate(Map<String, Object?> input) {
  switch (input['op']) {
    case 'fromInstant':
      final local = localDateTimeAt(
        DateTime.parse(input['instantUtc']! as String),
        input['utcOffsetMinutes']! as int,
      );
      return {
        'localDate': local.date.toString(),
        'localTime': local.time.toString(),
      };
    case 'parse':
      return {
        'localDate': LocalDate.parse(input['text']! as String).toString(),
      };
    case final op:
      throw ArgumentError('unknown op $op');
  }
}

Map<String, Object?> _periods(Map<String, Object?> input) {
  final date = LocalDate.parse(input['date']! as String);
  final period = switch (input['op']) {
    'month' => Periods.month(input['startDay']! as int, date),
    'year' => Periods.year(input['startDay']! as int, date),
    'week' => Periods.week(input['startWeekday']! as int, date),
    final op => throw ArgumentError('unknown op $op'),
  };
  final name = period.name;
  return {
    'start': period.start.toString(),
    'end': period.end.toString(),
    if (name != null)
      'name': {'year': name.year, if (name.month != null) 'month': name.month},
  };
}

Map<String, Object?> _uuidV5(Map<String, Object?> input) => {
  'uuid': uuidV5(input['namespace']! as String, input['name']! as String),
};

Map<String, Object?> _deterministic(Map<String, Object?> input) {
  String text(String key) => input[key]! as String;
  final id = switch (input['kind']) {
    'seededCategory' => DeterministicIds.seededCategory(
      text('bookId'),
      text('systemKey'),
    ),
    'tag' => DeterministicIds.tag(text('bookId'), text('name')),
    'keywordRule' => DeterministicIds.keywordRule(
      text('bookId'),
      text('keyword'),
    ),
    'occurrence' => DeterministicIds.occurrence(
      text('ruleId'),
      LocalDate.parse(text('date')),
    ),
    'userSettings' => DeterministicIds.userSettings(text('userId')),
    'notificationPreferences' => DeterministicIds.notificationPreferences(
      text('userId'),
    ),
    'budgetAlert' => DeterministicIds.budgetAlert(
      text('budgetId'),
      text('userId'),
      LocalDate.parse(text('periodStart')),
      input['threshold']! as int,
    ),
    final kind => throw ArgumentError('unknown kind $kind'),
  };
  return {'name': id.name, 'uuid': id.id};
}

Map<String, Object?> _normalize(Map<String, Object?> input) {
  final text = input['text']! as String;
  return {
    'text': switch (input['kind']) {
      'default' => TextNormalizer.normalize(text),
      'tag' => TextNormalizer.normalizeTag(text),
      final k => throw ArgumentError('unknown kind $k'),
    },
  };
}

Map<String, Object?> _passwordPolicy(Map<String, Object?> input) => {
  'normalizedLength': PasswordRule.check(input['password']! as String),
};

Map<String, Object?> _deviceName(Map<String, Object?> input) => {
  'name': DeviceName.clean(input['name']! as String),
};

Map<String, Object?> _deviceNameChars(Map<String, Object?> input) => {
  'ranges': [
    for (final (first, last) in DeviceName.removedRanges[input['category']]!)
      [first, last],
  ],
};
