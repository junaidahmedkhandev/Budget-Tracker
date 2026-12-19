import 'dart:convert';

import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/ids/deterministic_ids.dart';
import 'package:kitaab/core/money/money_format.dart';

/// How a currency is labelled (SPEC F33: Rs / PKR / ₨).
enum CurrencyDisplay {
  /// The currency table's symbol: `Rs` for PKR.
  rs,

  /// The ISO code: `PKR`.
  code,

  /// The rupee sign `₨` for PKR; other currencies keep their table symbol.
  symbol,
}

/// The user's settings (PLAN §7 `userdata.user_settings`, SPEC F33), in the
/// user scope. In 2D the "user" is the install's local owner ID
/// (`SettingsKeys.localOwnerId`).
///
/// Fields keep their wire values where 2D doesn't interpret them yet
/// (`theme`, `dateFormat`, `defaultAccountByBook`), so a later setting adds
/// its meaning without a migration.
final class UserSettings {
  const new({
    required this.id,
    required this.userId,
    this.language = 'en',
    this.theme = 'system',
    this.numberGrouping = DigitGrouping.international,
    this.currencyDisplay = CurrencyDisplay.rs,
    this.decimalsByCurrency = const {},
    this.dateFormat = 'dmy',
    this.defaultAccountByBook = const {},
    this.serverVersion = 0,
  });

  /// The defaults for [userId], before anything is saved.
  factory defaults(String userId) => UserSettings(
    id: DeterministicIds.userSettings(userId).id,
    userId: userId,
  );

  factory fromRow(UserSettingsRow row) => UserSettings(
    id: row.id,
    userId: row.userId,
    language: row.language,
    theme: row.theme,
    numberGrouping: _groupingFromWire(row.numberGrouping),
    currencyDisplay: CurrencyDisplay.values.byName(row.currencyDisplay),
    decimalsByCurrency: (jsonDecode(row.decimalsByCurrency) as Map)
        .cast<String, bool>(),
    dateFormat: row.dateFormat,
    defaultAccountByBook: (jsonDecode(row.defaultAccountByBook) as Map)
        .cast<String, String>(),
    serverVersion: row.serverVersion,
  );

  final String id;
  final String userId;

  /// `en` or `ur`.
  final String language;
  final String theme;
  final DigitGrouping numberGrouping;
  final CurrencyDisplay currencyDisplay;

  /// Per currency code: whether amounts show their minor units. A missing
  /// currency uses `defaultShowsDecimals`.
  final Map<String, bool> decimalsByCurrency;
  final String dateFormat;

  /// Per book ID: the account preselected in new entries.
  final Map<String, String> defaultAccountByBook;

  /// The row's `server_version`: 0 until Phase 3 first syncs it.
  final int serverVersion;

  /// The keyed maps (sync-protocol §3), by wire name.
  static const mapFields = {'decimalsByCurrency', 'defaultAccountByBook'};

  UserSettings copyWith({String? language, DigitGrouping? numberGrouping}) =>
      UserSettings(
        id: id,
        userId: userId,
        language: language ?? this.language,
        theme: theme,
        numberGrouping: numberGrouping ?? this.numberGrouping,
        currencyDisplay: currencyDisplay,
        decimalsByCurrency: decimalsByCurrency,
        dateFormat: dateFormat,
        defaultAccountByBook: defaultAccountByBook,
        serverVersion: serverVersion,
      );

  /// The synced fields as the wire has them (camelCase, sync-protocol §3).
  Map<String, Object?> toWire() => {
    'language': language,
    'theme': theme,
    'numberGrouping': numberGroupingWire,
    'currencyDisplay': currencyDisplay.name,
    'decimalsByCurrency': decimalsByCurrency,
    'dateFormat': dateFormat,
    'defaultAccountByBook': defaultAccountByBook,
  };

  /// `number_grouping`'s stored and wire value.
  String get numberGroupingWire => switch (numberGrouping) {
    DigitGrouping.international => 'international',
    DigitGrouping.southAsian => 'south_asian',
  };

  static DigitGrouping _groupingFromWire(String value) => switch (value) {
    'international' => DigitGrouping.international,
    'south_asian' => DigitGrouping.southAsian,
    _ => throw FormatException('Unknown number grouping "$value".'),
  };
}
