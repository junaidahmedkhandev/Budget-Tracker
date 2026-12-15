using System.Xml.Linq;
using Hangfire;
using Hangfire.Common;
using Hangfire.States;
using Kitaab.Api.Admin.Cli;
using Microsoft.AspNetCore.DataProtection.KeyManagement;
using Microsoft.AspNetCore.DataProtection.Repositories;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace Kitaab.IntegrationTests.Api;

/// <summary>
/// The API on an in-memory server, in the Development environment. Database and object-storage settings
/// are placeholders: tests that use this factory don't touch either (the Testcontainers tests replace
/// them). Secrets are generated once per test run (<see cref="TestSecrets"/>), never committed; the
/// Hangfire server is off, and so is the breach check (its tests use a fake HIBP).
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
        ["Jwt:ActiveKid"] = TestSecrets.Kid,
        ["Jwt:SigningKeys:0:Kid"] = TestSecrets.Kid,
        ["Jwt:SigningKeys:0:PrivateKeyPem"] = TestSecrets.SigningKeyPem,
        ["Identity:EmailHashKey"] = TestSecrets.EmailHashKey,
        ["DataProtection:CertificatePfx"] = TestSecrets.DataProtection.PfxBase64,
        ["DataProtection:CertificatePassword"] = TestSecrets.DataProtection.Password,
        ["Jobs:RunServer"] = "false",
        ["Hibp:Enabled"] = "false",
    };

    private readonly IReadOnlyDictionary<string, string?> _settings;
    private readonly Action<IServiceCollection>? _services;
    private readonly Action<IWebHostBuilder>? _webHost;
    private readonly bool _keysInDatabase;

    public ApiFactory()
        : this(new Dictionary<string, string?>(), null, null, keysInDatabase: false)
    {
    }

    private ApiFactory(
        IReadOnlyDictionary<string, string?> settings,
        Action<IServiceCollection>? services,
        Action<IWebHostBuilder>? webHost,
        bool keysInDatabase)
    {
        _settings = settings;
        _services = services;
        _webHost = webHost;
        _keysInDatabase = keysInDatabase;
    }

    /// <summary>A factory whose settings override appsettings (for misconfiguration tests).</summary>
    public static ApiFactory WithSettings(IReadOnlyDictionary<string, string?> settings) => new(settings, null, null, keysInDatabase: false);

    /// <summary>
    /// A factory with some services replaced, for example the remote-config store, and optionally more web
    /// host setup, for example Sentry with a capturing transport.
    /// </summary>
    public static ApiFactory WithServices(Action<IServiceCollection> services, Action<IWebHostBuilder>? webHost = null) =>
        new(new Dictionary<string, string?>(), services, webHost, keysInDatabase: false);

    /// <summary>
    /// The API on real services (a migrated database): the Data Protection keys go to the database as in
    /// production, encrypted with the test certificate.
    /// </summary>
    public static ApiFactory OnRealServices(
        IReadOnlyDictionary<string, string?> settings,
        Action<IServiceCollection>? services = null,
        Action<IWebHostBuilder>? webHost = null) =>
        new(settings, services, webHost, keysInDatabase: true);

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);

        builder.UseEnvironment("Development");

        // Host settings are visible while Program registers services (some registrations read them then);
        // the app configuration below keeps them winning over appsettings and user secrets afterwards.
        foreach (var (key, value) in PlaceholderSettings.Concat(_settings))
        {
            builder.UseSetting(key, value);
        }

        builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(PlaceholderSettings).AddInMemoryCollection(_settings));
        builder.ConfigureTestServices(services =>
        {
            if (!_keysInDatabase)
            {
                // No database here: keep the Data Protection keys in memory.
                services.Configure<KeyManagementOptions>(options => options.XmlRepository = new InMemoryXmlRepository());

                // Nor any job storage: the real client builds it on first use, inside the first request that needs
                // an outbox, and retries a missing database for 31 s or more before that request goes on.
                services.Replace(ServiceDescriptor.Singleton<IBackgroundJobClient, NoJobClient>());
            }

            _services?.Invoke(services);
        });

        _webHost?.Invoke(builder);
    }

    /// <summary>For a host without a database: no test there may enqueue a job.</summary>
    private sealed class NoJobClient : IBackgroundJobClient
    {
        public string Create(Job job, IState state) => throw new InvalidOperationException("This host has no job storage.");

        public bool ChangeState(string jobId, IState state, string expectedState) =>
            throw new InvalidOperationException("This host has no job storage.");
    }

    private sealed class InMemoryXmlRepository : IXmlRepository
    {
        private readonly List<XElement> _elements = [];
        private readonly Lock _gate = new();

        public IReadOnlyCollection<XElement> GetAllElements()
        {
            lock (_gate)
            {
                return [.. _elements.Select(e => new XElement(e))];
            }
        }

        public void StoreElement(XElement element, string friendlyName)
        {
            lock (_gate)
            {
                _elements.Add(new XElement(element));
            }
        }
    }
}

/// <summary>Secrets for the test run, made once in memory (PLAN §10.2: never committed).</summary>
public static class TestSecrets
{
    public const string Kid = "test-key";

    public static string SigningKeyPem { get; } = DevelopmentSecrets.CreateSigningKeyPem();

    public static string EmailHashKey { get; } = DevelopmentSecrets.CreateEmailHashKey();

    public static DevelopmentSecrets.Certificate DataProtection { get; } =
        DevelopmentSecrets.CreateDataProtectionCertificate(DateTimeOffset.UnixEpoch.AddYears(56));
}
