import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/ids/uuid_v5.dart';
import 'package:kitaab/core/time/local_date.dart';
import 'package:kitaab/core/time/periods.dart';

/// Value semantics and guards that the shared vectors don't reach. The rules
/// themselves are pinned by test/test_vectors.
void main() {
  final invalidDate = throwsA(
    isA<DomainRuleException>().having(
      (e) => e.code,
      'code',
      DomainErrorCodes.invalidDate,
    ),
  );

  group('LocalDate', () {
    test('the constructor rejects dates that do not exist', () {
      expect(() => LocalDate(2026, 2, 29), invalidDate);
      expect(() => LocalDate(0, 1, 1), invalidDate);
      expect(() => LocalDate(10000, 1, 1), invalidDate);
      expect(LocalDate(2028, 2, 29).toString(), '2028-02-29');
    });

    test('is a value and orders by year, month, day', () {
      expect(LocalDate(2026, 12, 2), LocalDate(2026, 12, 2));
      expect(LocalDate(2026, 12, 2).hashCode, LocalDate(2026, 12, 2).hashCode);
      expect(LocalDate(2026, 12, 2), isNot(LocalDate(2026, 12, 3)));

      final sorted = [
        LocalDate(2027, 1, 1),
        LocalDate(2026, 12, 31),
        LocalDate(2026, 11, 30),
        LocalDate(2026, 12, 1),
      ]..sort();
      expect(sorted.map((d) => d.toString()), [
        '2026-11-30',
        '2026-12-01',
        '2026-12-31',
        '2027-01-01',
      ]);
      expect(LocalDate(2027, 1, 1).isAfter(LocalDate(2026, 12, 31)), isTrue);
      expect(LocalDate(2026, 12, 31).isAfter(LocalDate(2026, 12, 31)), isFalse);
    });

    test('adds days and months across year boundaries', () {
      expect(LocalDate(2026, 12, 31).addDays(1), LocalDate(2027, 1, 1));
      expect(LocalDate(2028, 3, 1).addDays(-1), LocalDate(2028, 2, 29));
      expect(
        LocalDate(2026, 1, 15).firstOfMonthPlus(-1),
        LocalDate(2025, 12, 1),
      );
      expect(
        LocalDate(2026, 12, 15).firstOfMonthPlus(13),
        LocalDate(2028, 1, 1),
      );
    });

    test('isoWeekday is 1 for Monday and 7 for Sunday', () {
      expect(LocalDate(2026, 11, 30).isoWeekday, 1);
      expect(LocalDate(2026, 12, 6).isoWeekday, 7);
    });

    test('tryParse returns null instead of throwing', () {
      expect(LocalDate.tryParse('2026-02-29'), isNull);
      expect(LocalDate.tryParse('2026-12-02'), LocalDate(2026, 12, 2));
    });
  });

  group('LocalTime', () {
    test('is a value formatted as HH:mm:ss', () {
      expect(const LocalTime(8, 5, 0), const LocalTime(8, 5, 0));
      expect(
        const LocalTime(8, 5, 0).hashCode,
        const LocalTime(8, 5, 0).hashCode,
      );
      expect(const LocalTime(8, 5, 0), isNot(const LocalTime(8, 5, 1)));
      expect(const LocalTime(8, 5, 0).toString(), '08:05:00');
    });
  });

  test('localDateTimeAt refuses a non-UTC DateTime', () {
    expect(
      () => localDateTimeAt(DateTime(2026, 12, 2, 10), 300),
      throwsArgumentError,
    );
  });

  group('Period', () {
    test('is a value and contains its start and end', () {
      final a = Periods.month(25, LocalDate(2026, 12, 2));
      final b = Periods.month(25, LocalDate(2026, 12, 20));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(Periods.month(1, LocalDate(2026, 12, 2))));
      expect(a.contains(LocalDate(2026, 11, 25)), isTrue);
      expect(a.contains(LocalDate(2026, 12, 24)), isTrue);
      expect(a.contains(LocalDate(2026, 12, 25)), isFalse);
      expect(a.contains(LocalDate(2026, 11, 24)), isFalse);
      expect(a.toString(), '2026-11-25..2026-12-24 (2026-12)');
    });

    test('names compare by year and month', () {
      expect(const PeriodName(2026, 12), const PeriodName(2026, 12));
      expect(
        const PeriodName(2026, 12).hashCode,
        const PeriodName(2026, 12).hashCode,
      );
      expect(const PeriodName(2026), isNot(const PeriodName(2026, 1)));
      expect(const PeriodName(2026).toString(), '2026');
      expect(Periods.week(1, LocalDate(2026, 12, 2)).name, isNull);
    });
  });

  test('canonicalUuid lowercases and rejects anything that is not a UUID', () {
    expect(
      canonicalUuid('0193A1B2-C3D4-7CDE-A012-FEDCBA987654'),
      '0193a1b2-c3d4-7cde-a012-fedcba987654',
    );
    expect(
      () => canonicalUuid('0193a1b2c3d47cdea012fedcba987654'),
      throwsFormatException,
    );
    expect(() => canonicalUuid('not-a-uuid'), throwsFormatException);
  });
}
