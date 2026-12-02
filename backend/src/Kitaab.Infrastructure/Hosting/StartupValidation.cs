using System.Reflection;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace Kitaab.Infrastructure.Hosting;

/// <summary>Settings are validated when the host starts, so a missing value stops the process (PLAN §3.3).</summary>
public static class StartupValidation
{
    /// <summary>
    /// True while the build generates contracts/openapi.json. The generator starts the app without any
    /// deployment settings; this check is the documented way to detect it.
    /// </summary>
    public static bool IsGeneratingOpenApiDocument { get; } =
        Assembly.GetEntryAssembly()?.GetName().Name == "GetDocument.Insider";

    public static OptionsBuilder<TOptions> ValidateWhenStarting<TOptions>(this OptionsBuilder<TOptions> options)
        where TOptions : class
    {
        ArgumentNullException.ThrowIfNull(options);
        return IsGeneratingOpenApiDocument ? options : options.ValidateOnStart();
    }
}
