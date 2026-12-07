namespace Kitaab.Domain.Identity;

/// <summary>
/// Stable field codes for identity rules (PLAN §6.11, §10.2). They appear under <c>errors</c> in a
/// <c>400 validation_failed</c> ProblemDetails, and in contracts/test-vectors/auth.
/// </summary>
public static class IdentityErrorCodes
{
    public const string EmailInvalid = "email_invalid";
    public const string PasswordTooShort = "password_too_short";
    public const string PasswordTooLong = "password_too_long";
    public const string PasswordCommon = "password_common";
    public const string PasswordBreached = "password_breached";

    /// <summary>Not valid Unicode (a lone surrogate), so it can't be normalized. No keyboard produces it.</summary>
    public const string PasswordInvalid = "password_invalid";

    /// <summary>An email-link token that is malformed, expired, already used or for someone else: one code for all.</summary>
    public const string TokenInvalid = "token_invalid";

    /// <summary>An email change to the address the account already has.</summary>
    public const string EmailUnchanged = "email_unchanged";

    /// <summary>
    /// A signed-out (website) verify of an account created through Google where Google isn't authoritative
    /// for the address: it works only in the signed-in app (PLAN §10.2). The link stays usable.
    /// </summary>
    public const string VerifyRequiresSignIn = "verify_requires_sign_in";

    /// <summary>A re-auth purpose that doesn't exist.</summary>
    public const string PurposeInvalid = "purpose_invalid";

    /// <summary>A re-auth must carry exactly one of a password or a Google ID token.</summary>
    public const string ReauthOneCredential = "reauth_one_credential";

    /// <summary>Linking Google needs a password re-auth: the Google account isn't linked yet.</summary>
    public const string ReauthPasswordRequired = "reauth_password_required";
}
