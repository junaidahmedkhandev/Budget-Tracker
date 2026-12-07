using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>
/// An account as the handlers see it (identity.users). <see cref="PasswordUnconfirmed"/> is true while the
/// password was set without proof that its setter controls the inbox (registration with the address
/// unverified): only an emailed link (reset, finish sign-up), or a verify made while signed in to this
/// account, clears it (PLAN §10.2, owner's 2A review item 10).
/// </summary>
public sealed record Account(
    Guid Id,
    string Email,
    string NormalizedEmail,
    bool EmailConfirmed,
    string? PasswordHash,
    string SecurityStamp,
    string Locale,
    DateTimeOffset? DeactivatedAt,
    bool PasswordUnconfirmed,
    DateTimeOffset CreatedAt = default);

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

    /// <summary>Finds an account and locks its row until the transaction ends (an email link is used once, PLAN §10.2).</summary>
    Task<Account?> FindByIdForUpdateAsync(Guid id, CancellationToken cancellationToken);

    void Add(Account account, DateTimeOffset createdAt);

    /// <summary>
    /// Marks the address verified and replaces the security stamp, ending every outstanding email link.
    /// <paramref name="confirmPassword"/> also clears <see cref="Account.PasswordUnconfirmed"/>.
    /// </summary>
    Task ConfirmEmailAsync(Guid id, string newSecurityStamp, bool confirmPassword, CancellationToken cancellationToken);

    /// <summary>
    /// Sets a password through an emailed link: a new hash and security stamp, and
    /// <see cref="Account.PasswordUnconfirmed"/> cleared; <paramref name="confirmEmail"/> also verifies the address.
    /// </summary>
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

    /// <summary>
    /// Erases the copy kept by the token whose successor is <paramref name="successorId"/>: the successor is
    /// being used, so its predecessor can no longer return it (ADR-0012 clarifications).
    /// </summary>
    Task ClearPredecessorCopyAsync(Guid successorId, CancellationToken cancellationToken);

    /// <summary>Erases the kept successor copies whose grace window ended before <paramref name="consumedBefore"/>.</summary>
    Task<int> EraseSuccessorCopiesAsync(DateTimeOffset consumedBefore, CancellationToken cancellationToken);
}

/// <summary>
/// Password hashing (Identity's PBKDF2 hasher) behind one concurrency limit (PLAN §10.2). Callers never hold
/// a database transaction while hashing or waiting for a slot.
/// </summary>
public interface IPasswordHashing
{
    /// <summary>Waits for a slot, hashes an NFKC-normalized password, frees the slot. Throws <see cref="RateLimitedException"/> when no slot frees in time.</summary>
    Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken);

    /// <summary>
    /// Waits for a slot and holds it until the returned slot is disposed, so a sign-in can take the slot before
    /// it claims an attempt (a request turned away by the hashing limit never counts as a failed attempt).
    /// Throws <see cref="RateLimitedException"/> when no slot frees in time.
    /// </summary>
    Task<IPasswordHashingSlot> AcquireAsync(CancellationToken cancellationToken);
}

/// <summary>A held hashing slot.</summary>
public interface IPasswordHashingSlot : IDisposable
{
    /// <summary>
    /// Checks a password against a hash. With no hash (unknown email, or an account without a password), it
    /// checks a fixed dummy hash, so the time taken is the same, and fails.
    /// </summary>
    PasswordVerification Verify(string? passwordHash, string normalizedPassword);

    string Hash(string normalizedPassword);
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

    /// <summary>
    /// Claims one sign-in attempt atomically, before the password is checked (PLAN §10.2): in one statement,
    /// if the wait after the last attempt has passed (or the device is known, or the record is stale), the
    /// count goes up (restarting at 1 when stale) and the new state is returned. Null means the caller must
    /// still wait. Commits on its own, outside any transaction.
    /// </summary>
    Task<LoginThrottleState?> TryClaimAttemptAsync(byte[] emailHash, DateTimeOffset now, bool knownDevice, CancellationToken cancellationToken);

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

/// <summary>
/// The identity a valid Google ID token proves: Google's stable account ID and a verified address, and
/// <paramref name="HostedDomain"/> (the <c>hd</c> claim, Google Workspace) when present.
/// </summary>
public sealed record GoogleIdentity(string Subject, string Email, string? HostedDomain = null);

/// <summary>
/// Validates a Google ID token (PLAN §10.2): RS256 with Google's published keys, the issuer, our web
/// client as the audience, one of our Android clients as the authorized party, the lifetime against the
/// injected clock, and a verified address. Never logs the token.
/// </summary>
public interface IGoogleIdTokenValidator
{
    /// <summary>
    /// The token's identity. Throws <see cref="AuthenticationFailedException"/> (<c>auth_social_token_invalid</c>)
    /// when it's invalid, and <see cref="ServiceUnavailableException"/> (<c>auth_provider_unavailable</c>) when
    /// Google's keys can't be had or Google sign-in isn't configured.
    /// </summary>
    Task<GoogleIdentity> ValidateAsync(string idToken, CancellationToken cancellationToken);
}

/// <summary>External sign-in providers linked to accounts (identity.user_logins), keyed by the provider's own user ID.</summary>
public interface IExternalLoginStore
{
    /// <summary>The account this provider key is linked to, if any.</summary>
    Task<Guid?> FindUserAsync(string provider, string providerKey, CancellationToken cancellationToken);

    /// <summary>The account's linked providers, without duplicates.</summary>
    Task<IReadOnlyList<string>> ListProvidersAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>True when the provider key is linked to this account.</summary>
    Task<bool> IsLinkedAsync(Guid userId, string provider, string providerKey, CancellationToken cancellationToken);

    /// <param name="inboxProven">
    /// The link's holder proved control of the account's inbox (identity.user_logins.inbox_proven): Google is
    /// authoritative for the account's address, or a signed-in verify proved it (PLAN §10.2).
    /// </param>
    void Add(Guid userId, string provider, string providerKey, bool inboxProven);

    /// <summary>True when the account has a link whose holder hasn't proved the inbox.</summary>
    Task<bool> HasUnprovenAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>Marks every link of the account as inbox-proven (a verify signed in to this account).</summary>
    Task MarkInboxProvenAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>
    /// Removes the account's links that aren't inbox-proven; returns how many. Run whenever the inbox is
    /// proven through an emailed link (reset, finish sign-up), so whoever linked without that proof is out.
    /// </summary>
    Task<int> RemoveUnprovenAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>Removes every external login of the account; returns how many.</summary>
    Task<int> RemoveAllAsync(Guid userId, CancellationToken cancellationToken);
}
