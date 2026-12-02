using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Configuration;

namespace Kitaab.IntegrationTests.Api;

/// <summary>The API on an in-memory server, in the Development environment, with optional setting overrides.</summary>
public sealed class ApiFactory : WebApplicationFactory<Program>
{
    public const string BaseUrl = "http://localhost:5080";

    private readonly IReadOnlyDictionary<string, string?>? _settings;

    public ApiFactory()
    {
    }

    private ApiFactory(IReadOnlyDictionary<string, string?> settings)
    {
        _settings = settings;
    }

    /// <summary>A factory whose settings override appsettings (for misconfiguration tests).</summary>
    public static ApiFactory WithSettings(IReadOnlyDictionary<string, string?> settings) => new(settings);

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);

        builder.UseEnvironment("Development");
        if (_settings is not null)
        {
            builder.ConfigureAppConfiguration((_, configuration) => configuration.AddInMemoryCollection(_settings));
        }
    }
}
