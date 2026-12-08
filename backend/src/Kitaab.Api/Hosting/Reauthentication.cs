using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Microsoft.AspNetCore.OpenApi;
using Microsoft.OpenApi;

namespace Kitaab.Api.Hosting;

/// <summary>The endpoint needs a verified email address (PLAN §2.4): 403 <c>auth_email_not_verified</c> otherwise.</summary>
public sealed class RequiresVerifiedEmailMetadata;

/// <summary>The endpoint needs an unused reauthToken for <see cref="Purpose"/> in the X-Reauth-Token header (ADR-0028).</summary>
public sealed record RequiresReauthMetadata(ReauthPurpose Purpose);

/// <summary>
/// The verified-email and re-authentication checks (PLAN §10.2, ADR-0028), as endpoint filters that run after
/// authentication and before the handler: 401 (token, session, account) comes first, then 403
/// <c>auth_email_not_verified</c>, then 403 <c>auth_reauth_required</c>, then the body's 400s. The reauthToken
/// is only checked here (signature, type, expiry, user, session, purpose, not yet used); the handler spends it in its own
/// transaction (<see cref="ReauthUse"/>). It travels in a header, never in a URL or the body, and is read
/// here rather than bound as a handler parameter.
/// </summary>
public static class Reauthentication
{
    public const string Header = "X-Reauth-Token";

    private const string GrantKey = "kitaab.reauthGrant";

    public static RouteHandlerBuilder RequireVerifiedEmail(this RouteHandlerBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);
        return builder.WithMetadata(new RequiresVerifiedEmailMetadata()).AddEndpointFilter(VerifiedEmailAsync);
    }

    public static RouteHandlerBuilder RequireReauth(this RouteHandlerBuilder builder, ReauthPurpose purpose)
    {
        ArgumentNullException.ThrowIfNull(builder);
        return builder.WithMetadata(new RequiresReauthMetadata(purpose)).AddEndpointFilter((context, next) => ReauthAsync(context, next, purpose));
    }

    /// <summary>The grant the filter checked for this request (null when the endpoint has no re-auth filter).</summary>
    public static ReauthGrant? GrantOf(HttpContext http)
    {
        ArgumentNullException.ThrowIfNull(http);
        return http.Items[GrantKey] as ReauthGrant;
    }

    /// <summary>Documents the header on the endpoints that need it (an OpenAPI operation transformer).</summary>
    public static Task DocumentHeaderAsync(OpenApiOperation operation, OpenApiOperationTransformerContext context, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(operation);
        ArgumentNullException.ThrowIfNull(context);
        var reauth = context.Description.ActionDescriptor.EndpointMetadata.OfType<RequiresReauthMetadata>().FirstOrDefault();
        if (reauth is not null)
        {
            operation.Parameters ??= [];
            operation.Parameters.Add(new OpenApiParameter
            {
                Name = Header,
                In = ParameterLocation.Header,
                Required = true,
                Description = $"A reauthToken from POST /v1/auth/reauth with purpose \"{Reauth.ToStored(reauth.Purpose)}\". Single use, 5 minutes.",
                Schema = new OpenApiSchema { Type = JsonSchemaType.String },
            });
        }

        return Task.CompletedTask;
    }

    private static async ValueTask<object?> VerifiedEmailAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        var http = context.HttpContext;
        var caller = Authentication.CallerOf(http);
        var account = await http.RequestServices.GetRequiredService<IAccountStore>().FindByIdAsync(caller.UserId, http.RequestAborted).ConfigureAwait(false);
        if (account is not { EmailConfirmed: true })
        {
            throw new ForbiddenException(AuthCodes.EmailNotVerified);
        }

        return await next(context).ConfigureAwait(false);
    }

    private static async ValueTask<object?> ReauthAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next, ReauthPurpose purpose)
    {
        var http = context.HttpContext;
        var caller = Authentication.CallerOf(http);
        var token = http.Request.Headers[Header].ToString();
        var grant = string.IsNullOrEmpty(token)
            ? null
            : await http.RequestServices.GetRequiredService<IReauthTokens>().ReadAsync(token, http.RequestAborted).ConfigureAwait(false);
        if (grant is null || grant.UserId != caller.UserId || grant.SessionId != caller.SessionId || grant.Purpose != purpose
            || await http.RequestServices.GetRequiredService<IUsedReauthTokens>().IsUsedAsync(grant.Jti, http.RequestAborted).ConfigureAwait(false))
        {
            throw new ForbiddenException(AuthCodes.ReauthRequired);
        }

        http.Items[GrantKey] = grant;
        return await next(context).ConfigureAwait(false);
    }
}
