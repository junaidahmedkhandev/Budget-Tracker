using System.Text.RegularExpressions;

namespace Kitaab.ArchitectureTests;

/// <summary>
/// Conventions that are easiest to check in the source (PLAN §3.3, CLAUDE.md rules). Comments are
/// ignored, so documentation may mention the forbidden names.
/// </summary>
public sealed partial class SourceRuleTests
{
    private static readonly string SourceRoot = FindSourceRoot();

    [Fact]
    public void Nothing_reads_the_system_clock_outside_the_time_adapters() =>
        Violations(SystemClock(), file => !Normalize(file).Contains("/Kitaab.Infrastructure/Time/", StringComparison.Ordinal))
            .ShouldBeEmpty("Inject TimeProvider instead (SPEC §8.2).");

    [Fact]
    public void Domain_and_application_never_use_floating_point() =>
        Violations(FloatingPoint(), file => Normalize(file).Contains("/Kitaab.Domain/", StringComparison.Ordinal)
                                            || Normalize(file).Contains("/Kitaab.Application/", StringComparison.Ordinal))
            .ShouldBeEmpty("Money is integer minor units; rates are decimal (SPEC §8.1).");

    [Fact]
    public void New_ids_are_uuid_v7() =>
        Violations(GuidV4(), _ => true).ShouldBeEmpty("Use Guid.CreateVersion7() (PLAN §6.12).");

    [Fact]
    public void Query_filters_are_bypassed_only_in_the_admin_module_with_a_comment()
    {
        foreach (var file in SourceFiles())
        {
            var lines = File.ReadAllLines(file);
            for (var i = 0; i < lines.Length; i++)
            {
                if (!lines[i].Contains("IgnoreQueryFilters", StringComparison.Ordinal) || IsComment(lines[i]))
                {
                    continue;
                }

                var where = $"{Path.GetRelativePath(SourceRoot, file)}:{i + 1}";
                Normalize(file).ShouldContain("/Admin/", Case.Sensitive, $"{where}: only the Admin module may bypass membership filters");
                var explained = lines[i].Contains("//", StringComparison.Ordinal) || (i > 0 && IsComment(lines[i - 1]));
                explained.ShouldBeTrue($"{where}: explain the bypass in a comment");
            }
        }
    }

    private static List<string> Violations(Regex pattern, Func<string, bool> applies) =>
        (from file in SourceFiles()
         where applies(file)
         let lines = File.ReadAllLines(file)
         from index in Enumerable.Range(0, lines.Length)
         let code = StripComment(lines[index])
         where pattern.IsMatch(code)
         select $"{Path.GetRelativePath(SourceRoot, file)}:{index + 1}: {lines[index].Trim()}").ToList();

    private static IEnumerable<string> SourceFiles() =>
        Directory.EnumerateFiles(SourceRoot, "*.cs", SearchOption.AllDirectories)
            .Where(f => !Normalize(f).Contains("/obj/", StringComparison.Ordinal)
                        && !Normalize(f).Contains("/bin/", StringComparison.Ordinal)
                        && !Normalize(f).Contains("/Migrations/", StringComparison.Ordinal));

    private static bool IsComment(string line)
    {
        var trimmed = line.TrimStart();
        return trimmed.StartsWith("//", StringComparison.Ordinal) || trimmed.StartsWith('*') || trimmed.StartsWith("/*", StringComparison.Ordinal);
    }

    private static string StripComment(string line)
    {
        if (IsComment(line))
        {
            return string.Empty;
        }

        var comment = line.IndexOf("//", StringComparison.Ordinal);
        return comment < 0 ? line : line[..comment];
    }

    private static string Normalize(string path) => path.Replace('\\', '/');

    private static string FindSourceRoot()
    {
        for (var directory = new DirectoryInfo(AppContext.BaseDirectory); directory is not null; directory = directory.Parent)
        {
            if (File.Exists(Path.Combine(directory.FullName, "Kitaab.slnx")))
            {
                return Path.Combine(directory.FullName, "src");
            }
        }

        throw new InvalidOperationException("backend/Kitaab.slnx was not found above " + AppContext.BaseDirectory);
    }

    [GeneratedRegex(@"\b(DateTime|DateTimeOffset)\.(Now|UtcNow|Today)\b")]
    private static partial Regex SystemClock();

    [GeneratedRegex(@"\b(double|float|Double|Single)\b")]
    private static partial Regex FloatingPoint();

    [GeneratedRegex(@"\bGuid\.NewGuid\s*\(")]
    private static partial Regex GuidV4();
}
