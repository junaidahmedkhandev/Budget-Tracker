using Microsoft.AspNetCore.Identity;

namespace Kitaab.Infrastructure.Persistence.Identity;

/// <summary>
/// identity.users (PLAN §7): ASP.NET Core Identity's user (SPEC F2) with our columns. Identity's
/// <c>PasswordHasher</c> hashes the password; the handlers write through EF in one transaction rather than
/// through <c>UserManager</c>, which saves on its own (PLAN §10.2).
/// </summary>
public sealed class User : IdentityUser<Guid>
{
    public string Locale { get; set; } = "en";

    /// <summary>
    /// True while the password was set without proof that its setter controls the inbox (PLAN §10.2): set at
    /// registration; cleared by a password set through an emailed link, or a verify made while signed in to
    /// this account. In 2B, Google won't link to an account while it's true.
    /// </summary>
    public bool PasswordUnconfirmed { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? LastSignInAt { get; set; }

    public DateTimeOffset? DeactivatedAt { get; set; }

    public DateTimeOffset? PurgeAfter { get; set; }
}

/// <summary>
/// identity.user_logins: Identity's external login, with whether its holder proved control of the account's
/// inbox (PLAN §10.2): Google is authoritative for the account's address, or a signed-in verify proved it.
/// Links without that proof are removed whenever the inbox is proven through an emailed link.
/// </summary>
public sealed class UserLogin : IdentityUserLogin<Guid>
{
    public bool InboxProven { get; set; }
}

/// <summary>identity.sessions: one sign-in on one device.</summary>
public sealed class SessionEntity
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public Guid DeviceId { get; set; }

    /// <summary>The phone's own name (from the app), shown to the user in the sessions list and the new-sign-in email.</summary>
    public required string DeviceName { get; set; }

    public required string Platform { get; set; }

    public required string AppVersion { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset LastSeenAt { get; set; }

    public DateTimeOffset? RevokedAt { get; set; }

    /// <summary>Why the session ended (Kitaab.Domain.Identity.Sessions stored forms); null while active.</summary>
    public string? RevokeReason { get; set; }

    /// <summary>Wrong re-auth passwords on this session since its last successful re-auth (ADR-0028).</summary>
    public int ReauthFailures { get; set; }
}

/// <summary>
/// identity.email_change_requests: one pending change per account (PLAN §10.2). A newer request replaces
/// it. The confirmation link is bound to the security stamp and <see cref="NewNormalizedEmail"/>.
/// </summary>
public sealed class EmailChangeRequestEntity
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public required string NewEmail { get; set; }

    public required string NewNormalizedEmail { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }
}

/// <summary>
/// identity.email_changes: a confirmed change, kept 7 days so its old address can revert it (ADR-0029).
/// The revert link is bound to <see cref="RevertStamp"/> (random, per change) and the old address, not to
/// the account's security stamp: changing the password after the change can't kill the owner's way back.
/// </summary>
public sealed class EmailChangeEntity
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public required string OldEmail { get; set; }

    public required string OldNormalizedEmail { get; set; }

    public required string RevertStamp { get; set; }

    public DateTimeOffset ChangedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }
}

/// <summary>identity.used_reauth_tokens: each reauthToken's <c>jti</c> once used (single use, ADR-0028).</summary>
public sealed class UsedReauthTokenEntity
{
    public Guid Jti { get; set; }

    public Guid SessionId { get; set; }

    public DateTimeOffset UsedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }
}

/// <summary>identity.refresh_tokens: only the SHA-256 of each token (PLAN §10.2, ADR-0012).</summary>
public sealed class RefreshTokenEntity
{
    public Guid Id { get; set; }

    public Guid SessionId { get; set; }

    public required byte[] TokenHash { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    public DateTimeOffset? ConsumedAt { get; set; }

    public Guid? SuccessorId { get; set; }

    /// <summary>The successor token, Data-Protected, kept for the 60-second grace and then erased (ADR-0012).</summary>
    public string? SuccessorProtected { get; set; }

    public DateTimeOffset? RevokedAt { get; set; }
}

/// <summary>identity.login_throttle: failures per normalized-email HMAC (PLAN §7, §10.2). No email, no account ID.</summary>
public sealed class LoginThrottleEntity
{
    public required byte[] EmailHash { get; set; }

    public int Failures { get; set; }

    public DateTimeOffset LastFailureAt { get; set; }
}

/// <summary>identity.audit_events (PLAN §7). <see cref="Details"/> holds IDs, enums and counts only.</summary>
public sealed class AuditEventEntity
{
    public long Id { get; set; }

    public DateTimeOffset OccurredAt { get; set; }

    public required string ActorType { get; set; }

    public Guid? ActorId { get; set; }

    public required string EventType { get; set; }

    public string? TargetType { get; set; }

    public Guid? TargetId { get; set; }

    /// <summary>JSON object (jsonb).</summary>
    public required string Details { get; set; }

    public string? CorrelationId { get; set; }
}
