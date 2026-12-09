using Kitaab.Application.Notifications.Contracts;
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
    /// <summary>
    /// The recipient of an email of this type, or null when nothing is to be sent (2B2, owner's change 5):
    /// <list type="bullet">
    /// <item><see cref="EmailMessageType.EmailChanged"/>: whatever the account's state, so a deletion right after a
    /// confirm can't stop the revert link reaching the old address (ADR-0029).</item>
    /// <item><see cref="EmailMessageType.AccountDeletionScheduled"/>: only while the account is still deactivated and
    /// can be brought back, so a restore before the dispatch sends no "will be deleted" email with a dead link.</item>
    /// <item>Every other type: only while the account is active.</item>
    /// </list>
    /// Null too when the account is gone.
    /// </summary>
    Task<EmailRecipient?> GetRecipientAsync(Guid userId, EmailMessageType type, CancellationToken cancellationToken);

    /// <summary>
    /// A new link token for the account's current address, or null when the account is gone or deactivated.
    /// Never for <see cref="EmailLinkKind.RestoreAccount"/>, which has its own path
    /// (<see cref="GetDeletionNoticeAsync"/>).
    /// </summary>
    Task<string?> CreateLinkTokenAsync(EmailLinkKind kind, Guid userId, CancellationToken cancellationToken);

    Task<SignInDevice?> GetSignInDeviceAsync(Guid sessionId, CancellationToken cancellationToken);

    /// <summary>
    /// The pending change's new address and a confirm token bound to the stamp and that address, or null when
    /// the request is gone (replaced, confirmed), expired, or the account is gone or deactivated.
    /// </summary>
    Task<EmailChangeLink?> GetEmailChangeLinkAsync(Guid userId, Guid requestId, CancellationToken cancellationToken);

    /// <summary>The new address of a still-pending request, or null.</summary>
    Task<string?> GetPendingAddressAsync(Guid userId, Guid requestId, CancellationToken cancellationToken);

    /// <summary>A confirmed change's old and new addresses and a 7-day revert token, or null when the change is gone.</summary>
    Task<EmailChangedNotice?> GetEmailChangedNoticeAsync(Guid userId, Guid changeId, CancellationToken cancellationToken);

    /// <summary>
    /// What the deletion email needs: when the account will be purged, the device that deleted it (when
    /// <paramref name="sessionId"/> is given and its session still exists), and a "Keep my account" token
    /// (<see cref="EmailLinkKind.RestoreAccount"/>) bound to the stamp and the address and expiring exactly at
    /// <see cref="Account.PurgeAfter"/>. Null unless the account is deactivated and can still be brought back.
    /// </summary>
    Task<DeletionNotice?> GetDeletionNoticeAsync(Guid userId, Guid? sessionId, CancellationToken cancellationToken);
}

/// <summary>Where an email-change confirmation goes, and its token.</summary>
public sealed record EmailChangeLink(string NewAddress, string Token);

/// <summary>The old address (the recipient), the new one (named in the email), and the revert token.</summary>
public sealed record EmailChangedNotice(string OldAddress, string NewAddress, string RevertToken);

/// <summary>The deletion email's purge time, the deleting device (null when resent from register or forgot), and the restore token.</summary>
public sealed record DeletionNotice(DateTimeOffset PurgeAfter, SignInDevice? DeletedFrom, string RestoreToken);
