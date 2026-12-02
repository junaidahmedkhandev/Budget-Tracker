using System.Globalization;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Time;

/// <summary>A local date and time of day, as recorded on a transaction (PLAN §6.3).</summary>
public readonly record struct LocalDateTimeParts(DateOnly Date, TimeOnly Time);

/// <summary>
/// Local dates (PLAN §6.3, SPEC §8.2). A transaction's date is a local YYYY-MM-DD plus the UTC offset at
/// entry. This class never reads the clock; callers pass instants from an injected TimeProvider.
/// </summary>
public static class LocalDates
{
    public const int MinUtcOffsetMinutes = -720;
    public const int MaxUtcOffsetMinutes = 840;

    /// <summary>Parses exactly YYYY-MM-DD with ASCII digits and a real date, or throws <c>invalid_date</c>.</summary>
    public static DateOnly Parse(string? text) =>
        TryParse(text, out var date)
            ? date
            : throw new DomainRuleException(DomainErrorCodes.InvalidDate, $"'{text}' is not a YYYY-MM-DD date.");

    public static bool TryParse(string? text, out DateOnly date)
    {
        date = default;
        if (text is null || text.Length != 10 || text[4] != '-' || text[7] != '-')
        {
            return false;
        }

        if (!TryReadDigits(text, 0, 4, out var year) ||
            !TryReadDigits(text, 5, 2, out var month) ||
            !TryReadDigits(text, 8, 2, out var day))
        {
            return false;
        }

        if (year < 1 || month is < 1 or > 12 || day < 1 || day > DateTime.DaysInMonth(year, month))
        {
            return false;
        }

        date = new DateOnly(year, month, day);
        return true;
    }

    public static string Format(DateOnly date) => date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    /// <summary>The local date and time at <paramref name="instant"/> for a UTC offset of −720 to +840 minutes.</summary>
    public static LocalDateTimeParts FromInstant(DateTimeOffset instant, int utcOffsetMinutes)
    {
        if (utcOffsetMinutes is < MinUtcOffsetMinutes or > MaxUtcOffsetMinutes)
        {
            throw new DomainRuleException(
                DomainErrorCodes.InvalidOffset,
                $"A UTC offset must be from {MinUtcOffsetMinutes} to {MaxUtcOffsetMinutes} minutes.");
        }

        var local = instant.UtcDateTime.AddMinutes(utcOffsetMinutes);
        return new LocalDateTimeParts(DateOnly.FromDateTime(local), TimeOnly.FromDateTime(local));
    }

    private static bool TryReadDigits(string text, int start, int length, out int value)
    {
        value = 0;
        for (var i = start; i < start + length; i++)
        {
            if (!char.IsAsciiDigit(text[i]))
            {
                return false;
            }

            value = (value * 10) + (text[i] - '0');
        }

        return true;
    }
}
