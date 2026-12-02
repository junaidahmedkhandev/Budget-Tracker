using System.Reflection;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Kitaab.UnitTests.TestVectors;

/// <summary>The catalog test (PLAN §17.2): files, catalog and C# runners must agree.</summary>
public sealed partial class CatalogTests
{
    private static readonly string[] NonSuiteFiles = ["catalog.json", "schema.json"];
    private static readonly string[] SuiteKeys = ["cases", "description", "suite", "version"];
    private static readonly string[] CaseKeys = ["expected", "input", "name"];

    [Fact]
    public void Every_suite_file_is_in_the_catalog_and_every_entry_has_its_file()
    {
        var onDisk = Directory.EnumerateFiles(Vectors.Root, "*.json", SearchOption.AllDirectories)
            .Select(f => Path.GetRelativePath(Vectors.Root, f).Replace('\\', '/'))
            .Where(f => !NonSuiteFiles.Contains(f))
            .Order(StringComparer.Ordinal)
            .ToArray();

        var inCatalog = Catalog().Select(e => e.File).Order(StringComparer.Ordinal).ToArray();

        inCatalog.ShouldBe(onDisk);
    }

    [Fact]
    public void Every_catalog_entry_names_its_file_and_suite_consistently()
    {
        foreach (var entry in Catalog())
        {
            entry.File.ShouldBe(entry.Suite.Replace('.', '/') + ".json");
            using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(Vectors.Root, entry.File)));
            document.RootElement.GetProperty("suite").GetString().ShouldBe(entry.Suite);
        }
    }

    /// <summary>Enforces the rules written down in schema.json, without a schema library.</summary>
    [Fact]
    public void Every_suite_follows_the_schema_and_has_unique_case_names()
    {
        foreach (var entry in Catalog())
        {
            using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(Vectors.Root, entry.File)));
            var root = document.RootElement;
            var where = entry.File;

            Keys(root).ShouldBe(SuiteKeys, where);
            SuiteName().IsMatch(root.GetProperty("suite").GetString()!).ShouldBeTrue(where);
            root.GetProperty("version").GetInt32().ShouldBeGreaterThanOrEqualTo(1, where);
            root.GetProperty("description").GetString().ShouldNotBeNullOrWhiteSpace(where);

            var cases = root.GetProperty("cases").EnumerateArray().ToArray();
            cases.ShouldNotBeEmpty(where);
            foreach (var item in cases)
            {
                var name = item.GetProperty("name").GetString();
                var caseWhere = $"{where} / {name}";
                Keys(item).ShouldBe(CaseKeys, caseWhere);
                name.ShouldNotBeNullOrEmpty(caseWhere);
                item.GetProperty("input").ValueKind.ShouldBe(JsonValueKind.Object, caseWhere);

                var expected = item.GetProperty("expected");
                expected.ValueKind.ShouldBe(JsonValueKind.Object, caseWhere);
                Keys(expected).ShouldNotBeEmpty(caseWhere);
                if (expected.TryGetProperty("error", out var error))
                {
                    Keys(expected).ShouldBe(["error"], caseWhere);
                    ErrorCode().IsMatch(error.GetString()!).ShouldBeTrue(caseWhere);
                }
            }

            var names = cases.Select(c => c.GetProperty("name").GetString()).ToArray();
            names.Distinct(StringComparer.Ordinal).Count().ShouldBe(names.Length, $"{where} has duplicate case names");
        }
    }

    [Fact]
    public void Every_suite_marked_for_csharp_has_exactly_one_runner_and_no_runner_is_unmarked()
    {
        var runners = typeof(CatalogTests).Assembly.GetTypes()
            .Select(t => t.GetCustomAttribute<VectorSuiteAttribute>()?.Suite)
            .OfType<string>()
            .Order(StringComparer.Ordinal)
            .ToArray();

        var marked = Catalog()
            .Where(e => e.Stacks.Contains("csharp"))
            .Select(e => e.Suite)
            .Order(StringComparer.Ordinal)
            .ToArray();

        runners.ShouldBe(marked);
    }

    private static List<CatalogEntry> Catalog()
    {
        using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(Vectors.Root, "catalog.json")));
        return document.RootElement.GetProperty("suites").EnumerateArray()
            .Select(e => new CatalogEntry(
                e.GetProperty("suite").GetString()!,
                e.GetProperty("file").GetString()!,
                e.GetProperty("stacks").EnumerateArray().Select(s => s.GetString()!).ToArray()))
            .ToList();
    }

    private static string[] Keys(JsonElement element) =>
        element.EnumerateObject().Select(p => p.Name).Order(StringComparer.Ordinal).ToArray();

    [GeneratedRegex("^[a-z][a-z0-9_]*[.][a-z][a-z0-9_]*$")]
    private static partial Regex SuiteName();

    [GeneratedRegex("^[a-z][a-z0-9_]*$")]
    private static partial Regex ErrorCode();

    private sealed record CatalogEntry(string Suite, string File, string[] Stacks);
}
