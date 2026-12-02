using System.Collections.Concurrent;
using System.Text.Json;
using System.Text.Json.Nodes;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.TestVectors;

/// <summary>Marks a test class as the C# runner for one shared test-vector suite.</summary>
[AttributeUsage(AttributeTargets.Class)]
public sealed class VectorSuiteAttribute(string suite) : Attribute
{
    public string Suite { get; } = suite;
}

/// <summary>One case of a suite in contracts/test-vectors.</summary>
public sealed record VectorCase(string Suite, string Name, JsonElement Input, JsonElement Expected)
{
    public string Text(string property) => Input.GetProperty(property).GetString()!;

    public long Int64Of(string property) => Input.GetProperty(property).GetInt64();

    public int Int32Of(string property) => Input.GetProperty(property).GetInt32();
}

/// <summary>Reads the shared test vectors from the repository (PLAN §17.2).</summary>
public static class Vectors
{
    private static readonly Lazy<string> LazyRoot = new(FindRoot);
    private static readonly ConcurrentDictionary<string, IReadOnlyDictionary<string, VectorCase>> Suites = new();
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    /// <summary>The contracts/test-vectors folder.</summary>
    public static string Root => LazyRoot.Value;

    public static TheoryData<string> CaseNames(string suite)
    {
        var data = new TheoryData<string>();
        foreach (var name in Load(suite).Keys)
        {
            data.Add(name);
        }

        return data;
    }

    public static VectorCase Get(string suite, string name) => Load(suite)[name];

    public static string FileOf(string suite) => Path.Combine(Root, suite.Replace('.', Path.DirectorySeparatorChar) + ".json");

    /// <summary>
    /// Runs <paramref name="act"/> and compares its result, serialized as camelCase JSON, with the
    /// case's expected object; or checks the DomainRuleException code when an error is expected.
    /// </summary>
    public static void Verify(VectorCase vector, Func<object> act)
    {
        ArgumentNullException.ThrowIfNull(vector);
        ArgumentNullException.ThrowIfNull(act);

        if (vector.Expected.TryGetProperty("error", out var error))
        {
            var exception = Should.Throw<DomainRuleException>(() => act(), $"{vector.Suite} / {vector.Name}");
            exception.Code.ShouldBe(error.GetString(), $"{vector.Suite} / {vector.Name}");
            return;
        }

        var actual = JsonSerializer.SerializeToNode(act(), Json);
        var expected = JsonNode.Parse(vector.Expected.GetRawText());
        JsonNode.DeepEquals(actual, expected).ShouldBeTrue(
            $"{vector.Suite} / {vector.Name}: expected {expected?.ToJsonString()} but got {actual?.ToJsonString()}");
    }

    private static IReadOnlyDictionary<string, VectorCase> Load(string suite) => Suites.GetOrAdd(suite, Read);

    private static Dictionary<string, VectorCase> Read(string suite)
    {
        using var document = JsonDocument.Parse(File.ReadAllText(FileOf(suite)));
        var cases = new Dictionary<string, VectorCase>(StringComparer.Ordinal);
        foreach (var item in document.RootElement.GetProperty("cases").EnumerateArray())
        {
            var name = item.GetProperty("name").GetString()!;
            cases.Add(name, new VectorCase(suite, name, item.GetProperty("input").Clone(), item.GetProperty("expected").Clone()));
        }

        return cases;
    }

    private static string FindRoot()
    {
        for (var directory = new DirectoryInfo(AppContext.BaseDirectory); directory is not null; directory = directory.Parent)
        {
            var candidate = Path.Combine(directory.FullName, "contracts", "test-vectors");
            if (File.Exists(Path.Combine(candidate, "catalog.json")))
            {
                return candidate;
            }
        }

        throw new InvalidOperationException("contracts/test-vectors was not found above " + AppContext.BaseDirectory);
    }
}
