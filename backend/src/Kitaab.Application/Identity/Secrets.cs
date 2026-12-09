using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text;

namespace Kitaab.Application.Identity;

/// <summary>Refresh tokens: 256 random bits, base64url; only the SHA-256 is ever stored (PLAN §10.2).</summary>
public static class RefreshTokens
{
    public static string Create() => Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));

    /// <summary>The stored form. A 256-bit random token needs no salt or pepper.</summary>
    public static byte[] Hash(string token)
    {
        ArgumentNullException.ThrowIfNull(token);
        return SHA256.HashData(Encoding.UTF8.GetBytes(token));
    }
}

/// <summary>Security stamps: a new random value whenever an email link is used or the password changes.</summary>
public static class SecurityStamps
{
    public static string Create() => Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
}

/// <summary>
/// What an email-link token is bound to (PLAN §10.2): the account's security stamp and the address the
/// link was sent to. Rotating the stamp (on use) or changing the address makes every earlier token
/// fail, so each token is single-use.
/// </summary>
public static class EmailLinkBinding
{
    public static byte[] Of(string securityStamp, string normalizedAddress)
    {
        ArgumentNullException.ThrowIfNull(securityStamp);
        ArgumentNullException.ThrowIfNull(normalizedAddress);
        return SHA256.HashData(Encoding.UTF8.GetBytes(securityStamp + "\n" + normalizedAddress));
    }

    public static bool Matches(byte[] binding, string securityStamp, string normalizedAddress) =>
        CryptographicOperations.FixedTimeEquals(binding, Of(securityStamp, normalizedAddress));
}

/// <summary>Audit event types and actor types (identity.audit_events).</summary>
public static class AuditEvents
{
    public const string ActorUser = "user";
    public const string ActorSystem = "system";
    public const string TargetUser = "user";
    public const string TargetSession = "session";

    public const string AccountRegistered = "account_registered";
    public const string RegistrationExistingEmail = "registration_existing_email";
    public const string EmailVerified = "email_verified";
    public const string SignInSucceeded = "sign_in_succeeded";
    public const string SignInFailed = "sign_in_failed";
    public const string RefreshReuseDetected = "refresh_reuse_detected";
    public const string SessionRevoked = "session_revoked";
    public const string PasswordResetRequested = "password_reset_requested";
    public const string PasswordReset = "password_reset";
    public const string GoogleLinked = "google_linked";
    public const string GoogleLinkRefused = "google_link_refused";
    public const string GoogleUnlinked = "google_unlinked";
    public const string ReauthSucceeded = "reauth_succeeded";
    public const string ReauthFailed = "reauth_failed";
    public const string PasswordChanged = "password_changed";
    public const string PasswordAdded = "password_added";
    public const string LocaleChanged = "locale_changed";
    public const string EmailChangeRequested = "email_change_requested";
    public const string EmailChanged = "email_changed";
    public const string EmailReverted = "email_reverted";
    public const string AccountDeletionRequested = "account_deletion_requested";
    public const string AccountRestored = "account_restored";

    /// <summary>The purge deleted an account; the target is the pseudonym its audit events now carry (ADR-0020).</summary>
    public const string AccountPurged = "account_purged";

    /// <summary>Register or forgot on a deactivated account sent a fresh "Keep my account" link (2B2 item 7).</summary>
    public const string AccountDeletionEmailResent = "account_deletion_email_resent";
}
