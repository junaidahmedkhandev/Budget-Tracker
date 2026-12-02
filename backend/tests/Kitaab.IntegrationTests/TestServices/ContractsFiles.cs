using System.Text.Json;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>Reference data from contracts/, the source of truth that the database is seeded from.</summary>
internal static class ContractsFiles
{
    /// <summary>contracts/reference/currencies.json as "CODE|exponent|symbol|name" rows, in ordinal order.</summary>
    public static IReadOnlyList<string> CurrencyRows()
    {
        using var file = JsonDocument.Parse(File.ReadAllText(RepositoryPaths.Get("contracts", "reference", "currencies.json")));
        return file.RootElement.GetProperty("currencies").EnumerateArray()
            .Select(c => $"{c.GetProperty("code").GetString()}|{c.GetProperty("exponent").GetInt32()}|{c.GetProperty("symbol").GetString()}|{c.GetProperty("name").GetString()}")
            .Order(StringComparer.Ordinal)
            .ToList();
    }
}
