using System.Globalization;
using Kitaab.Domain.SharedKernel.Monetary;

namespace Kitaab.UnitTests.TestVectors;

[VectorSuite(Suite)]
public sealed class MoneyRoundingVectorTests
{
    private const string Suite = "money.rounding";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var value = decimal.Parse(
            vector.Text("value"),
            NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint,
            CultureInfo.InvariantCulture);

        Vectors.Verify(vector, () => new { value = MoneyRounding.RoundHalfAwayFromZero(value) });
    }
}

[VectorSuite(Suite)]
public sealed class MoneyConversionVectorTests
{
    private const string Suite = "money.conversion";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () =>
        {
            var amount = Money.Of(vector.Int64Of("amountMinor"), vector.Text("from"));
            var result = CurrencyConversion.Convert(amount, vector.Text("to"), ExchangeRate.Parse(vector.Text("rate")));
            return new { amountMinor = result.AmountMinor };
        });
    }
}

[VectorSuite(Suite)]
public sealed class MoneyAllocationVectorTests
{
    private const string Suite = "money.allocation";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var weights = vector.Input.GetProperty("weights").EnumerateArray().Select(w => w.GetInt64()).ToArray();
        Vectors.Verify(vector, () =>
        {
            var parts = MoneyAllocation.Allocate(Money.Of(vector.Int64Of("totalMinor"), "PKR"), weights);
            return new { parts = parts.Select(p => p.AmountMinor).ToArray() };
        });
    }
}

[VectorSuite(Suite)]
public sealed class MoneyLimitsVectorTests
{
    private const string Suite = "money.limits";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var input = vector.Input;

        static Money Read(System.Text.Json.JsonElement m) =>
            Money.Of(m.GetProperty("amountMinor").GetInt64(), m.GetProperty("currency").GetString()!);

        Vectors.Verify(vector, () =>
        {
            var result = vector.Text("op") switch
            {
                "create" => Money.Of(vector.Int64Of("amountMinor"), vector.Text("currency")),
                "add" => Read(input.GetProperty("a")).Add(Read(input.GetProperty("b"))),
                "subtract" => Read(input.GetProperty("a")).Subtract(Read(input.GetProperty("b"))),
                "multiply" => Read(input.GetProperty("a")).Multiply(vector.Int32Of("factor")),
                var op => throw new InvalidOperationException("Unknown op " + op),
            };
            return new { amountMinor = result.AmountMinor, currency = result.Currency };
        });
    }
}
