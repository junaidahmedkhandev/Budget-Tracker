using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity.Contracts;

/// <summary>Where and in which language an account's email goes, read at send time.</summary>
public sealed record EmailRecipient(string Address, string Locale);

/// <summary>The device named in a new-sign-in email. The device name is the user's own (from the phone), shown back to them only.</summary>
public sealed record SignInDevice(string DeviceName, string Platform, DateTimeOffset SignedInAt);

/// <summary>
/// What the outbox dispatcher (Notifications) needs from Identity to write an email. Email-link
/// tokens are created here, when the email is sent, from the account's current security stamp and
/// address, and are never stored (PLAN §3.3, §10.2).
/// </summary>
public interface IIdentityEmailContent
{
    /// <summary>The recipient, or null when the account is gone or deactivated (nothing is sent).</summary>
    Task<EmailRecipient?> GetRecipientAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>A new link token for the account's current address, or null when the account is gone or deactivated.</summary>
    Task<string?> CreateLinkTokenAsync(EmailLinkKind kind, Guid userId, CancellationToken cancellationToken);

    Task<SignInDevice?> GetSignInDeviceAsync(Guid sessionId, CancellationToken cancellationToken);
}
