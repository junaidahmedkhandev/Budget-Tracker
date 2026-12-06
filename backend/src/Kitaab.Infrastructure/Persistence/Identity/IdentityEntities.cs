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
