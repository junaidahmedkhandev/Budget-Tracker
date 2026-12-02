import 'dart:math' as math;

import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/time/local_date.dart';
import 'package:meta/meta.dart';

/// A period's display name (ADR-0023): a month of a year, or a whole year
/// ([month] is null). Names are for display only; amounts, rollover and alert
/// keys use the period's start date.
@immutable
final class PeriodName {
  const new(this.year, [this.month]);

  final int year;
  final int? month;

  @override
  bool operator ==(Object other) =>
      other is PeriodName && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => month == null ? '$year' : '$year-$month';
}

/// A budget or report period: [start] to [end], both inclusive. Weeks have no
/// [name].
@immutable
final class Period {
  const new(this.start, this.end, [this.name]);

  final LocalDate start;
  final LocalDate end;
  final PeriodName? name;

  bool contains(LocalDate date) => !date.isBefore(start) && !date.isAfter(end);

  @override
  bool operator ==(Object other) =>
      other is Period &&
      other.start == start &&
      other.end == end &&
      other.name == name;

  @override
  int get hashCode => Object.hash(start, end, name);

  @override
  String toString() => '$start..$end ($name)';
}

/// Budget and report periods (PLAN §6.3, ADR-0023), aligned to a book's month
/// start day (1–31) and week start day (1 = Monday … 7 = Sunday).
abstract final class Periods {
  /// The month period containing [date] for month start day [startDay].
  static Period month(int startDay, LocalDate date) {
    _ensureStartDay(startDay);

    var start = _startIn(startDay, date.year, date.month);
    if (date.isBefore(start)) {
      final previous = date.firstOfMonthPlus(-1);
      start = _startIn(startDay, previous.year, previous.month);
    }

    final next = start.firstOfMonthPlus(1);
    final end = _startIn(startDay, next.year, next.month).addDays(-1);

    // Start day 1–15: named after the start month; 16–31: after the
    // following month (ADR-0023).
    final named = start.day <= 15 ? start.firstOfMonth : next;
    return Period(start, end, PeriodName(named.year, named.month));
  }

  /// The year period containing [date]: the month periods named January to
  /// December of one year.
  static Period year(int startDay, LocalDate date) {
    final year = month(startDay, date).name!.year;

    // The period named January starts in January when the start day is 1–15,
    // otherwise in December of the previous year.
    final start = startDay <= 15
        ? _startIn(startDay, year, 1)
        : _startIn(startDay, year - 1, 12);
    final nextStart = startDay <= 15
        ? _startIn(startDay, year + 1, 1)
        : _startIn(startDay, year, 12);
    return Period(start, nextStart.addDays(-1), PeriodName(year));
  }

  /// The week containing [date], starting on ISO weekday [startWeekday]
  /// (1 = Monday … 7 = Sunday).
  static Period week(int startWeekday, LocalDate date) {
    if (startWeekday < 1 || startWeekday > 7) {
      throw const DomainRuleException(
        DomainErrorCodes.invalidStartDay,
        'A week start day must be 1 (Monday) to 7 (Sunday).',
      );
    }
    final start = date.addDays(-((date.isoWeekday - startWeekday + 7) % 7));
    return Period(start, start.addDays(6));
  }

  static void _ensureStartDay(int startDay) {
    if (startDay < 1 || startDay > 31) {
      throw const DomainRuleException(
        DomainErrorCodes.invalidStartDay,
        'A month start day must be 1 to 31.',
      );
    }
  }

  static LocalDate _startIn(int startDay, int year, int month) => LocalDate(
    year,
    month,
    math.min(startDay, LocalDate.daysInMonth(year, month)),
  );
}
