using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Time;

/// <summary>A period's display name (ADR-0023): a month of a year, or a year (Month is null).</summary>
public sealed record PeriodName(int Year, int? Month);

/// <summary>An inclusive range of local dates. Weeks have no name.</summary>
public sealed record Period(DateOnly Start, DateOnly End, PeriodName? Name);

/// <summary>
/// Budget and report periods (PLAN §6.3, ADR-0023), aligned to a book's month start day (1–31) and week
/// start day (1 = Monday … 7 = Sunday).
/// </summary>
public static class Periods
{
    /// <summary>The month period containing <paramref name="date"/>.</summary>
    public static Period Month(int startDay, DateOnly date)
    {
        EnsureStartDay(startDay);

        var start = StartIn(startDay, date.Year, date.Month);
        if (date < start)
        {
            var previous = FirstOfMonth(date).AddMonths(-1);
            start = StartIn(startDay, previous.Year, previous.Month);
        }

        var next = FirstOfMonth(start).AddMonths(1);
        var end = StartIn(startDay, next.Year, next.Month).AddDays(-1);

        // Start day 1–15: named after the start month; 16–31: after the following month (ADR-0023).
        var named = start.Day <= 15 ? FirstOfMonth(start) : FirstOfMonth(start).AddMonths(1);
        return new Period(start, end, new PeriodName(named.Year, named.Month));
    }

    /// <summary>The year period containing <paramref name="date"/>: the months named January to December.</summary>
    public static Period Year(int startDay, DateOnly date)
    {
        var year = Month(startDay, date).Name!.Year;

        // The period named January starts in January when the start day is 1–15, otherwise in December
        // of the previous year.
        var start = startDay <= 15 ? StartIn(startDay, year, 1) : StartIn(startDay, year - 1, 12);
        var nextStart = startDay <= 15 ? StartIn(startDay, year + 1, 1) : StartIn(startDay, year, 12);
        return new Period(start, nextStart.AddDays(-1), new PeriodName(year, null));
    }

    /// <summary>The week containing <paramref name="date"/>, starting on ISO weekday 1–7.</summary>
    public static Period Week(int startWeekday, DateOnly date)
    {
        if (startWeekday is < 1 or > 7)
        {
            throw new DomainRuleException(DomainErrorCodes.InvalidStartDay, "A week start day must be 1 (Monday) to 7 (Sunday).");
        }

        var isoWeekday = date.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)date.DayOfWeek;
        var start = date.AddDays(-((isoWeekday - startWeekday + 7) % 7));
        return new Period(start, start.AddDays(6), null);
    }

    private static void EnsureStartDay(int startDay)
    {
        if (startDay is < 1 or > 31)
        {
            throw new DomainRuleException(DomainErrorCodes.InvalidStartDay, "A month start day must be 1 to 31.");
        }
    }

    private static DateOnly StartIn(int startDay, int year, int month) =>
        new(year, month, Math.Min(startDay, DateTime.DaysInMonth(year, month)));

    private static DateOnly FirstOfMonth(DateOnly date) => new(date.Year, date.Month, 1);
}
