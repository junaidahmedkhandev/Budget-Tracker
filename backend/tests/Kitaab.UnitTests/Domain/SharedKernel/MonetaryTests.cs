using Kitaab.Domain.SharedKernel.Errors;
using Kitaab.Domain.SharedKernel.Monetary;

namespace Kitaab.UnitTests.Domain.SharedKernel;

/// <summary>Behavior the shared vectors don't reach. The rules themselves are pinned by the vectors.</summary>
public sealed class MonetaryTests
{
    [Fact]
    public void The_currency_table_is_loaded_from_the_contracts_file()
    {
        Currencies.All.Count.ShouldBe(155);
        Currencies.All.Select(c => c.Code).ShouldBeInOrder(SortDirection.Ascending, StringComparer.Ordinal);
        Currencies.All.ShouldAllBe(c => c.Code.Length == 3 && c.Exponent >= 0 && c.Exponent <= 4 && c.Symbol.Length > 0);
        Currencies.Get("PKR").ShouldBe(new CurrencyInfo("PKR", 2, "Rs", "Pakistani Rupee"));
    }

    [Fact]
    public void An_unknown_or_missing_code_is_not_found()
    {
        Currencies.TryGet(null, out var missing).ShouldBeFalse();
        missing.ShouldBeNull();
        Should.Throw<DomainRuleException>(() => Currencies.Get("ZZZ")).Code.ShouldBe(DomainErrorCodes.UnknownCurrency);
    }

    [Fact]
    public void Money_is_a_value()
    {
        Money.Of(125000, "PKR").ShouldBe(Money.Of(125000, "PKR"));
        Money.Of(125000, "PKR").ShouldNotBe(Money.Of(125000, "USD"));
        Money.Zero("PKR").AmountMinor.ShouldBe(0);
        Money.Of(-250, "PKR").Negate().ShouldBe(Money.Of(250, "PKR"));
        Money.Of(-250, "PKR").ToString().ShouldBe("-250 PKR");
    }

    [Fact]
    public void Allocation_returns_money_in_the_total_currency()
    {
        var parts = MoneyAllocation.Allocate(Money.Of(1000, "USD"), [1, 1]);

        parts.ShouldBe([Money.Of(500, "USD"), Money.Of(500, "USD")]);
    }

    [Fact]
    public void The_identity_rate_keeps_its_text()
    {
        ExchangeRate.Identity.Text.ShouldBe("1");
        ExchangeRate.Parse("278.45").ToString().ShouldBe("278.45");
        CurrencyConversion.Convert(Money.Of(12345, "PKR"), "PKR", ExchangeRate.Identity).ShouldBe(Money.Of(12345, "PKR"));
    }
}
