using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Kitaab.IntegrationTests.Api;

/// <summary>
/// The API on an in-memory server, in the Development environment. Database and object-storage settings
/// are placeholders: tests that use this factory don't touch either (the Testcontainers tests do).
/// </summary>
public sealed class ApiFactory : WebApplicationFactory<Program>
{
    public const string BaseUrl = "http://localhost:5080";

    private static readonly Dictionary<string, string?> PlaceholderSettings = new()
    {
        ["Database:ConnectionString"] = "Host=localhost;Database=kitaab_not_used",
        ["ObjectStorage:ServiceUrl"] = "http://localhost:8333",
        ["ObjectStorage:Region"] = "us-east-1",
        ["ObjectStorage:Bucket"] = "kitaab-not-used",
        ["ObjectStorage:AccessKeyId"] = "not-used",
        ["ObjectStorage:SecretAccessKey"] = "not-used",
    };

    private readonly IReadOnlyDictionary<string, string?> _settings;
    private readonly Action<IServiceCollection>? _services;
    private readonly Action<IWebHostBuilder>? _webHost;

    public ApiFactory()
        : this(new Dictionary<string, string?>(), null, null)
    {
    }

    private ApiFactory(
        IReadOnlyDictionary<string, string?> settings,
        Action<IServiceCollection>? services,
        Action<IWebHostBuilder>? webHost)
    {
        _settings = settings;
        _services = services;
        _webHost = webHost;
    }

    /// <summary>A factory whose settings override appsettings (for misconfiguration tests).</summary>
    public static ApiFactory WithSettings(IReadOnlyDictionary<string, string?> settings) => new(settings, null, null);

    /// <summary>
    /// A factory with some services replaced, for example the remote-config store, and optionally more web
    /// host setup, for example Sentry with a capturing transport.
    /// </summary>
    public static ApiFactory WithServices(Action<IServiceCollection> services, Action<IWebHostBuilder>? webHost = null) =>
        new(new Dictionary<string, string?>(), services, webHost);

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);

        builder.UseEnvironment("Development");
        builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(PlaceholderSettings).AddInMemoryCollection(_settings));
        if (_services is not null)
        {
            builder.ConfigureTestServices(_services);
        }

        _webHost?.Invoke(builder);
    }
}
