using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography.X509Certificates;
using Amazon.S3;
using Hangfire;
using Hangfire.PostgreSql;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Application.Entitlements;
using Kitaab.Application.Entitlements.Contracts;
using Kitaab.Application.Identity;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Infrastructure.Admin;
using Kitaab.Infrastructure.Email;
using Kitaab.Infrastructure.Entitlements;
using Kitaab.Infrastructure.Hosting;
using Kitaab.Infrastructure.Identity;
using Kitaab.Infrastructure.Jobs;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Storage;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;

namespace Kitaab.Infrastructure;

/// <summary>Settings section "Database".</summary>
public sealed class DatabaseOptions
{
    public const string Section = "Database";

    /// <summary>The Npgsql connection string. A secret outside local development.</summary>
    [Required]
    public string ConnectionString { get; set; } = string.Empty;
}

public static class DependencyInjection
{
    /// <summary>The health-check tag for /health/ready.</summary>
    public const string ReadyTag = "ready";

    /// <summary>The application name Data Protection isolates its keys by.</summary>
    public const string DataProtectionApplicationName = "kitaab";

    /// <summary>Registers infrastructure adapters. Time always comes from the injected TimeProvider (SPEC §8.2).</summary>
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration, IHostEnvironment environment)
    {
        ArgumentNullException.ThrowIfNull(configuration);
        ArgumentNullException.ThrowIfNull(environment);

        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<RemoteConfigCache>();
        services.AddHttpContextAccessor();

        services.AddOptions<DatabaseOptions>()
            .BindConfiguration(DatabaseOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddDbContext<KitaabDbContext>((provider, options) =>
            KitaabDbContext.Configure(options, provider.GetRequiredService<IOptions<DatabaseOptions>>().Value.ConnectionString));
        services.AddScoped<EfUnitOfWork>();
        services.AddScoped<IUnitOfWork>(provider => provider.GetRequiredService<EfUnitOfWork>());

        services.AddOptions<ObjectStorageOptions>()
            .BindConfiguration(ObjectStorageOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddSingleton<IAmazonS3>(provider =>
            ObjectStorageClient.Create(provider.GetRequiredService<IOptions<ObjectStorageOptions>>().Value));

        services.AddScoped<IRemoteConfigStore, EfRemoteConfigStore>();

        AddIdentity(services, configuration, environment);
        AddEmailAndJobs(services, configuration);

        services.AddHealthChecks()
            .AddDbContextCheck<KitaabDbContext>("database", tags: [ReadyTag])
            .AddCheck<ObjectStorageHealthCheck>("object-storage", tags: [ReadyTag]);

        return services;
    }

    private static void AddIdentity(IServiceCollection services, IConfiguration configuration, IHostEnvironment environment)
    {
        services.AddSingleton<KitaabMetrics>();

        services.AddOptions<IdentitySecurityOptions>()
            .BindConfiguration(IdentitySecurityOptions.Section)
            .ValidateDataAnnotations()
            .Validate(o => o.HasValidEmailHashKey(), "Identity:EmailHashKey must be base64 of at least 32 bytes.")
            .ValidateWhenStarting();
        services.AddOptions<JwtOptions>()
            .BindConfiguration(JwtOptions.Section)
            .ValidateDataAnnotations()
            .Validate(JwtKeyRing.IsValid, "Jwt:SigningKeys must hold P-256 private keys with unique Kids, and Jwt:ActiveKid must name one.")
            .ValidateWhenStarting();
        services.AddOptions<HibpOptions>()
            .BindConfiguration(HibpOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();

        services.AddSingleton<JwtKeyRing>();
        services.AddSingleton<IAccessTokenIssuer, JwtAccessTokenIssuer>();
        services.AddSingleton<IReauthTokens, JwtReauthTokens>();
        services.AddSingleton<PasswordHashing>();
        services.AddSingleton<IPasswordHashing>(provider => provider.GetRequiredService<PasswordHashing>());
        services.AddSingleton<IEmailHasher, EmailHasher>();
        services.AddSingleton<IEmailRateLimiter, EmailRateLimiter>();
        services.AddSingleton<IRefreshSuccessorProtector, RefreshSuccessorProtector>();
        services.AddSingleton<IEmailLinkTokens, EmailLinkTokens>();

        // No logging handlers at all: the default ones would log the request URI, which carries the hash prefix.
        services.AddHttpClient<IBreachedPasswords, HibpBreachedPasswords>(http =>
            {
                http.DefaultRequestHeaders.UserAgent.ParseAdd("Kitaab-API/1.0");
                http.Timeout = TimeSpan.FromSeconds(5);
            })
            .RemoveAllLoggers();

        // Google sign-in (PLAN §10.2). Like HIBP's client: no logging handlers, a short timeout.
        services.AddOptions<GoogleOptions>()
            .BindConfiguration(GoogleOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddHttpClient(GoogleSigningKeys.HttpClientName, http =>
            {
                http.DefaultRequestHeaders.UserAgent.ParseAdd("Kitaab-API/1.0");
                http.Timeout = TimeSpan.FromSeconds(5);
            })
            .RemoveAllLoggers();
        services.AddSingleton<GoogleSigningKeys>();
        services.AddSingleton<IGoogleIdTokenValidator, GoogleIdTokenValidator>();
        services.AddHostedService<GoogleSignInStartupCheck>();
        services.AddScoped<IExternalLoginStore, EfExternalLoginStore>();
        services.AddScoped<IUsedReauthTokens, EfUsedReauthTokens>();
        services.AddScoped<IEmailChangeStore, EfEmailChangeStore>();
        services.AddScoped<IAccountPurgeStore, EfAccountPurgeStore>();
        services.AddScoped<IRetentionStore, EfRetentionStore>();
        services.AddScoped<IAddressLocks, PostgresAddressLocks>();

        services.AddMemoryCache();
        services.AddScoped<EfEntitlementStore>();
        services.AddScoped<IEntitlementStore>(provider => provider.GetRequiredService<EfEntitlementStore>());
        services.AddScoped<IDefaultPlanAssignment>(provider => provider.GetRequiredService<EfEntitlementStore>());

        services.AddScoped<IAccountStore, EfAccountStore>();
        services.AddScoped<ISessionStore, EfSessionStore>();
        services.AddScoped<IRefreshTokenStore, EfRefreshTokenStore>();
        services.AddScoped<ILoginThrottleStore, EfLoginThrottleStore>();
        services.AddScoped<IAuditLog, EfAuditLog>();
        services.AddScoped<IIdentityEmailContent, IdentityEmailContent>();

        AddDataProtection(services, configuration, environment);
    }

    /// <summary>
    /// Data Protection keys in identity.data_protection_keys, encrypted at rest with an X.509 certificate
    /// (PLAN §10.2). Outside Development and Testing the API doesn't start without the certificate.
    /// </summary>
    private static void AddDataProtection(IServiceCollection services, IConfiguration configuration, IHostEnvironment environment)
    {
        var settings = configuration.GetSection(DataProtectionSettings.Section).Get<DataProtectionSettings>() ?? new DataProtectionSettings();
        var builder = services.AddDataProtection().SetApplicationName(DataProtectionApplicationName);
        if (StartupValidation.IsGeneratingOpenApiDocument)
        {
            // The document generator starts the app without settings or a database.
            return;
        }

        builder.PersistKeysToDbContext<KitaabDbContext>();

        if (!string.IsNullOrEmpty(settings.CertificatePfx))
        {
            var current = LoadCertificate(settings.CertificatePfx, settings.CertificatePassword);
            var previous = settings.PreviousCertificates.Select(c => LoadCertificate(c.Pfx, c.Password));
            builder.ProtectKeysWithCertificate(current).UnprotectKeysWithAnyCertificate([current, .. previous]);
        }
        else if (!environment.IsDevelopment() && !environment.IsEnvironment("Testing"))
        {
            throw new InvalidOperationException(
                "DataProtection:CertificatePfx is required outside Development and Testing: the Data Protection keys must be encrypted at rest.");
        }
    }

    private static X509Certificate2 LoadCertificate(string pfxBase64, string? password) =>
        X509CertificateLoader.LoadPkcs12(Convert.FromBase64String(pfxBase64), password, X509KeyStorageFlags.EphemeralKeySet);

    private static void AddEmailAndJobs(IServiceCollection services, IConfiguration configuration)
    {
        services.AddOptions<EmailOptions>()
            .BindConfiguration(EmailOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddOptions<JobsOptions>()
            .BindConfiguration(JobsOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();

        services.AddTransient<IEmailTransport, SmtpEmailTransport>();
        services.AddTransient<Func<IEmailTransport>>(provider => provider.GetRequiredService<IEmailTransport>);
        services.AddScoped<EfOutbox>();
        services.AddScoped<IOutbox>(provider => provider.GetRequiredService<EfOutbox>());
        services.AddScoped<IAfterCommit>(provider => provider.GetRequiredService<EfOutbox>());
        services.AddSingleton<IOutboxDispatchTrigger, HangfireOutboxTrigger>();
        services.AddScoped<OutboxDispatchJob>();
        services.AddScoped<IdentityMaintenanceJobs>();
        services.AddScoped<AccountDataJobs>();

        // Hangfire (PLAN §3.3, ADR-0021) on PostgreSQL in the hangfire schema, created by Hangfire itself.
        // Always registered, even while the OpenAPI document is generated: registering connects to nothing
        // (the storage is built on first use), and HangfireOutboxTrigger needs IBackgroundJobClient. Without
        // it, a Development-environment start (as `dotnet ef migrations bundle` does) fails ASP.NET Core's
        // service validation (CI round 4 on PR #8).
        services.AddHangfire((provider, hangfire) => hangfire
            .SetDataCompatibilityLevel(CompatibilityLevel.Version_180)
            .UseSimpleAssemblyNameTypeSerializer()
            .UseRecommendedSerializerSettings()
            .UsePostgreSqlStorage(
                connection => connection.UseNpgsqlConnection(provider.GetRequiredService<IOptions<DatabaseOptions>>().Value.ConnectionString),
                new PostgreSqlStorageOptions
                {
                    SchemaName = "hangfire",
                    PrepareSchemaIfNecessary = true,
                    QueuePollInterval = TimeSpan.FromSeconds(5),
                }));

        // The job server only runs the app for real: never while the document is generated.
        var jobs = configuration.GetSection(JobsOptions.Section).Get<JobsOptions>() ?? new JobsOptions();
        if (jobs.RunServer && !StartupValidation.IsGeneratingOpenApiDocument)
        {
            services.AddHangfireServer(server => server.WorkerCount = jobs.WorkerCount);
            services.AddHostedService<RecurringJobsRegistration>();
        }
    }
}
