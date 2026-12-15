using System.Globalization;
using System.Text.Json;
using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.TestVectors;

[VectorSuite(Suite)]
public sealed class PasswordPolicyVectorTests
{
    private const string Suite = "auth.password_policy";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () => new
        {
            normalizedLength = PasswordPolicy.CodePointLength(PasswordPolicy.Validate(vector.Text("password"))),
        });
    }
}

/// <summary>
/// The app cleans the platform's device name (Dart runs the cleanup); the server must then accept every
/// cleaned name, so each non-null expected name passes the server's rule.
/// </summary>
[VectorSuite(Suite)]
public sealed class DeviceNameVectorTests
{
    private const string Suite = "auth.device_name";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var expected = vector.Expected.GetProperty("name");
        if (expected.ValueKind == JsonValueKind.Null)
        {
            return;
        }

        var cleaned = expected.GetString()!;
        DeviceNames.IsValid(cleaned).ShouldBeTrue($"{Suite} / {name}");
        cleaned.Trim().ShouldBe(cleaned, $"{Suite} / {name}");
    }
}

/// <summary>
/// The categories the cleanup removes, listed from .NET's own data, so the app's table (the Dart runner)
/// and the server's rule can't drift apart (2C plan, R6).
/// </summary>
[VectorSuite(Suite)]
public sealed class DeviceNameCharsVectorTests
{
    private const string Suite = "auth.device_name_chars";

    private static readonly Dictionary<string, UnicodeCategory> Categories = new(StringComparer.Ordinal)
    {
        ["Cc"] = UnicodeCategory.Control,
        ["Cf"] = UnicodeCategory.Format,
        ["Zl"] = UnicodeCategory.LineSeparator,
        ["Zp"] = UnicodeCategory.ParagraphSeparator,
    };

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        var category = Categories[vector.Text("category")];
        DeviceNames.IsRefused(category).ShouldBeTrue();
        Vectors.Verify(vector, () => new { ranges = RangesOf(category) });
    }

    private static List<int[]> RangesOf(UnicodeCategory category)
    {
        var ranges = new List<int[]>();
        for (var codePoint = 0; codePoint <= 0x10FFFF; codePoint++)
        {
            if (codePoint is >= 0xD800 and <= 0xDFFF || CharUnicodeInfo.GetUnicodeCategory(codePoint) != category)
            {
                continue;
            }

            if (ranges.Count > 0 && ranges[^1][1] == codePoint - 1)
            {
                ranges[^1][1] = codePoint;
            }
            else
            {
                ranges.Add([codePoint, codePoint]);
            }
        }

        return ranges;
    }
}
