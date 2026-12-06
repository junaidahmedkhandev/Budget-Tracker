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
