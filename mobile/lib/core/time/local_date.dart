import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:meta/meta.dart';

/// A calendar date without a time or time zone (SPEC §8.2, PLAN §6.3), in the
/// proleptic Gregorian calendar, years 1–9999. Transaction dates travel as
/// `YYYY-MM-DD`.
///
/// This type never reads the system clock: "today" comes from the injected
/// clock.
@immutable
final class LocalDate implements Comparable<LocalDate> {
  /// Creates a date, or throws `invalid_date` if it doesn't exist.
  factory(int year, int month, int day) {
    if (!isValid(year, month, day)) {
      throw DomainRuleException(
        DomainErrorCodes.invalidDate,
        '$year-$month-$day is not a real date.',
      );
    }
    return LocalDate._(year, month, day);
  }

  const new _(this.year, this.month, this.day);

  /// Parses exactly `YYYY-MM-DD` with ASCII digits and a real date, or throws
  /// `invalid_date`.
  factory parse(String text) =>
      tryParse(text) ??
      (throw DomainRuleException(
        DomainErrorCodes.invalidDate,
        "'$text' is not a YYYY-MM-DD date.",
      ));

  final int year;
  final int month;
  final int day;

  /// Parses exactly `YYYY-MM-DD`, or returns null.
  static LocalDate? tryParse(String text) {
    if (text.length != 10 || text[4] != '-' || text[7] != '-') {
      return null;
    }
    final year = _readDigits(text, 0, 4);
    final month = _readDigits(text, 5, 2);
    final day = _readDigits(text, 8, 2);
    if (year == null || month == null || day == null) {
      return null;
    }
    return isValid(year, month, day) ? LocalDate._(year, month, day) : null;
  }

  static bool isValid(int year, int month, int day) =>
      year >= 1 &&
      year <= 9999 &&
      month >= 1 &&
      month <= 12 &&
      day >= 1 &&
      day <= daysInMonth(year, month);

  static bool isLeapYear(int year) =>
      (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

  static int daysInMonth(int year, int month) => switch (month) {
    2 => isLeapYear(year) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  /// ISO weekday: 1 = Monday … 7 = Sunday.
  int get isoWeekday => _toUtc().weekday;

  /// The date [days] days later (or earlier, if negative).
  LocalDate addDays(int days) {
    final moved = _toUtc().add(Duration(days: days));
    return LocalDate(moved.year, moved.month, moved.day);
  }

  /// The first day of this date's month.
  LocalDate get firstOfMonth => LocalDate._(year, month, 1);

  /// The first day of the month [months] months later (or earlier).
  LocalDate firstOfMonthPlus(int months) {
    final index = year * 12 + (month - 1) + months;
    return LocalDate(index ~/ 12, index % 12 + 1, 1);
  }

  bool isBefore(LocalDate other) => compareTo(other) < 0;
  bool isAfter(LocalDate other) => compareTo(other) > 0;

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  /// `YYYY-MM-DD`.
  @override
  String toString() => '${_pad(year, 4)}-${_pad(month, 2)}-${_pad(day, 2)}';

  DateTime _toUtc() => DateTime.utc(year, month, day);

  static int? _readDigits(String text, int start, int length) {
    var value = 0;
    for (var i = start; i < start + length; i++) {
      final unit = text.codeUnitAt(i);
      if (unit < 0x30 || unit > 0x39) {
        return null;
      }
      value = value * 10 + (unit - 0x30);
    }
    return value;
  }
}

/// A time of day, to the second.
@immutable
final class LocalTime {
  const new(this.hour, this.minute, this.second);

  final int hour;
  final int minute;
  final int second;

  @override
  bool operator ==(Object other) =>
      other is LocalTime &&
      other.hour == hour &&
      other.minute == minute &&
      other.second == second;

  @override
  int get hashCode => Object.hash(hour, minute, second);

  /// `HH:mm:ss`.
  @override
  String toString() => '${_pad(hour, 2)}:${_pad(minute, 2)}:${_pad(second, 2)}';
}

/// UTC offsets allowed at entry, in minutes.
const minUtcOffsetMinutes = -720;
const maxUtcOffsetMinutes = 840;

/// The local date and time at [instantUtc] for a UTC offset of −720 to +840
/// minutes, or throws `invalid_offset`. [instantUtc] must be a UTC DateTime
/// (from the injected clock).
({LocalDate date, LocalTime time}) localDateTimeAt(
  DateTime instantUtc,
  int utcOffsetMinutes,
) {
  if (!instantUtc.isUtc) {
    throw ArgumentError.value(instantUtc, 'instantUtc', 'must be UTC');
  }
  if (utcOffsetMinutes < minUtcOffsetMinutes ||
      utcOffsetMinutes > maxUtcOffsetMinutes) {
    throw const DomainRuleException(
      DomainErrorCodes.invalidOffset,
      'A UTC offset must be from $minUtcOffsetMinutes to $maxUtcOffsetMinutes '
      'minutes.',
    );
  }
  final local = instantUtc.add(Duration(minutes: utcOffsetMinutes));
  return (
    date: LocalDate(local.year, local.month, local.day),
    time: LocalTime(local.hour, local.minute, local.second),
  );
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');
