using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>
/// Largest-remainder allocation (PLAN §6.2), which replaces division. The parts always sum to the total.
/// </summary>
public static class MoneyAllocation
{
    /// <summary>
    /// Splits <paramref name="total"/> by non-negative 32-bit integer weights with a positive sum.
    /// Leftover minor units go to the largest remainders; ties go to the lower index.
    /// </summary>
    public static IReadOnlyList<Money> Allocate(Money total, IReadOnlyList<long> weights)
    {
        ArgumentNullException.ThrowIfNull(total);
        ArgumentNullException.ThrowIfNull(weights);

        if (weights.Count == 0)
        {
            throw InvalidWeights("At least one weight is needed.");
        }

        long weightSum = 0;
        foreach (var weight in weights)
        {
            if (weight is < 0 or > int.MaxValue)
            {
                throw InvalidWeights("Weights must be integers from 0 to 2^31 − 1.");
            }

            weightSum += weight;
        }

        if (weightSum == 0)
        {
            throw InvalidWeights("The weights must not all be zero.");
        }

        var magnitude = Math.Abs(total.AmountMinor);
        var parts = new long[weights.Count];
        var remainders = new long[weights.Count];
        long allocated = 0;
        for (var i = 0; i < weights.Count; i++)
        {
            var product = (Int128)magnitude * weights[i];
            parts[i] = (long)(product / weightSum);
            remainders[i] = (long)(product % weightSum);
            allocated += parts[i];
        }

        var order = Enumerable.Range(0, weights.Count)
            .OrderByDescending(i => remainders[i])
            .ThenBy(i => i)
            .ToArray();
        for (var k = 0; k < magnitude - allocated; k++)
        {
            parts[order[k]]++;
        }

        var sign = total.AmountMinor < 0 ? -1 : 1;
        return parts.Select(p => Money.Of(sign * p, total.Currency)).ToArray();
    }

    private static DomainRuleException InvalidWeights(string message) =>
        new(DomainErrorCodes.InvalidWeights, message);
}
