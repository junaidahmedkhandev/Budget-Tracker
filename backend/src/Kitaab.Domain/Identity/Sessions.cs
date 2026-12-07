namespace Kitaab.Domain.Identity;

/// <summary>Why a session ended (identity.sessions.revoke_reason, PLAN §7).</summary>
public enum SessionEndReason
{
    /// <summary>The user signed out on that device.</summary>
    SignedOut,

    /// <summary>A new sign-in on the same device took its place (one active session per user and device).</summary>
    Replaced,

    /// <summary>The refresh token went unused for 90 days, or the session reached its 365-day limit.</summary>
    Expired,

    /// <summary>Revoked from the sessions list (one, or all others).</summary>
    UserRevoked,

    /// <summary>A refresh token was reused (ADR-0012).</summary>
    RefreshReuse,

    /// <summary>The password was reset, which ends every session.</summary>
    PasswordReset,

    /// <summary>The account was deleted (deactivated).</summary>
    AccountDeactivated,

    /// <summary>The password was changed from a signed-in session, which ends every other session.</summary>
    PasswordChanged,

    /// <summary>Too many wrong passwords on re-authentication from this session (ADR-0028).</summary>
    ReauthFailed,

    /// <summary>An email change was reverted from the old address's link, which ends every session (ADR-0029).</summary>
    EmailReverted,
}

/// <summary>Session rules (PLAN §10.2).</summary>
public static class Sessions
{
    /// <summary>A session ends after this long, used or not; the user then signs in again.</summary>
    public static readonly TimeSpan AbsoluteLifetime = TimeSpan.FromDays(365);

    /// <summary>A refresh token expires after this long without use.</summary>
    public static readonly TimeSpan RefreshIdleLifetime = TimeSpan.FromDays(90);

    public static readonly TimeSpan AccessTokenLifetime = TimeSpan.FromMinutes(15);

    /// <summary>
    /// When a refresh token issued at <paramref name="now"/> expires: 90 days without use, but never after the
    /// session's 365-day limit (owner's 2A review item 7). Used on sign-in and on every rotation.
    /// </summary>
    public static DateTimeOffset RefreshExpiresAt(DateTimeOffset now, DateTimeOffset sessionCreatedAt)
    {
        var idle = now + RefreshIdleLifetime;
        var absolute = sessionCreatedAt + AbsoluteLifetime;
        return idle < absolute ? idle : absolute;
    }

    /// <summary>
    /// True for sessions that ended the way sessions normally end. A device with such a session (or an
    /// active one) for the account skips the login delay (owner, 2A design review). Revoked sessions don't
    /// count, so a stolen phone whose session was revoked gets the delay like anyone else.
    /// </summary>
    public static bool EndedNormally(SessionEndReason reason) =>
        reason is SessionEndReason.SignedOut or SessionEndReason.Replaced or SessionEndReason.Expired;

    /// <summary>The stored form of a reason (snake_case, as in the check constraint).</summary>
    public static string ToStored(SessionEndReason reason) => reason switch
    {
        SessionEndReason.SignedOut => "signed_out",
        SessionEndReason.Replaced => "replaced",
        SessionEndReason.Expired => "expired",
        SessionEndReason.UserRevoked => "user_revoked",
        SessionEndReason.RefreshReuse => "refresh_reuse",
        SessionEndReason.PasswordReset => "password_reset",
        SessionEndReason.AccountDeactivated => "account_deactivated",
        SessionEndReason.PasswordChanged => "password_changed",
        SessionEndReason.ReauthFailed => "reauth_failed",
        SessionEndReason.EmailReverted => "email_reverted",
        _ => throw new ArgumentOutOfRangeException(nameof(reason), reason, null),
    };

    private static readonly Dictionary<string, SessionEndReason> ByStored =
        Enum.GetValues<SessionEndReason>().ToDictionary(ToStored, r => r, StringComparer.Ordinal);

    /// <summary>Every reason's stored form (for the check constraint).</summary>
    public static IReadOnlyList<string> StoredReasons { get; } = [.. ByStored.Keys];

    public static SessionEndReason FromStored(string stored) =>
        ByStored.TryGetValue(stored, out var reason)
            ? reason
            : throw new ArgumentOutOfRangeException(nameof(stored), stored, "Unknown session end reason.");
}
