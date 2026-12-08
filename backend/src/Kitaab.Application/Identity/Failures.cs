namespace Kitaab.Application.Identity;

/// <summary>Stable codes for identity failures (PLAN §10.5). The API maps each exception below to its status.</summary>
public static class AuthCodes
{
    public const string InvalidCredentials = "auth_invalid_credentials";
    public const string RefreshInvalid = "auth_refresh_invalid";
    public const string RefreshReuseDetected = "auth_refresh_reuse_detected";
    public const string SessionRevoked = "auth_session_revoked";
    public const string AccountDeactivated = "auth_account_deactivated";
    public const string TokenMissing = "auth_token_missing";
    public const string TokenInvalid = "auth_token_invalid";
    public const string TokenExpired = "auth_token_expired";

    /// <summary>A 409: two sign-ins on one device at the same moment, and the retry lost too.</summary>
    public const string SignInConflict = "auth_sign_in_conflict";

    /// <summary>A 401: the Google ID token failed validation (signature, issuer, audience, expiry or claims).</summary>
    public const string SocialTokenInvalid = "auth_social_token_invalid";

    /// <summary>
    /// A 409: Google can't be linked to an account whose address is unverified or whose password is
    /// unconfirmed; a reset link was emailed to that address (PLAN §10.2).
    /// </summary>
    public const string LinkRequiresVerification = "auth_link_requires_verification";

    /// <summary>
    /// A 409: an account has this address, but Google isn't authoritative for it, so its owner links Google
    /// while signed in, after a password re-auth (PLAN §10.2). Nothing is sent.
    /// </summary>
    public const string LinkRequiresSignIn = "auth_link_requires_sign_in";

    /// <summary>A 409: the account with this address is linked to a different Google account.</summary>
    public const string ProviderConflict = "auth_provider_conflict";

    /// <summary>A 503: Google's keys can't be fetched (and none were since start), or Google sign-in isn't configured.</summary>
    public const string ProviderUnavailable = "auth_provider_unavailable";

    /// <summary>A 403: the action needs a valid, unused reauthToken for its purpose (ADR-0028).</summary>
    public const string ReauthRequired = "auth_reauth_required";

    /// <summary>A 403: the action needs a verified email address (PLAN §2.4).</summary>
    public const string EmailNotVerified = "auth_email_not_verified";

    /// <summary>A 409: removing Google would leave the account with no way to sign in (no password).</summary>
    public const string LastSignInMethod = "auth_last_sign_in_method";

    /// <summary>A 409: the address was taken by another account before this change could be confirmed or reverted.</summary>
    public const string EmailAddressTaken = "email_address_taken";
}

/// <summary>A 403 with a stable code: the caller is authenticated, but this action needs more.</summary>
public sealed class ForbiddenException(string code) : Exception(code)
{
    public string Code { get; } = code;
}

/// <summary>A 503 with a stable code and <c>Retry-After</c>: a service the request depends on is unavailable.</summary>
public sealed class ServiceUnavailableException(string code, TimeSpan retryAfter) : Exception(code)
{
    public string Code { get; } = code;

    public TimeSpan RetryAfter { get; } = retryAfter;
}

/// <summary>A 401 with a stable code: the caller isn't (or is no longer) authenticated.</summary>
public sealed class AuthenticationFailedException(string code) : Exception(code)
{
    public string Code { get; } = code;
}

/// <summary>
/// A 429: a limit applies; try again after <see cref="RetryAfter"/>. <see cref="LimitClass"/> labels the
/// rate-limit metric (PLAN §10.4): a class name, never an address or email.
/// </summary>
public sealed class RateLimitedException(TimeSpan retryAfter, string limitClass) : Exception("Rate limited.")
{
    public const string LoginDelay = "login_delay";

    public TimeSpan RetryAfter { get; } = retryAfter;

    public string LimitClass { get; } = limitClass;
}

/// <summary>A 409 with a stable code: a race the server couldn't resolve; the client may try again.</summary>
public sealed class ConflictException(string code) : Exception(code)
{
    public string Code { get; } = code;
}

/// <summary>A 404 with a stable code; also used for resources that exist but belong to someone else.</summary>
public sealed class NotFoundException(string code) : Exception(code)
{
    public string Code { get; } = code;
}
