using System.Globalization;
using System.Numerics;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>
/// An exact, positive exchange rate with at most 10 decimal places (PLAN §6.2). Rates travel as decimal
/// strings and are never floating point.
/// </summary>
public sealed record ExchangeRate
{
    public const int MaxDecimalPlaces = 10;

    private ExchangeRate(BigInteger scaledValue, int decimalPlaces, string text)
    {
        ScaledValue = scaledValue;
        DecimalPlaces = decimalPlaces;
        Text = text;
    }

    /// <summary>The rate as written, for example "278.45".</summary>
    public string Text { get; }

    /// <summary>The rate times 10^<see cref="DecimalPlaces"/>.</summary>
    internal BigInteger ScaledValue { get; }

    internal int DecimalPlaces { get; }

    public static ExchangeRate Identity { get; } = Parse("1");

    /// <summary>Parses digits with an optional '.' and 1–10 decimals; no sign, exponent or spaces.</summary>
    public static ExchangeRate Parse(string? text)
    {
        if (string.IsNullOrEmpty(text))
        {
            throw Invalid(text);
        }

        var dot = text.IndexOf('.', StringComparison.Ordinal);
        var integerPart = dot < 0 ? text : text[..dot];
        var fractionPart = dot < 0 ? string.Empty : text[(dot + 1)..];

        if (integerPart.Length == 0 || !integerPart.All(char.IsAsciiDigit))
        {
            throw Invalid(text);
        }

        if (dot >= 0 && (fractionPart.Length is 0 or > MaxDecimalPlaces || !fractionPart.All(char.IsAsciiDigit)))
        {
            throw Invalid(text);
        }

        var scaled = BigInteger.Parse(integerPart + fractionPart, NumberStyles.None, CultureInfo.InvariantCulture);
        if (scaled.IsZero)
        {
            throw Invalid(text);
        }

        return new ExchangeRate(scaled, fractionPart.Length, text);
    }

    public override string ToString() => Text;

    private static DomainRuleException Invalid(string? text) =>
        new(DomainErrorCodes.InvalidRate, $"'{text}' is not a positive rate with at most {MaxDecimalPlaces} decimal places.");
}
