using System.Collections.Frozen;
using System.Diagnostics.CodeAnalysis;
using System.Text.Json;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.SharedKernel.Monetary;

/// <summary>An ISO 4217 currency: code, minor-unit exponent, default display symbol and English name.</summary>
public sealed record CurrencyInfo(string Code, int Exponent, string Symbol, string Name);

/// <summary>
/// The currency table (PLAN §6.2). Its source of truth is contracts/reference/currencies.json, embedded
/// into this assembly at build time.
/// </summary>
public static class Currencies
{
    private const string ResourceName = "Kitaab.Domain.currencies.json";

    private static readonly IReadOnlyList<CurrencyInfo> AllCurrencies = Load();

    private static readonly FrozenDictionary<string, CurrencyInfo> ByCode =
        AllCurrencies.ToFrozenDictionary(c => c.Code, StringComparer.Ordinal);

    /// <summary>Every currency, ordered by code.</summary>
    public static IReadOnlyList<CurrencyInfo> All => AllCurrencies;

    /// <summary>Finds a currency by its exact, uppercase ISO code.</summary>
    public static bool TryGet(string? code, [NotNullWhen(true)] out CurrencyInfo? currency)
    {
        if (code is null)
        {
            currency = null;
            return false;
        }

        return ByCode.TryGetValue(code, out currency);
    }

    /// <summary>Finds a currency by its exact, uppercase ISO code, or throws <c>unknown_currency</c>.</summary>
    public static CurrencyInfo Get(string? code) =>
        TryGet(code, out var currency)
            ? currency
            : throw new DomainRuleException(DomainErrorCodes.UnknownCurrency, $"Unknown currency code '{code}'.");

    private static List<CurrencyInfo> Load()
    {
        using var stream = typeof(Currencies).Assembly.GetManifestResourceStream(ResourceName)
            ?? throw new InvalidOperationException($"Embedded resource '{ResourceName}' is missing.");
        using var document = JsonDocument.Parse(stream);

        var list = new List<CurrencyInfo>();
        foreach (var item in document.RootElement.GetProperty("currencies").EnumerateArray())
        {
            list.Add(new CurrencyInfo(
                item.GetProperty("code").GetString()!,
                item.GetProperty("exponent").GetInt32(),
                item.GetProperty("symbol").GetString()!,
                item.GetProperty("name").GetString()!));
        }

        return list;
    }
}
