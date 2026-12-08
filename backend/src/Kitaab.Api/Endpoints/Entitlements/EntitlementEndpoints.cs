using Kitaab.Api.Hosting;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Entitlements;

namespace Kitaab.Api.Endpoints.Entitlements;

/// <summary>/v1/entitlements (PLAN §10.3, F36): the caller's own plan, features and quotas.</summary>
public static class EntitlementEndpoints
{
    public static IEndpointRouteBuilder MapEntitlementEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/v1/entitlements", GetAsync)
            .WithTags("Entitlements").WithName("GetEntitlements")
            .WithSummary("The caller's plan, with its features and quotas as keyed maps (v1: the free plan, no keys)")
            .RequireAuthorization().RequireRateLimiting(RateLimits.SignedIn)
            .Produces<EntitlementsDto>().ProducesProblem(StatusCodes.Status401Unauthorized);
        return app;
    }

    private static async Task<IResult> GetAsync(HttpContext http, IQueryHandler<GetEntitlementsQuery, EntitlementsDto> handler, CancellationToken cancellationToken)
    {
        var entitlements = await handler.HandleAsync(new GetEntitlementsQuery(Authentication.CallerOf(http).UserId), cancellationToken).ConfigureAwait(false);

        // The device keeps its own copy (2D) and asks again; nothing in between may keep one user's plan.
        http.Response.Headers.CacheControl = "private, no-cache";
        return TypedResults.Ok(entitlements);
    }
}
