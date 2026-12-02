using System.Globalization;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>
/// An amount in integer minor units of one currency (PLAN §6.2). Never a float or a double.
/// The amount is limited to ±(2^53 − 1) so that it survives JSON and every client exactly.
/// </summary>
public sealed record Money
{
    /// <summary>2^53 − 1.</summary>
    public const long MaxAmountMinor = 9_007_199_254_740_991;

    private Money(long amountMinor, string currency)
    {
        AmountMinor = amountMinor;
        Currency = currency;
    }

    public long AmountMinor { get; }

    /// <summary>The ISO 4217 code.</summary>
    public string Currency { get; }

    public static Money Of(long amountMinor, string currency)
    {
        var info = Currencies.Get(currency);
        EnsureInRange(amountMinor);
        return new Money(amountMinor, info.Code);
    }

    public static Money Zero(string currency) => Of(0, currency);

    public Money Add(Money other)
    {
        ArgumentNullException.ThrowIfNull(other);
        EnsureSameCurrency(other);
        return Of(AmountMinor + other.AmountMinor, Currency);
    }

    public Money Subtract(Money other)
    {
        ArgumentNullException.ThrowIfNull(other);
        EnsureSameCurrency(other);
        return Of(AmountMinor - other.AmountMinor, Currency);
    }

    /// <summary>Integer multiplication. There is no general division; use <see cref="MoneyAllocation"/>.</summary>
    public Money Multiply(int factor) => FromExact((Int128)AmountMinor * factor, Currency);

    public Money Negate() => new(-AmountMinor, Currency);

    public override string ToString() =>
        string.Create(CultureInfo.InvariantCulture, $"{AmountMinor} {Currency}");

    internal static Money FromExact(Int128 amountMinor, string currency)
    {
        if (amountMinor > MaxAmountMinor || amountMinor < -MaxAmountMinor)
        {
            throw OutOfRange();
        }

        return Of((long)amountMinor, currency);
    }

    internal static void EnsureInRange(long amountMinor)
    {
        if (amountMinor is > MaxAmountMinor or < -MaxAmountMinor)
        {
            throw OutOfRange();
        }
    }

    internal static DomainRuleException OutOfRange() =>
        new(DomainErrorCodes.MoneyOutOfRange, "The amount is outside ±(2^53 − 1) minor units.");

    private void EnsureSameCurrency(Money other)
    {
        if (!string.Equals(Currency, other.Currency, StringComparison.Ordinal))
        {
            throw new DomainRuleException(
                DomainErrorCodes.CurrencyMismatch,
                $"Can't combine {Currency} with {other.Currency}.");
        }
    }
}
