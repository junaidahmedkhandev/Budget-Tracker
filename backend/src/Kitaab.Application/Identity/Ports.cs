using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>An account as the handlers see it (identity.users).</summary>
public sealed record Account(
    Guid Id,
    string Email,
    string NormalizedEmail,
    bool EmailConfirmed,
    string? PasswordHash,
    string SecurityStamp,
    string Locale,
    DateTimeOffset? DeactivatedAt);

/// <summary>A sign-in on one device (identity.sessions).</summary>
public sealed record Session(
    Guid Id,
    Guid UserId,
    Guid DeviceId,
    string DeviceName,
    string Platform,
    string AppVersion,
    DateTimeOffset CreatedAt,
    DateTimeOffset LastSeenAt,
    DateTimeOffset? EndedAt,
    SessionEndReason? EndReason)
{
    public bool IsActive => EndedAt is null;
}

/// <summary>A refresh token's row (identity.refresh_tokens). The token itself is never stored, only its SHA-256.</summary>
public sealed record RefreshTokenRow(
    Guid Id,
    Guid SessionId,
    DateTimeOffset ExpiresAt,
    DateTimeOffset? ConsumedAt,
    Guid? SuccessorId,
    string? SuccessorProtected,
    DateTimeOffset? RevokedAt);

/// <summary>The device a sign-in comes from (PLAN §10.3 <c>device</c>).</summary>
public sealed record DeviceInfo(Guid DeviceId, string DeviceName, string Platform, string AppVersion);

public interface IAccountStore
{
    Task<Account?> FindByEmailAsync(string normalizedEmail, CancellationToken cancellationToken);

    Task<Account?> FindByIdAsync(Guid id, CancellationToken cancellationToken);

    void Add(Account account, DateTimeOffset createdAt);

    /// <summary>Marks the address verified and replaces the security stamp, ending every outstanding email link.</summary>
    Task ConfirmEmailAsync(Guid id, string newSecurityStamp, CancellationToken cancellationToken);

    /// <summary>Sets a new password hash and security stamp; <paramref name="confirmEmail"/> also verifies the address.</summary>
    Task SetPasswordAsync(Guid id, string passwordHash, string newSecurityStamp, bool confirmEmail, CancellationToken cancellationToken);

    /// <summary>Replaces the hash after a successful sign-in with weaker parameters (same password).</summary>
    Task RehashPasswordAsync(Guid id, string passwordHash, CancellationToken cancellationToken);

    Task RecordSignInAsync(Guid id, DateTimeOffset at, CancellationToken cancellationToken);
}

public interface ISessionStore
{
    Task<Session?> FindAsync(Guid sessionId, CancellationToken cancellationToken);

    Task<Session?> FindActiveAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken);

    /// <summary>
    /// True when this device has a session for this account that is active or ended normally
    /// (<see cref="Sessions.EndedNormally"/>). Such a device skips the login delay.
    /// </summary>
    Task<bool> IsKnownDeviceAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken);

    /// <summary>True when the account has ever had a session on this device (for the new-sign-in email).</summary>
    Task<bool> HasEverSignedInOnAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken);

    Task<IReadOnlyList<Session>> ListActiveAsync(Guid userId, CancellationToken cancellationToken);

    void Add(Session session);

    /// <summary>Ends one session and revokes its refresh tokens. Ending an ended session changes nothing.</summary>
    Task EndAsync(Guid sessionId, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken);

    /// <summary>Ends every active session of the account except <paramref name="except"/>; returns how many.</summary>
    Task<int> EndAllAsync(Guid userId, Guid? except, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken);

    Task TouchAsync(Guid sessionId, DateTimeOffset at, CancellationToken cancellationToken);
}

public interface IRefreshTokenStore
{
    /// <summary>Finds a token by its hash and locks its row until the transaction ends.</summary>
    Task<RefreshTokenRow?> FindByHashForUpdateAsync(byte[] tokenHash, CancellationToken cancellationToken);

    Task<RefreshTokenRow?> FindAsync(Guid id, CancellationToken cancellationToken);

    void Add(Guid id, Guid sessionId, byte[] tokenHash, DateTimeOffset createdAt, DateTimeOffset expiresAt);

    /// <summary>Records the rotation: the token is consumed, and its successor kept Data-Protected for the grace window.</summary>
    Task MarkConsumedAsync(Guid id, DateTimeOffset at, Guid successorId, string successorProtected, CancellationToken cancellationToken);

    /// <summary>Erases the kept successor copies whose grace window ended before <paramref name="consumedBefore"/>.</summary>
    Task<int> EraseSuccessorCopiesAsync(DateTimeOffset consumedBefore, CancellationToken cancellationToken);
}

/// <summary>Password hashing (Identity's PBKDF2 hasher) behind one concurrency limit (PLAN §10.2).</summary>
public interface IPasswordHashing
{
    /// <summary>Hashes an NFKC-normalized password. Throws <see cref="RateLimitedException"/> when the limit is full.</summary>
    Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken);

    /// <summary>
    /// Checks a password against a hash. With no hash (unknown email, or an account without a password),
    /// it checks a fixed dummy hash, so the time taken is the same, and fails. Throws
    /// <see cref="RateLimitedException"/> when the limit is full.
    /// </summary>
    Task<PasswordVerification> VerifyAsync(string? passwordHash, string normalizedPassword, CancellationToken cancellationToken);
}

public enum PasswordVerification
{
    Failed,
    Success,
    SuccessRehashNeeded,
}

/// <summary>The Have I Been Pwned range check. Fails open: an outage returns false and is logged by the adapter.</summary>
public interface IBreachedPasswords
{
    Task<bool> IsBreachedAsync(string normalizedPassword, CancellationToken cancellationToken);
}

/// <summary>
/// The HMAC-SHA256 of a normalized email under the <c>Identity:EmailHashKey</c> secret: the key for
/// the login throttle and the per-email rate limit. Never reversible without the key.
/// </summary>
public interface IEmailHasher
{
    byte[] Hash(string normalizedEmail);
}

public interface ILoginThrottleStore
{
    Task<LoginThrottleState?> GetAsync(byte[] emailHash, CancellationToken cancellationToken);

    Task SaveAsync(byte[] emailHash, LoginThrottleState state, CancellationToken cancellationToken);

    Task ClearAsync(byte[] emailHash, CancellationToken cancellationToken);

    /// <summary>Deletes rows whose last failure is before <paramref name="lastFailureBefore"/>; returns how many.</summary>
    Task<int> PurgeStaleAsync(DateTimeOffset lastFailureBefore, CancellationToken cancellationToken);
}

/// <summary>The account-email limit: 3 an hour per normalized-email hash (PLAN §10.4).</summary>
public interface IEmailRateLimiter
{
    /// <summary>Throws <see cref="RateLimitedException"/> when the address has had its share this hour.</summary>
    void Acquire(byte[] emailHash);
}

/// <summary>ES256 access tokens (PLAN §10.2).</summary>
public interface IAccessTokenIssuer
{
    IssuedToken Issue(Guid userId, Guid sessionId, DateTimeOffset now);
}

public sealed record IssuedToken(string Token, DateTimeOffset ExpiresAt);

/// <summary>ASP.NET Core Data Protection for short-lived secrets (the refresh grace copy, ADR-0012).</summary>
public interface IRefreshSuccessorProtector
{
    string Protect(string refreshToken);

    /// <summary>The token, or null when the copy can't be read (a lost key, tampering).</summary>
    string? Unprotect(string protectedToken);
}

/// <summary>Email-link tokens (PLAN §10.2): Data-Protected, never stored.</summary>
public interface IEmailLinkTokens
{
    string Create(EmailLinkKind kind, Guid userId, byte[] binding, DateTimeOffset expiresAt);

    /// <summary>The token's contents, or null when it's malformed, tampered with or for another kind.</summary>
    EmailLinkPayload? Read(EmailLinkKind kind, string token);
}

public sealed record EmailLinkPayload(Guid UserId, byte[] Binding, DateTimeOffset ExpiresAt);

/// <summary>A security-relevant event (identity.audit_events). Details hold IDs, enums and counts only, never PII.</summary>
public sealed record AuditEvent(
    string EventType,
    string ActorType,
    Guid? ActorId,
    string? TargetType,
    Guid? TargetId,
    IReadOnlyDictionary<string, string> Details);

public interface IAuditLog
{
    void Add(AuditEvent auditEvent, DateTimeOffset at);
}
