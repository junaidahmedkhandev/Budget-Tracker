namespace Kitaab.Domain.Identity;

/// <summary>What a re-authentication token allows (PLAN §10.2, ADR-0028). A token works for its own purpose only.</summary>
public enum ReauthPurpose
{
    /// <summary>POST /v1/me/password: add or change the password.</summary>
    ChangePassword,

    /// <summary>POST /v1/me/email: change the email address.</summary>
    ChangeEmail,

    /// <summary>DELETE /v1/me: delete the account.</summary>
    DeleteAccount,

    /// <summary>POST /v1/me/google: link a Google account while signed in. Password re-auth only (PLAN §10.2).</summary>
    LinkGoogle,

    /// <summary>DELETE /v1/me/google: remove the Google link. Password or Google re-auth.</summary>
    UnlinkGoogle,
}

/// <summary>Re-authentication rules (PLAN §10.2, ADR-0028).</summary>
public static class Reauth
{
    /// <summary>A reauthToken lasts this long, and is single-use.</summary>
    public static readonly TimeSpan TokenLifetime = TimeSpan.FromMinutes(5);

    /// <summary>
    /// Wrong re-auth passwords on one session before that session ends (reason <c>reauth_failed</c>): someone
    /// holding a stolen session gets this many guesses, then needs the password to sign in again.
    /// </summary>
    public const int MaxFailuresPerSession = 5;

    /// <summary>
    /// Whether a Google re-auth may give this purpose. Not for linking Google: the Google account isn't linked
    /// yet, so only the password proves the account (owner's review of push 2).
    /// </summary>
    public static bool AcceptsGoogle(ReauthPurpose purpose) => purpose != ReauthPurpose.LinkGoogle;

    /// <summary>True when the session's wrong re-auth passwords (after counting this one) end it.</summary>
    public static bool EndsSession(int failures) => failures >= MaxFailuresPerSession;

    /// <summary>The stored and wire form (snake_case).</summary>
    public static string ToStored(ReauthPurpose purpose) => purpose switch
    {
        ReauthPurpose.ChangePassword => "change_password",
        ReauthPurpose.ChangeEmail => "change_email",
        ReauthPurpose.DeleteAccount => "delete_account",
        ReauthPurpose.LinkGoogle => "link_google",
        ReauthPurpose.UnlinkGoogle => "unlink_google",
        _ => throw new ArgumentOutOfRangeException(nameof(purpose), purpose, null),
    };

    private static readonly Dictionary<string, ReauthPurpose> ByStored =
        Enum.GetValues<ReauthPurpose>().ToDictionary(ToStored, p => p, StringComparer.Ordinal);

    /// <summary>Every purpose's wire form.</summary>
    public static IReadOnlyList<string> StoredPurposes { get; } = [.. ByStored.Keys];

    public static bool TryParse(string? stored, out ReauthPurpose purpose)
    {
        if (stored is not null && ByStored.TryGetValue(stored, out purpose))
        {
            return true;
        }

        purpose = default;
        return false;
    }
}
