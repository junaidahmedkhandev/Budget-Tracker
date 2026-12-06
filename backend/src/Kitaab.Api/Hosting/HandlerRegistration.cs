using Kitaab.Application.Abstractions;

namespace Kitaab.Api.Hosting;

/// <summary>Registers every query and command handler in Kitaab.Application by convention (PLAN §3.3).</summary>
public static class HandlerRegistration
{
    public static IServiceCollection AddApplicationHandlers(this IServiceCollection services)
    {
        Type[] handlerInterfaces = [typeof(IQueryHandler<,>), typeof(ICommandHandler<,>)];
        var registrations =
            from type in handlerInterfaces[0].Assembly.GetTypes()
            where type is { IsClass: true, IsAbstract: false }
            from implemented in type.GetInterfaces()
            where implemented.IsGenericType && handlerInterfaces.Contains(implemented.GetGenericTypeDefinition())
            select (implemented, type);

        foreach (var (service, implementation) in registrations)
        {
            services.AddScoped(service, implementation);
        }

        return services;
    }
}
