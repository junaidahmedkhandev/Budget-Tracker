using System.Text.RegularExpressions;
using ArchUnitNET.Loader;
using ArchUnitNET.xUnitV3;
using Kitaab.Application.Abstractions;
using Kitaab.Domain.SharedKernel.Monetary;
using static ArchUnitNET.Fluent.ArchRuleDefinition;
using Architecture = ArchUnitNET.Domain.Architecture;
using Assembly = System.Reflection.Assembly;

namespace Kitaab.ArchitectureTests;

/// <summary>Layer and module rules (PLAN §3.3).</summary>
public sealed partial class LayerTests
{
    private static readonly Assembly Domain = typeof(Money).Assembly;
    private static readonly Assembly Application = typeof(IQueryHandler<,>).Assembly;
    private static readonly Assembly Infrastructure = typeof(Infrastructure.DependencyInjection).Assembly;
    private static readonly Assembly Api = typeof(Program).Assembly;

    private static readonly Architecture Architecture =
        new ArchLoader().LoadAssemblies(Domain, Application, Infrastructure, Api).Build();

    [Fact]
    public void Domain_references_only_the_base_class_library() =>
        References(Domain).ShouldAllBe(name => IsBaseLibrary(name));

    [Fact]
    public void Application_references_only_the_domain_and_the_base_class_library() =>
        References(Application).ShouldAllBe(name => IsBaseLibrary(name) || name == "Kitaab.Domain");

    [Fact]
    public void Infrastructure_does_not_reference_the_api() =>
        References(Infrastructure).ShouldNotContain("Kitaab.Api");

    [Fact]
    public void Domain_types_do_not_depend_on_outer_layers() =>
        Types().That().ResideInAssembly(Domain)
            .Should().NotDependOnAny(Types().That().ResideInAssembly(Application, Infrastructure, Api))
            .Check(Architecture);

    [Fact]
    public void Application_types_do_not_depend_on_infrastructure_or_the_api() =>
        Types().That().ResideInAssembly(Application)
            .Should().NotDependOnAny(Types().That().ResideInAssembly(Infrastructure, Api))
            .Check(Architecture);

    /// <summary>
    /// A module uses another module only through its Contracts namespace. Rules are generated for the
    /// modules that exist, so they switch on as modules are added.
    /// </summary>
    [Fact]
    public void Modules_use_each_other_only_through_contracts()
    {
        var modulesByLayer = Architecture.Types
            .Select(t => ModuleNamespace().Match(t.Namespace.FullName))
            .Where(m => m.Success)
            .GroupBy(m => m.Groups["layer"].Value, m => m.Groups["module"].Value)
            .ToDictionary(g => g.Key, g => g.Distinct(StringComparer.Ordinal).ToArray(), StringComparer.Ordinal);

        foreach (var (layer, modules) in modulesByLayer)
        {
            foreach (var module in modules)
            {
                foreach (var other in modules.Where(m => m != module))
                {
                    var ownTypes = Types().That().ResideInNamespaceMatching($@"^Kitaab\.{layer}\.{module}(\..*)?$");
                    var otherInternals = Types().That()
                        .ResideInNamespaceMatching($@"^Kitaab\.{layer}\.{other}(\..*)?$")
                        .And().DoNotResideInNamespaceMatching($@"^Kitaab\.{layer}\.{other}\.Contracts(\..*)?$");

                    ownTypes.Should().NotDependOnAny(otherInternals)
                        .Because($"{module} may use {other} only through Kitaab.{layer}.{other}.Contracts")
                        .Check(Architecture);
                }
            }
        }
    }

    private static string[] References(Assembly assembly) =>
        assembly.GetReferencedAssemblies().Select(a => a.Name!).ToArray();

    private static bool IsBaseLibrary(string name) =>
        name.StartsWith("System", StringComparison.Ordinal) || name is "netstandard" or "mscorlib";

    [GeneratedRegex(@"^Kitaab\.(?<layer>Domain|Application|Infrastructure|Api)\.(?<module>Identity|Books|Ledger|Sync|Attachments|Notifications|Entitlements|Admin)(\.|$)")]
    private static partial Regex ModuleNamespace();
}
