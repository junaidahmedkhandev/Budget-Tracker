using System.Numerics;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>
/// The one rounding rule (PLAN §6.2): round half away from zero, applied once, at the end of a
/// calculation.
/// </summary>
public static class MoneyRounding
{
    /// <summary>Rounds a decimal to whole minor units; the result must fit in ±(2^53 − 1).</summary>
    public static long RoundHalfAwayFromZero(decimal value)
    {
        var rounded = decimal.Round(value, 0, MidpointRounding.AwayFromZero);
        if (rounded > Money.MaxAmountMinor || rounded < -Money.MaxAmountMinor)
        {
            throw Money.OutOfRange();
        }

        return (long)rounded;
    }

    /// <summary>Exact rounding of numerator / denominator (denominator &gt; 0), half away from zero.</summary>
    internal static BigInteger RoundHalfAwayFromZero(BigInteger numerator, BigInteger denominator)
    {
        var quotient = BigInteger.DivRem(BigInteger.Abs(numerator), denominator, out var remainder);
        if (remainder * 2 >= denominator)
        {
            quotient += 1;
        }

        return numerator.Sign < 0 ? -quotient : quotient;
    }
}
