namespace Kitaab.Domain.Identity;

/// <summary>What a Google sign-in does (PLAN §10.2 "Google sign-in", owner-approved 2B plan).</summary>
public enum GoogleLinkOutcome
{
    /// <summary>The Google account is already linked: sign in to that account.</summary>
    SignInLinked,

    /// <summary>No account has the address: create one, verified and without a password.</summary>
    Create,

    /// <summary>A verified account with a confirmed password (or none) has the address: link Google to it and sign in.</summary>
    Link,

    /// <summary>
    /// The account with the address is unverified, or its password is unconfirmed: refuse with
    /// <c>409 auth_link_requires_verification</c> and email a reset link to that address (SPEC F2; owner's
    /// 2A review item 10).
    /// </summary>
    RequireVerification,

    /// <summary>The account with the address is already linked to a different Google account: 409 <c>auth_provider_conflict</c>.</summary>
    ProviderConflict,

    /// <summary>
    /// An account has the address, but Google isn't authoritative for it (<see cref="GoogleAuthority"/>):
    /// 409 <c>auth_link_requires_sign_in</c>, nothing sent. Its owner links Google while signed in, after a
    /// password re-auth (POST /v1/me/google).
    /// </summary>
    RequiresSignIn,

    /// <summary>The account is deactivated (deleted, waiting for its purge): 401 <c>auth_account_deactivated</c>.</summary>
    Deactivated,
}

/// <summary>An account as the linking rule sees it.</summary>
/// <param name="Deactivated">The account was deleted and waits for its purge.</param>
/// <param name="EmailConfirmed">The address was verified.</param>
/// <param name="PasswordUnconfirmed">The password was set without proof of the inbox (identity.users.password_unconfirmed).</param>
/// <param name="HasGoogleLogin">The account already has a Google login (any Google account).</param>
public sealed record GoogleLinkCandidate(bool Deactivated, bool EmailConfirmed, bool PasswordUnconfirmed, bool HasGoogleLogin);

/// <summary>
/// When Google is authoritative for an address (PLAN §10.2, owner-approved after push 2's review). Google's
/// "Verify the Google ID token" page: Google is authoritative for a Gmail address, and for a Google
/// Workspace account (<c>email_verified</c> true and <c>hd</c> set). Otherwise <c>email_verified</c> may only
/// mean Google verified the address when the Google account was made, and the inbox may have changed hands.
/// </summary>
public static class GoogleAuthority
{
    private static readonly string[] GmailDomains = ["gmail.com", "googlemail.com"];

    /// <summary>
    /// True when the domain (after the last <c>@</c> of the normalized address) is exactly <c>gmail.com</c>
    /// or <c>googlemail.com</c>, or when <paramref name="hostedDomain"/> (the token's <c>hd</c>) is non-empty
    /// and equals that domain. Comparisons ignore case. Subdomains and look-alikes aren't authoritative.
    /// </summary>
    public static bool IsAuthoritative(string normalizedEmail, string? hostedDomain)
    {
        ArgumentNullException.ThrowIfNull(normalizedEmail);
        var at = normalizedEmail.LastIndexOf('@');
        if (at < 0 || at == normalizedEmail.Length - 1)
        {
            return false;
        }

        var domain = normalizedEmail[(at + 1)..];
        return GmailDomains.Any(gmail => string.Equals(domain, gmail, StringComparison.OrdinalIgnoreCase))
               || (!string.IsNullOrEmpty(hostedDomain) && string.Equals(domain, hostedDomain, StringComparison.OrdinalIgnoreCase));
    }
}

/// <summary>
/// The Google linking rule (PLAN §10.2). Accounts are found by Google's <c>sub</c> first, never by the
/// address alone: a <c>sub</c> that is already linked signs in to its account, even when Google's address
/// now belongs to a different account (that account isn't touched). Only without a linked <c>sub</c> is the
/// address used, and then linking needs proof that the account's owner controls the inbox and the password.
/// </summary>
public static class GoogleLinking
{
    /// <summary>The login provider name in identity.user_logins.</summary>
    public const string Provider = "Google";

    /// <param name="linkedBySub">The account the token's <c>sub</c> is linked to, if any.</param>
    /// <param name="byEmail">The account with the token's address (looked up only when <paramref name="linkedBySub"/> is null).</param>
    /// <param name="authoritative">Google is authoritative for the token's address (<see cref="GoogleAuthority.IsAuthoritative"/>).</param>
    public static GoogleLinkOutcome Decide(GoogleLinkCandidate? linkedBySub, GoogleLinkCandidate? byEmail, bool authoritative)
    {
        if (linkedBySub is not null)
        {
            return linkedBySub.Deactivated ? GoogleLinkOutcome.Deactivated : GoogleLinkOutcome.SignInLinked;
        }

        if (byEmail is null)
        {
            return GoogleLinkOutcome.Create;
        }

        if (!authoritative)
        {
            // Google may have verified the address years ago; the inbox may have changed hands since. The
            // answer is the same whatever the account's state (deactivated, linked elsewhere, unverified), so
            // it says nothing about that account to someone who may only have held the address once (owner's
            // review of push 2b).
            return GoogleLinkOutcome.RequiresSignIn;
        }

        if (byEmail.Deactivated)
        {
            return GoogleLinkOutcome.Deactivated;
        }

        if (byEmail.HasGoogleLogin)
        {
            // One Google identity per account; the account's own Google account isn't this one.
            return GoogleLinkOutcome.ProviderConflict;
        }

        return !byEmail.EmailConfirmed || byEmail.PasswordUnconfirmed
            ? GoogleLinkOutcome.RequireVerification
            : GoogleLinkOutcome.Link;
    }
}
