using Kitaab.Api.Hosting;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;

namespace Kitaab.Api.Endpoints.Identity;

public sealed record UpdateMeRequest(string? Locale);

public sealed record ChangePasswordRequest(string? NewPassword);

public sealed record LinkGoogleRequest(string? IdToken);

public sealed record ChangeEmailRequest(string? NewEmail);

/// <summary>
/// /v1/me (PLAN §10.3): the caller's own account only. Actions that change how the account is signed in to
/// need a reauthToken in the X-Reauth-Token header (ADR-0028), and some a verified address (PLAN §2.4).
/// </summary>
public static class MeEndpoints
{
    public static IEndpointRouteBuilder MapMeEndpoints(this IEndpointRouteBuilder app)
    {
        var me = app.MapGroup("/v1/me").WithTags("Account").RequireAuthorization();

        me.MapGet(string.Empty, GetAsync)
            .WithName("GetMe").WithSummary("The caller's account")
            .RequireRateLimiting(RateLimits.SignedIn)
            .Produces<MeDto>().ProducesProblem(StatusCodes.Status401Unauthorized);
        me.MapPatch(string.Empty, UpdateAsync)
            .WithName("UpdateMe").WithSummary("Change the email language")
            .RequireRateLimiting(RateLimits.SignedIn)
            .Produces<MeDto>().ProducesValidationProblem().ProducesProblem(StatusCodes.Status401Unauthorized);
        me.MapPost("/password", ChangePasswordAsync)
            .WithName("ChangePassword").WithSummary("Add or change the password; ends every other session and removes unproven Google links")
            .RequireRateLimiting(RateLimits.SignedIn)
            .RequireVerifiedEmail().RequireReauth(ReauthPurpose.ChangePassword)
            .Produces<ChangePasswordResult>().ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status429TooManyRequests);
        me.MapPost("/google", LinkGoogleAsync)
            .WithName("LinkGoogle").WithSummary("Link a Google account while signed in (password re-auth)")
            .RequireRateLimiting(RateLimits.SignIn)
            .RequireVerifiedEmail().RequireReauth(ReauthPurpose.LinkGoogle)
            .Produces(StatusCodes.Status204NoContent).ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status409Conflict).ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable);
        me.MapPost("/email", RequestEmailChangeAsync)
            .WithName("ChangeEmail").WithSummary("Ask to change the address (always 202): a confirm link to the new one, a notice to the current one")
            .RequireRateLimiting(RateLimits.AccountEmails)
            .RequireVerifiedEmail().RequireReauth(ReauthPurpose.ChangeEmail)
            .Produces(StatusCodes.Status202Accepted).ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status429TooManyRequests);

        // Called by the website's pages from a browser: anonymous (the link's token is the proof), no device headers.
        var links = app.MapGroup("/v1/me/email").WithTags("Account");
        links.MapPost("/confirm", ConfirmEmailChangeAsync)
            .WithName("ConfirmEmailChange").WithSummary("Confirm the new address with the emailed link's token")
            .RequireRateLimiting(RateLimits.EmailLinkTokens)
            .Produces(StatusCodes.Status204NoContent).ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status409Conflict).ProducesProblem(StatusCodes.Status429TooManyRequests);
        links.MapPost("/revert", RevertEmailChangeAsync)
            .WithName("RevertEmailChange").WithSummary("Undo a change from the old address's 7-day link (ADR-0029)")
            .RequireRateLimiting(RateLimits.EmailLinkTokens)
            .Produces(StatusCodes.Status204NoContent).ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status409Conflict).ProducesProblem(StatusCodes.Status429TooManyRequests);

        me.MapDelete(string.Empty, DeleteAsync)
            .WithName("DeleteAccount").WithSummary("Delete the account: deactivated now, purged after 30 days; a \"Keep my account\" link is emailed (F37)")
            .RequireRateLimiting(RateLimits.SignedIn)
            .RequireReauth(ReauthPurpose.DeleteAccount)
            .Produces(StatusCodes.Status202Accepted)
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status403Forbidden);
        me.MapDelete("/google", UnlinkGoogleAsync)
            .WithName("UnlinkGoogle").WithSummary("Remove Google sign-in; ends every other session; only while a password remains")
            .RequireRateLimiting(RateLimits.SignedIn)
            .RequireReauth(ReauthPurpose.UnlinkGoogle)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status409Conflict);
        return app;
    }

    private static async Task<IResult> GetAsync(HttpContext http, IQueryHandler<GetMeQuery, MeDto> handler, CancellationToken cancellationToken) =>
        NoStore(http, TypedResults.Ok(await handler.HandleAsync(new GetMeQuery(Authentication.CallerOf(http)), cancellationToken).ConfigureAwait(false)));

    private static async Task<IResult> UpdateAsync(UpdateMeRequest body, HttpContext http, ICommandHandler<UpdateMeCommand, MeDto> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("locale", body.Locale));
        var me = await handler.HandleAsync(new UpdateMeCommand(Authentication.CallerOf(http), body.Locale!), cancellationToken).ConfigureAwait(false);
        return NoStore(http, TypedResults.Ok(me));
    }

    private static async Task<IResult> ChangePasswordAsync(
        ChangePasswordRequest body, HttpContext http, ICommandHandler<ChangePasswordCommand, ChangePasswordResult> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("newPassword", body.NewPassword));
        var result = await handler.HandleAsync(
            new ChangePasswordCommand(Authentication.CallerOf(http), body.NewPassword!, Reauthentication.GrantOf(http)), cancellationToken).ConfigureAwait(false);
        return NoStore(http, TypedResults.Ok(result));
    }

    private static async Task<IResult> LinkGoogleAsync(LinkGoogleRequest body, HttpContext http, ICommandHandler<LinkGoogleCommand, Done> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("idToken", body.IdToken));
        await handler.HandleAsync(new LinkGoogleCommand(Authentication.CallerOf(http), body.IdToken!, Reauthentication.GrantOf(http)), cancellationToken)
            .ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> DeleteAsync(HttpContext http, ICommandHandler<DeleteAccountCommand, Done> handler, CancellationToken cancellationToken)
    {
        await handler.HandleAsync(new DeleteAccountCommand(Authentication.CallerOf(http), Reauthentication.GrantOf(http)), cancellationToken).ConfigureAwait(false);
        return TypedResults.Accepted((string?)null);
    }

    private static async Task<IResult> UnlinkGoogleAsync(HttpContext http, ICommandHandler<UnlinkGoogleCommand, Done> handler, CancellationToken cancellationToken)
    {
        await handler.HandleAsync(new UnlinkGoogleCommand(Authentication.CallerOf(http), Reauthentication.GrantOf(http)), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> RequestEmailChangeAsync(
        ChangeEmailRequest body, HttpContext http, ICommandHandler<RequestEmailChangeCommand, Done> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("newEmail", body.NewEmail));
        await handler.HandleAsync(new RequestEmailChangeCommand(Authentication.CallerOf(http), body.NewEmail!, Reauthentication.GrantOf(http)), cancellationToken)
            .ConfigureAwait(false);
        return TypedResults.Accepted((string?)null);
    }

    /// <summary>A valid access token for the same account clears password_unconfirmed (2A's rule); missing or invalid is no caller.</summary>
    private static async Task<IResult> ConfirmEmailChangeAsync(
        EmailLinkRequest body, HttpContext http, ICommandHandler<ConfirmEmailChangeCommand, Done> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("userId", body.UserId), ("token", body.Token));
        await handler.HandleAsync(new ConfirmEmailChangeCommand(body.UserId!.Value, body.Token!, Authentication.TryCallerOf(http)), cancellationToken)
            .ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> RevertEmailChangeAsync(
        EmailLinkRequest body, ICommandHandler<RevertEmailChangeCommand, Done> handler, CancellationToken cancellationToken)
    {
        AuthEndpoints.RequireAll(("userId", body.UserId), ("token", body.Token));
        await handler.HandleAsync(new RevertEmailChangeCommand(body.UserId!.Value, body.Token!), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static IResult NoStore(HttpContext http, IResult result)
    {
        http.Response.Headers.CacheControl = "no-store";
        return result;
    }
}
