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
    public static GoogleLinkOutcome Decide(GoogleLinkCandidate? linkedBySub, GoogleLinkCandidate? byEmail)
    {
        if (linkedBySub is not null)
        {
            return linkedBySub.Deactivated ? GoogleLinkOutcome.Deactivated : GoogleLinkOutcome.SignInLinked;
        }

        if (byEmail is null)
        {
            return GoogleLinkOutcome.Create;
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
