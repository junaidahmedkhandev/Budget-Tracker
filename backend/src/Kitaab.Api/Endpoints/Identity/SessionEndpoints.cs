using Kitaab.Api.Hosting;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;

namespace Kitaab.Api.Endpoints.Identity;

/// <summary>/v1/sessions (PLAN §10.3): the caller's own sessions only.</summary>
public static class SessionEndpoints
{
    public static IEndpointRouteBuilder MapSessionEndpoints(this IEndpointRouteBuilder app)
    {
        var sessions = app.MapGroup("/v1/sessions").WithTags("Sessions")
            .RequireAuthorization().RequireRateLimiting(RateLimits.SignedIn);

        sessions.MapGet("/", ListAsync)
            .WithName("ListSessions").WithSummary("The caller's active sessions, newest first")
            .Produces<IReadOnlyList<SessionDto>>().ProducesProblem(StatusCodes.Status401Unauthorized);
        sessions.MapDelete("/{sessionId:guid}", RevokeAsync)
            .WithName("RevokeSession").WithSummary("End one of the caller's sessions")
            .Produces(StatusCodes.Status204NoContent).ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status404NotFound);
        sessions.MapDelete("/", RevokeOthersAsync)
            .WithName("RevokeOtherSessions").WithSummary("End every session except this one")
            .Produces(StatusCodes.Status204NoContent).ProducesProblem(StatusCodes.Status401Unauthorized);
        return app;
    }

    private static async Task<IResult> ListAsync(HttpContext http, IQueryHandler<ListSessionsQuery, IReadOnlyList<SessionDto>> handler, CancellationToken cancellationToken) =>
        TypedResults.Ok(await handler.HandleAsync(new ListSessionsQuery(Authentication.CallerOf(http)), cancellationToken).ConfigureAwait(false));

    private static async Task<IResult> RevokeAsync(Guid sessionId, HttpContext http, ICommandHandler<RevokeSessionCommand, Done> handler, CancellationToken cancellationToken)
    {
        await handler.HandleAsync(new RevokeSessionCommand(Authentication.CallerOf(http), sessionId), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> RevokeOthersAsync(HttpContext http, ICommandHandler<RevokeOtherSessionsCommand, int> handler, CancellationToken cancellationToken)
    {
        await handler.HandleAsync(new RevokeOtherSessionsCommand(Authentication.CallerOf(http)), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }
}
