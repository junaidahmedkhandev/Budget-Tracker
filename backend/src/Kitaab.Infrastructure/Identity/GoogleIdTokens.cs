using System.ComponentModel.DataAnnotations;
using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.Infrastructure.Identity;

/// <summary>
/// Settings section "Google" (PLAN §10.2). The client IDs aren't secrets, but they're never filled with
/// made-up values: while they're empty, Google sign-in answers 503 <c>auth_provider_unavailable</c>.
/// </summary>
public sealed class GoogleOptions
{
    public const string Section = "Google";

    /// <summary>Google's OpenID discovery document; its <c>jwks_uri</c> holds the signing keys.</summary>
    [Required]
    [Url]
    public string MetadataAddress { get; set; } = "https://accounts.google.com/.well-known/openid-configuration";

    /// <summary>Our web (server) client ID: the app passes it to Credential Manager, and it's the token's <c>aud</c>.</summary>
    public string WebClientId { get; set; } = string.Empty;

    /// <summary>Our Android client IDs (one per package and signing key): the token's <c>azp</c> must be one of them.</summary>
    public IList<string> AndroidClientIds { get; } = [];

    public bool IsConfigured =>
        !string.IsNullOrWhiteSpace(WebClientId) && AndroidClientIds.Any(id => !string.IsNullOrWhiteSpace(id));
}

/// <summary>
/// Says at start when Google sign-in has no client IDs (it then answers 503): a warning outside
/// Development and Testing, where it means a missing setting, and information in them, where it's
/// expected until the dev clients exist (before 2C). Staging and production will require them (Phase 4).
/// </summary>
internal sealed partial class GoogleSignInStartupCheck(
    IOptions<GoogleOptions> options,
    Microsoft.Extensions.Hosting.IHostEnvironment environment,
    ILogger<GoogleSignInStartupCheck> logger) : Microsoft.Extensions.Hosting.IHostedService
{
    public Task StartAsync(CancellationToken cancellationToken)
    {
        if (!options.Value.IsConfigured)
        {
            var expected = environment.EnvironmentName is "Development" or "Testing";
            LogNotConfigured(logger, expected ? LogLevel.Information : LogLevel.Warning);
        }

        return Task.CompletedTask;
    }

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    [LoggerMessage(EventId = 2400, Message = "Google sign-in is off: Google:WebClientId and Google:AndroidClientIds aren't set (it answers 503 auth_provider_unavailable)")]
    private static partial void LogNotConfigured(ILogger logger, LogLevel level);
}

/// <summary>
/// Google's signing keys, cached (PLAN §10.2). Refreshed every <see cref="RefreshEvery"/>, and on demand
/// when a token names a key the cache doesn't hold (Google rotates its keys), at most once per
/// <see cref="MinRefreshGap"/>. A failed refresh keeps the last good keys. With none since start, callers
/// get 503 <c>auth_provider_unavailable</c>, and a new attempt is made at most every
/// <see cref="RetryWhenDown"/>, so an outage doesn't make every sign-in wait for a timeout.
/// <para>
/// Not IdentityModel's <c>ConfigurationManager</c>: in 8.19.2 its <c>RequestRefresh</c> only starts a
/// background refresh once keys exist (unless a process-wide AppContext switch is set), so "refresh, then
/// retry" would retry with the old keys. This cache waits for the refresh, and it runs on the injected
/// clock. It still uses IdentityModel to fetch and parse the documents.
/// </para>
/// </summary>
internal sealed partial class GoogleSigningKeys(
    IHttpClientFactory httpClients,
    IOptions<GoogleOptions> options,
    TimeProvider time,
    ILogger<GoogleSigningKeys> logger) : IDisposable
{
    public const string HttpClientName = "google-openid";
    public static readonly TimeSpan RefreshEvery = TimeSpan.FromHours(12);
    public static readonly TimeSpan MinRefreshGap = TimeSpan.FromMinutes(5);
    public static readonly TimeSpan RetryWhenDown = TimeSpan.FromSeconds(30);

    private readonly SemaphoreSlim _gate = new(1, 1);
    private volatile State? _state;
    private DateTimeOffset? _lastForcedRefresh;
    private DateTimeOffset? _lastFailure;

    /// <summary>The cached keys, refreshed first when they're stale or <paramref name="kid"/> isn't among them.</summary>
    public async Task<IReadOnlyList<SecurityKey>> GetAsync(string? kid, CancellationToken cancellationToken)
    {
        var state = _state;
        if (state is not null && !NeedsRefresh(state, kid))
        {
            return state.Keys;
        }

        await _gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            state = _state;
            if (state is not null && !NeedsRefresh(state, kid))
            {
                return state.Keys;
            }

            var now = time.GetUtcNow();
            if (_lastFailure is { } failed && now - failed < RetryWhenDown)
            {
                // Google failed a moment ago: don't make every sign-in wait for another timeout.
                return state?.Keys ?? throw Unavailable();
            }

            if (state is not null && now - state.FetchedAt < RefreshEvery)
            {
                // Fresh keys, but the token names a key they don't hold: a forced refresh, at most one per gap,
                // so tokens with made-up kids can't make us hammer Google.
                if (_lastForcedRefresh is { } forced && now - forced < MinRefreshGap)
                {
                    return state.Keys;
                }

                _lastForcedRefresh = now;
            }

            try
            {
                var retriever = new HttpDocumentRetriever(httpClients.CreateClient(HttpClientName)) { RequireHttps = true };
                var configuration = await OpenIdConnectConfigurationRetriever
                    .GetAsync(options.Value.MetadataAddress, retriever, cancellationToken).ConfigureAwait(false);
                if (configuration.SigningKeys.Count == 0)
                {
                    throw new InvalidOperationException("Google's key set is empty.");
                }

                state = new State([.. configuration.SigningKeys], now);
                _state = state;
                _lastFailure = null;
                LogRefreshed(logger, state.Keys.Count);
            }
            catch (Exception exception) when (exception is not OperationCanceledException and not OutOfMemoryException)
            {
                _lastFailure = now;
                // Only the type: messages can carry URLs or response text.
                LogRefreshFailed(logger, exception.GetType().Name, state is not null);
            }

            return state?.Keys ?? throw Unavailable();
        }
        finally
        {
            _gate.Release();
        }
    }

    public void Dispose() => _gate.Dispose();

    private bool NeedsRefresh(State state, string? kid) =>
        time.GetUtcNow() - state.FetchedAt >= RefreshEvery
        || (kid is not null && !state.Keys.Any(k => string.Equals(k.KeyId, kid, StringComparison.Ordinal)));

    private static ServiceUnavailableException Unavailable() => new(AuthCodes.ProviderUnavailable, RetryWhenDown);

    private sealed record State(IReadOnlyList<SecurityKey> Keys, DateTimeOffset FetchedAt);

    [LoggerMessage(EventId = 2401, Level = LogLevel.Information, Message = "Fetched Google's signing keys ({Count})")]
    private static partial void LogRefreshed(ILogger logger, int count);

    [LoggerMessage(EventId = 2402, Level = LogLevel.Warning, Message = "Couldn't fetch Google's signing keys ({ExceptionType}); using the last good keys: {HasKeys}")]
    private static partial void LogRefreshFailed(ILogger logger, string exceptionType, bool hasKeys);
}

/// <summary>
/// Validates Google ID tokens (PLAN §10.2): RS256 only, a key from Google's key set (named by the token's
/// <c>kid</c>), <c>iss</c> in both of Google's forms, <c>aud</c> = our web client, <c>azp</c> = one of our
/// Android clients, <c>exp</c>/<c>nbf</c>/<c>iat</c> against the injected clock with 30 s of skew, a
/// <c>sub</c>, a valid address, and <c>email_verified</c> true (JSON <c>true</c> or the string
/// <c>"true"</c>: Google's documentation shows both). Every failure is the same 401; the reason goes to a
/// metric, never with the token.
/// </summary>
internal sealed partial class GoogleIdTokenValidator(
    GoogleSigningKeys keys,
    IOptions<GoogleOptions> options,
    TimeProvider time,
    KitaabMetrics metrics,
    ILogger<GoogleIdTokenValidator> logger) : IGoogleIdTokenValidator
{
    public static readonly TimeSpan ClockSkew = TimeSpan.FromSeconds(30);

    /// <summary>Real Google ID tokens are about 1 KB; anything far larger is refused before parsing.</summary>
    public const int MaxTokenLength = 8192;

    public static readonly IReadOnlyList<string> Issuers = ["https://accounts.google.com", "accounts.google.com"];

    private readonly JsonWebTokenHandler _handler = new();

    // Signature providers aren't cached process-wide (see JwtKeyRing: a cached provider can outlive its key).
    private readonly CryptoProviderFactory _crypto = new() { CacheSignatureProviders = false };

    public async Task<GoogleIdentity> ValidateAsync(string idToken, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(idToken);
        var settings = options.Value;
        if (!settings.IsConfigured)
        {
            throw new ServiceUnavailableException(AuthCodes.ProviderUnavailable, GoogleSigningKeys.RetryWhenDown);
        }

        if (idToken.Length is 0 or > MaxTokenLength || !_handler.CanReadToken(idToken))
        {
            throw Invalid("malformed");
        }

        string kid;
        try
        {
            kid = new JsonWebToken(idToken).Kid;
        }
        catch (Exception exception) when (exception is ArgumentException or SecurityTokenMalformedException or System.Text.Json.JsonException or FormatException)
        {
            throw Invalid("malformed");
        }

        if (string.IsNullOrEmpty(kid))
        {
            throw Invalid("no_kid");
        }

        var signingKeys = await keys.GetAsync(kid, cancellationToken).ConfigureAwait(false);
        var result = await _handler.ValidateTokenAsync(idToken, Parameters(settings, signingKeys)).ConfigureAwait(false);
        if (!result.IsValid || result.SecurityToken is not JsonWebToken token)
        {
            throw Invalid(Reason(result.Exception));
        }

        if (!token.TryGetPayloadValue<string>("azp", out var azp) || !settings.AndroidClientIds.Contains(azp, StringComparer.Ordinal))
        {
            throw Invalid("azp");
        }

        var now = time.GetUtcNow();
        if (token.IssuedAt == DateTime.MinValue || new DateTimeOffset(token.IssuedAt, TimeSpan.Zero) > now + ClockSkew)
        {
            throw Invalid("iat");
        }

        if (string.IsNullOrEmpty(token.Subject))
        {
            throw Invalid("sub");
        }

        if (!token.TryGetPayloadValue<string>("email", out var email) || !EmailAddresses.IsValid(email))
        {
            throw Invalid("email");
        }

        if (!IsTrue(token, "email_verified"))
        {
            throw Invalid("email_verified");
        }

        // hd (Google Workspace) only as a non-empty string; anything else counts as absent (PLAN §10.2).
        var hostedDomain = token.TryGetPayloadValue<string>("hd", out var hd) && !string.IsNullOrEmpty(hd) ? hd : null;
        return new GoogleIdentity(token.Subject, email, hostedDomain);
    }

    /// <summary>JSON <c>true</c>, or the string <c>"true"</c> (Google's documentation shows both forms).</summary>
    private static bool IsTrue(JsonWebToken token, string claim) =>
        (token.TryGetPayloadValue<object>(claim, out var value) && value is bool and true)
        || (token.TryGetPayloadValue<string>(claim, out var text) && string.Equals(text, "true", StringComparison.Ordinal));

    private TokenValidationParameters Parameters(GoogleOptions settings, IReadOnlyList<SecurityKey> signingKeys) => new()
    {
        ValidIssuers = Issuers,
        ValidAudience = settings.WebClientId,
        IssuerSigningKeys = signingKeys,
        TryAllIssuerSigningKeys = false, // the token's kid must name the key
        CryptoProviderFactory = _crypto,
        ValidAlgorithms = [SecurityAlgorithms.RsaSha256],
        RequireSignedTokens = true,
        RequireExpirationTime = true,
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateLifetime = true,
        ValidateIssuerSigningKey = true,
        ClockSkew = ClockSkew,
        LifetimeValidator = (notBefore, expires, _, _) => IsWithinLifetime(notBefore, expires, time.GetUtcNow()),
    };

    private static bool IsWithinLifetime(DateTime? notBefore, DateTime? expires, DateTimeOffset now) =>
        expires is { } exp && now <= new DateTimeOffset(exp, TimeSpan.Zero) + ClockSkew
        && (notBefore is not { } nbf || now >= new DateTimeOffset(nbf, TimeSpan.Zero) - ClockSkew);

    private static string Reason(Exception? exception) => exception switch
    {
        SecurityTokenInvalidIssuerException => "iss",
        SecurityTokenInvalidAudienceException => "aud",
        SecurityTokenInvalidLifetimeException or SecurityTokenExpiredException or SecurityTokenNotYetValidException => "lifetime",
        SecurityTokenInvalidAlgorithmException => "alg",
        SecurityTokenSignatureKeyNotFoundException => "kid",
        SecurityTokenInvalidSignatureException => "signature",
        _ => "invalid",
    };

    private AuthenticationFailedException Invalid(string reason)
    {
        metrics.CountGoogleTokenRejected(reason);
        LogRejected(logger, reason);
        return new AuthenticationFailedException(AuthCodes.SocialTokenInvalid);
    }

    [LoggerMessage(EventId = 2403, Level = LogLevel.Information, Message = "Google ID token rejected ({Reason})")]
    private static partial void LogRejected(ILogger logger, string reason);
}
