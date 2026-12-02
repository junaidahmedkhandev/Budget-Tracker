using System.Numerics;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>
/// Conversion between currencies (PLAN §6.2):
/// to = roundHalfAwayFromZero(from × rate × 10^(exponent_to − exponent_from)), computed exactly.
/// </summary>
public static class CurrencyConversion
{
    public static Money Convert(Money amount, string toCurrency, ExchangeRate rate)
    {
        ArgumentNullException.ThrowIfNull(amount);
        ArgumentNullException.ThrowIfNull(rate);

        var from = Currencies.Get(amount.Currency);
        var to = Currencies.Get(toCurrency);

        var numerator = amount.AmountMinor * rate.ScaledValue;
        var denominator = BigInteger.Pow(10, rate.DecimalPlaces);
        var exponentShift = to.Exponent - from.Exponent;
        if (exponentShift >= 0)
        {
            numerator *= BigInteger.Pow(10, exponentShift);
        }
        else
        {
            denominator *= BigInteger.Pow(10, -exponentShift);
        }

        var result = MoneyRounding.RoundHalfAwayFromZero(numerator, denominator);
        if (result > Money.MaxAmountMinor || result < -Money.MaxAmountMinor)
        {
            throw Money.OutOfRange();
        }

        return Money.Of((long)result, to.Code);
    }
}
