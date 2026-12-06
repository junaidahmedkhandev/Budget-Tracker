using System.Security.Claims;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Identity;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Access-token authentication (PLAN §10.2): ES256 only, our issuer and audience, typ at+jwt, lifetime
/// checked against the injected clock with 30 s of skew, and the session checked on every request. A
/// failure is a 401 ProblemDetails with a stable code, never the library's message. Tokens are read from
/// the Authorization header only, never from a query string.
/// </summary>
public static class Authentication
{
    public static readonly TimeSpan ClockSkew = TimeSpan.FromSeconds(30);

    private const string FailureKey = "kitaab.authFailure";

    public static IServiceCollection AddKitaabAuthentication(this IServiceCollection services)
    {
        services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();
        services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
            .Configure<JwtKeyRing, TimeProvider>((jwt, keys, time) =>
            {
                jwt.MapInboundClaims = false;
                jwt.IncludeErrorDetails = false;
                jwt.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidIssuer = keys.Issuer,
                    ValidAudience = keys.Audience,
                    IssuerSigningKeys = keys.VerificationKeys,
                    CryptoProviderFactory = keys.CryptoProviderFactory, // the ring's own (see JwtKeyRing)
                    ValidAlgorithms = [JwtKeyRing.Algorithm],
                    ValidTypes = [JwtKeyRing.TokenType],
                    RequireSignedTokens = true,
                    RequireExpirationTime = true,
                    ValidateIssuerSigningKey = true,
                    ClockSkew = ClockSkew,
                    NameClaimType = JwtRegisteredClaimNames.Sub,
                    LifetimeValidator = (notBefore, expires, _, _) => IsWithinLifetime(notBefore, expires, time.GetUtcNow()),
                };
                jwt.Events = new JwtBearerEvents
                {
                    OnAuthenticationFailed = context =>
                    {
                        context.HttpContext.Items[FailureKey] = context.Exception is SecurityTokenInvalidLifetimeException or SecurityTokenExpiredException
                            ? AuthCodes.TokenExpired
                            : AuthCodes.TokenInvalid;
                        return Task.CompletedTask;
                    },
                    OnTokenValidated = OnTokenValidatedAsync,
                    OnChallenge = OnChallengeAsync,
                };
            });
        services.AddAuthorization();
        return services;
    }

    /// <summary>The signed-in caller of an endpoint that requires authorization.</summary>
    public static Caller CallerOf(HttpContext http)
    {
        ArgumentNullException.ThrowIfNull(http);
        return TryCallerOf(http.User) ?? throw new InvalidOperationException("The endpoint requires an authenticated caller.");
    }

    /// <summary>
    /// The caller when the request carried a valid access token for an active session (authentication ran,
    /// session check included); otherwise null. For anonymous endpoints that use a token when one is sent.
    /// </summary>
    public static Caller? TryCallerOf(HttpContext http)
    {
        ArgumentNullException.ThrowIfNull(http);
        return http.User.Identity?.IsAuthenticated == true ? TryCallerOf(http.User) : null;
    }

    private static Caller? TryCallerOf(ClaimsPrincipal user) =>
        Guid.TryParse(user.FindFirstValue(JwtRegisteredClaimNames.Sub), out var userId)
        && Guid.TryParse(user.FindFirstValue("sid"), out var sessionId)
            ? new Caller(userId, sessionId)
            : null;

    private static bool IsWithinLifetime(DateTime? notBefore, DateTime? expires, DateTimeOffset now) =>
        expires is { } exp && now <= new DateTimeOffset(exp, TimeSpan.Zero) + ClockSkew
        && (notBefore is not { } nbf || now >= new DateTimeOffset(nbf, TimeSpan.Zero) - ClockSkew);

    /// <summary>The per-request session check: one lookup, no cache (PLAN §10.2).</summary>
    private static async Task OnTokenValidatedAsync(TokenValidatedContext context)
    {
        var caller = context.Principal is null ? null : TryCallerOf(context.Principal);
        if (caller is null)
        {
            context.HttpContext.Items[FailureKey] = AuthCodes.TokenInvalid;
            context.Fail(AuthCodes.TokenInvalid);
            return;
        }

        var check = context.HttpContext.RequestServices.GetRequiredService<IQueryHandler<CheckSessionQuery, string?>>();
        var failure = await check.HandleAsync(new CheckSessionQuery(caller), context.HttpContext.RequestAborted).ConfigureAwait(false);
        if (failure is not null)
        {
            context.HttpContext.Items[FailureKey] = failure;
            context.Fail(failure);
        }
    }

    private static async Task OnChallengeAsync(JwtBearerChallengeContext context)
    {
        context.HandleResponse();
        var http = context.HttpContext;
        var code = http.Items[FailureKey] as string
                   ?? (string.IsNullOrEmpty(http.Request.Headers.Authorization) ? AuthCodes.TokenMissing : AuthCodes.TokenInvalid);
        http.Response.StatusCode = StatusCodes.Status401Unauthorized;
        http.Response.Headers.WWWAuthenticate = "Bearer";
        await http.RequestServices.GetRequiredService<IProblemDetailsService>().WriteAsync(new ProblemDetailsContext
        {
            HttpContext = http,
            ProblemDetails = { Status = StatusCodes.Status401Unauthorized, Extensions = { ["code"] = code } },
        }).ConfigureAwait(false);
    }
}
