namespace Kitaab.Domain.Identity;

/// <summary>What the server knows about a presented refresh token and its session.</summary>
/// <param name="TokenExpiresAt">90 days after the token was issued (idle expiry).</param>
/// <param name="TokenConsumedAt">When the token was rotated; null while it's unused.</param>
/// <param name="TokenRevoked">The token was revoked with its session.</param>
/// <param name="SuccessorUnused">The token's successor exists and hasn't been used itself.</param>
/// <param name="SuccessorCopyKept">The Data-Protected copy of the successor is still stored.</param>
/// <param name="SessionCreatedAt">The session's start, for the 365-day limit.</param>
/// <param name="SessionEnded">The session was revoked or ended.</param>
/// <param name="SameDevice">The caller's device ID (body and header) is the session's device.</param>
public sealed record RefreshFacts(
    DateTimeOffset TokenExpiresAt,
    DateTimeOffset? TokenConsumedAt,
    bool TokenRevoked,
    bool SuccessorUnused,
    bool SuccessorCopyKept,
    DateTimeOffset SessionCreatedAt,
    bool SessionEnded,
    bool SameDevice);

public enum RefreshDecision
{
    /// <summary>Issue a new pair and consume the presented token.</summary>
    Rotate,

    /// <summary>The previous token again, within 60 s, from the same device, successor unused: return that successor.</summary>
    ReturnSameSuccessor,

    /// <summary>Reuse (after the window, from another device, or after the successor was used): revoke the session.</summary>
    ReuseDetected,

    /// <summary>The session was revoked or ended: <c>auth_session_revoked</c>.</summary>
    SessionEnded,

    /// <summary>The token or the session is past its lifetime: <c>auth_refresh_invalid</c>; the user signs in again.</summary>
    Expired,
}

/// <summary>
/// Refresh rotation with the 60-second same-device grace (ADR-0012 and its clarifications). The
/// window is exactly 60 s, whatever is still stored.
/// </summary>
public static class RefreshRotation
{
    public static readonly TimeSpan GraceWindow = TimeSpan.FromSeconds(60);

    public static RefreshDecision Decide(RefreshFacts facts, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(facts);

        if (facts.SessionEnded || facts.TokenRevoked)
        {
            return RefreshDecision.SessionEnded;
        }

        // Someone else's device presenting this session's token is theft, whatever the token's state.
        if (!facts.SameDevice)
        {
            return RefreshDecision.ReuseDetected;
        }

        if (now - facts.SessionCreatedAt >= Sessions.AbsoluteLifetime)
        {
            return RefreshDecision.Expired;
        }

        if (facts.TokenConsumedAt is not { } consumedAt)
        {
            return now >= facts.TokenExpiresAt ? RefreshDecision.Expired : RefreshDecision.Rotate;
        }

        var withinGrace = now - consumedAt <= GraceWindow;
        return withinGrace && facts.SuccessorUnused && facts.SuccessorCopyKept
            ? RefreshDecision.ReturnSameSuccessor
            : RefreshDecision.ReuseDetected;
    }

    /// <summary>The kept copy of a successor may be erased once its grace window has passed.</summary>
    public static bool SuccessorCopyExpired(DateTimeOffset consumedAt, DateTimeOffset now) => now - consumedAt > GraceWindow;
}
