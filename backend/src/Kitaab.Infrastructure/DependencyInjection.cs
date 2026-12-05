using System.ComponentModel.DataAnnotations;
using Amazon.S3;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Admin;
using Kitaab.Infrastructure.Hosting;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Storage;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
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

    /// <summary>Registers infrastructure adapters. Time always comes from the injected TimeProvider (SPEC §8.2).</summary>
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration)
    {
        ArgumentNullException.ThrowIfNull(configuration);

        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<RemoteConfigCache>();

        services.AddOptions<DatabaseOptions>()
            .BindConfiguration(DatabaseOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddDbContext<KitaabDbContext>((provider, options) =>
            KitaabDbContext.Configure(options, provider.GetRequiredService<IOptions<DatabaseOptions>>().Value.ConnectionString));

        services.AddOptions<ObjectStorageOptions>()
            .BindConfiguration(ObjectStorageOptions.Section)
            .ValidateDataAnnotations()
            .ValidateWhenStarting();
        services.AddSingleton<IAmazonS3>(provider =>
            ObjectStorageClient.Create(provider.GetRequiredService<IOptions<ObjectStorageOptions>>().Value));

        services.AddScoped<IRemoteConfigStore, EfRemoteConfigStore>();

        services.AddHealthChecks()
            .AddDbContextCheck<KitaabDbContext>("database", tags: [ReadyTag])
            .AddCheck<ObjectStorageHealthCheck>("object-storage", tags: [ReadyTag]);

        return services;
    }
}
