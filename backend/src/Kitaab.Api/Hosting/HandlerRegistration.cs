using Kitaab.Application.Abstractions;

namespace Kitaab.Api.Hosting;

/// <summary>Registers every query handler in Kitaab.Application by convention (PLAN §3.3).</summary>
public static class HandlerRegistration
{
    public static IServiceCollection AddApplicationHandlers(this IServiceCollection services)
    {
        var handlerInterface = typeof(IQueryHandler<,>);
        var registrations =
            from type in handlerInterface.Assembly.GetTypes()
            where type is { IsClass: true, IsAbstract: false }
            from implemented in type.GetInterfaces()
            where implemented.IsGenericType && implemented.GetGenericTypeDefinition() == handlerInterface
            select (implemented, type);

        foreach (var (service, implementation) in registrations)
        {
            services.AddScoped(service, implementation);
        }

        return services;
    }
}
