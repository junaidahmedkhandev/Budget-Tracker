namespace Kitaab.Domain.Identity;

/// <summary>The kinds of email-link token (PLAN §10.2). Each has its own Data Protection purpose.</summary>
public enum EmailLinkKind
{
    VerifyEmail,
    ChangeEmail,
    ResetPassword,

    /// <summary>"This wasn't me" in the email-changed notice to the old address (ADR-0029).</summary>
    RevertEmailChange,
}

/// <summary>Email-link token rules (PLAN §10.2, owner-approved lifetimes).</summary>
public static class EmailLinks
{
    public static TimeSpan LifetimeOf(EmailLinkKind kind) => kind switch
    {
        EmailLinkKind.VerifyEmail => TimeSpan.FromHours(24),
        EmailLinkKind.ChangeEmail => TimeSpan.FromHours(24),
        EmailLinkKind.ResetPassword => TimeSpan.FromHours(1),
        EmailLinkKind.RevertEmailChange => TimeSpan.FromDays(7),
        _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, null),
    };
}
