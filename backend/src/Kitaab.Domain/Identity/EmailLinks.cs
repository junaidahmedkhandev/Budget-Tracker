namespace Kitaab.Domain.Identity;

/// <summary>The kinds of email-link token (PLAN §10.2). Each has its own Data Protection purpose.</summary>
public enum EmailLinkKind
{
    VerifyEmail,
    ChangeEmail,
    ResetPassword,

    /// <summary>"This wasn't me" in the email-changed notice to the old address (ADR-0029).</summary>
    RevertEmailChange,

    /// <summary>
    /// "Keep my account" in the deletion email (ADR-0029): it expires exactly at the account's
    /// <c>purge_after</c>, not after a fixed lifetime, and is created only for a deactivated account.
    /// </summary>
    RestoreAccount,
}

/// <summary>Email-link token rules (PLAN §10.2, owner-approved lifetimes).</summary>
public static class EmailLinks
{
    /// <summary>
    /// How long a link of this kind lasts. A <see cref="EmailLinkKind.RestoreAccount"/> link lasts until the
    /// account's purge (<see cref="AccountDeletion.PurgeDelay"/> after the deletion at most): its expiry is the
    /// account's <c>purge_after</c> itself.
    /// </summary>
    public static TimeSpan LifetimeOf(EmailLinkKind kind) => kind switch
    {
        EmailLinkKind.VerifyEmail => TimeSpan.FromHours(24),
        EmailLinkKind.ChangeEmail => TimeSpan.FromHours(24),
        EmailLinkKind.ResetPassword => TimeSpan.FromHours(1),
        EmailLinkKind.RevertEmailChange => TimeSpan.FromDays(7),
        EmailLinkKind.RestoreAccount => AccountDeletion.PurgeDelay,
        _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, null),
    };
}
