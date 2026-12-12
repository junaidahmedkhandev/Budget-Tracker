namespace Kitaab.Application.Notifications.Contracts;

/// <summary>The emails the outbox can send (PLAN §3.3). Each payload holds IDs only: never an address or a token.</summary>
public enum EmailMessageType
{
    /// <summary>A link to verify the account's address (token generated at send time).</summary>
    VerifyEmail,

    /// <summary>Someone tried to register with an address that already has a verified account.</summary>
    AlreadyRegistered,

    /// <summary>A link to reset the password (token generated at send time).</summary>
    PasswordResetLink,

    /// <summary>
    /// Someone registered an address that already has an unverified account: a link to set the password
    /// (a reset link, 1 hour), so the inbox owner takes the account over from whoever started it (owner's
    /// 2A review item 1).
    /// </summary>
    FinishSignUp,

    /// <summary>Security: a sign-in on a device this account hasn't used before.</summary>
    NewSignIn,

    /// <summary>Security: the password was reset and every session ended.</summary>
    PasswordWasReset,

    /// <summary>
    /// Google sign-in was refused for an account whose address is unverified or whose password is
    /// unconfirmed: a link to set the password (a reset link, 1 hour), after which Google links (PLAN §10.2).
    /// </summary>
    GoogleLinkReset,

    /// <summary>Security: a Google account was linked to this account.</summary>
    GoogleLinked,

    /// <summary>
    /// The verify link for an account created through Google where Google isn't authoritative for the
    /// address: it says the link works only in the signed-in app, because a verify from the website won't
    /// count (PLAN §10.2). Same link and lifetime as <see cref="VerifyEmail"/>.
    /// </summary>
    VerifyEmailInApp,

    /// <summary>Security: the password was changed from a signed-in device; every other device was signed out.</summary>
    PasswordChanged,

    /// <summary>Security: a password was added to an account that had none; every other device was signed out.</summary>
    PasswordAdded,

    /// <summary>Security: Google sign-in was removed from this account; every other device was signed out.</summary>
    GoogleUnlinked,

    /// <summary>
    /// To the NEW address of a pending email change (<c>EmailChangeId</c> = the request): the link to confirm it
    /// (24 h). An older email whose request was replaced finds nothing and is skipped.
    /// </summary>
    EmailChangeVerify,

    /// <summary>
    /// To the CURRENT address when a change is asked for, naming the address typed (from the request, which is
    /// written whether or not the address is taken): if it wasn't you, reset your password now.
    /// </summary>
    EmailChangeRequested,

    /// <summary>To an address that already has an account (that account's own), when someone asks to move another account to it.</summary>
    EmailChangeAddressTaken,

    /// <summary>
    /// To the OLD address after a change is confirmed (<c>EmailChangeId</c> = the change): the new address, and a
    /// 7-day "this wasn't me" link that reverts it (ADR-0029).
    /// </summary>
    EmailChanged,

    /// <summary>
    /// To a deactivated account's address (F37, ADR-0029): when it will be purged, the device that deleted it
    /// (<c>SessionId</c>; left out when register or forgot resent it), and the "Keep my account" link, which
    /// lasts until the purge. Sent only while the account is still deactivated.
    /// </summary>
    AccountDeletionScheduled,

    /// <summary>Security: the account was restored through "Keep my account", with a new password.</summary>
    AccountRestored,

    /// <summary>
    /// To the restored address after an email-change revert cancelled a pending deletion (ADR-0029): the
    /// deletion is cancelled, and a password-reset link (1 hour), which is the only way back in.
    /// </summary>
    AccountDeletionCancelled,
}

/// <param name="Type">What to send.</param>
/// <param name="UserId">The recipient account; its current address and language are read at send time.</param>
/// <param name="SessionId">
/// For <see cref="EmailMessageType.NewSignIn"/> and <see cref="EmailMessageType.AccountDeletionScheduled"/>: the
/// session whose device is named.
/// </param>
/// <param name="EmailChangeId">For the email-change emails: the pending request or the confirmed change.</param>
public sealed record EmailMessage(EmailMessageType Type, Guid UserId, Guid? SessionId = null, Guid? EmailChangeId = null);

/// <summary>
/// The transactional outbox. A message added here is written in the caller's transaction and sent at
/// least once after it commits; nothing is sent if the transaction rolls back.
/// </summary>
public interface IOutbox
{
    void Add(EmailMessage message);
}
