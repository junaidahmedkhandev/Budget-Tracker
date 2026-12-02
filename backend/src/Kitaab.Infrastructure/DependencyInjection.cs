using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Kitaab.Infrastructure;

public static class DependencyInjection
{
    /// <summary>Registers infrastructure adapters. Time always comes from the injected TimeProvider (SPEC §8.2).</summary>
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration)
    {
        ArgumentNullException.ThrowIfNull(configuration);

        services.AddSingleton(TimeProvider.System);
        return services;
    }
}
