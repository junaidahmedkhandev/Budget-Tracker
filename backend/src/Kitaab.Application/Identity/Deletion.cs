using System.Globalization;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>DELETE /v1/me. <paramref name="Reauth"/> is the endpoint filter's checked grant (purpose delete_account).</summary>
public sealed record DeleteAccountCommand(Caller Caller, ReauthGrant? Reauth);

/// <summary>
/// Deleting the account (SPEC F37, PLAN §10.2, ADR-0029), in one transaction under the account's row lock (it
/// claims and releases no address, so it takes no address lock):
/// <list type="bullet">
/// <item>deactivated now, purged <see cref="AccountDeletion.PurgeDelay"/> later, with a new stamp: every
/// outstanding email link dies, a previous deletion's "Keep my account" link too;</item>
/// <item>every session ended (<c>account_deactivated</c>), revoking every refresh token and erasing the kept
/// copies;</item>
/// <item>the pending email-change request deleted. The confirmed changes (<c>identity.email_changes</c>) are
/// KEPT: while unexpired they reserve the old address, and their revert link cancels this deletion;</item>
/// <item>the deletion email with the "Keep my account" link, naming the device that deleted it.</item>
/// </list>
/// Verification isn't required: an unverified account can be deleted too.
/// </summary>
public sealed class DeleteAccountHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IEmailChangeStore emailChanges,
    IUsedReauthTokens usedReauth,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<DeleteAccountCommand, Done>
{
    public async Task<Done> HandleAsync(DeleteAccountCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        var caller = command.Caller;

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByIdForUpdateAsync(caller.UserId, cancellationToken).ConfigureAwait(false);
        if (account is not { DeactivatedAt: null })
        {
            // The authentication middleware refused a deactivated account already; this is the guard for a race.
            throw new AuthenticationFailedException(account is null ? AuthCodes.TokenInvalid : AuthCodes.AccountDeactivated);
        }

        await ReauthUse.ConsumeAsync(usedReauth, command.Reauth, caller, ReauthPurpose.DeleteAccount, now, cancellationToken).ConfigureAwait(false);
        await accounts.DeactivateAsync(account.Id, now, AccountDeletion.PurgeAfter(now), SecurityStamps.Create(), cancellationToken).ConfigureAwait(false);
        var ended = await sessions.EndAllAsync(account.Id, except: null, SessionEndReason.AccountDeactivated, now, cancellationToken).ConfigureAwait(false);
        await emailChanges.DeleteRequestAsync(account.Id, cancellationToken).ConfigureAwait(false);

        outbox.Add(new EmailMessage(EmailMessageType.AccountDeletionScheduled, account.Id, SessionId: caller.SessionId));
        audit.Add(
            new AuditEvent(
                AuditEvents.AccountDeletionRequested, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["sessions_ended"] = ended.ToString(CultureInfo.InvariantCulture) }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>POST /v1/auth/account/restore: the "Keep my account" link's user ID and token, and the new password.</summary>
public sealed record RestoreAccountCommand(Guid UserId, string Token, string NewPassword);

/// <summary>
/// "Keep my account" (ADR-0029): brings a deactivated account back before its purge and sets a new password
/// through the emailed link, because whoever deleted it may know the old one.
/// <para>
/// Order (owner, 2B2 item 3): the token first, with no lock, so a bad link costs no HIBP call and no hash and
/// always gets the one <c>token_invalid</c>; then the password policy and HIBP (with a good link, a weak password
/// gets its <c>password_*</c> 400 and the link stays usable); the hash with nothing open; then a short transaction
/// that locks the row and checks everything again with a fresh clock reading.
/// </para>
/// <para>
/// In the transaction: no longer deactivated; the password set through the link (the address verified,
/// <see cref="Account.PasswordUnconfirmed"/> cleared) with a new stamp, so the link is spent; the Google links that
/// aren't inbox-proven removed, as for every emailed-link inbox proof; the login delay cleared; the
/// <c>email_changes</c> rows KEPT, so the old address's revert still wins over a restore by whoever changed the
/// address; the security email.
/// </para>
/// <para>
/// From <see cref="Account.PurgeAfter"/> on it's refused, whether or not the purge has run (<see cref="AccountDeletion.IsRecoverable"/>).
/// The purge locks the row with SKIP LOCKED and checks again, so the two never both apply: a restore holding the
/// row makes the purge skip it, and a purge holding it leaves the restore no row.
/// </para>
/// </summary>
public sealed class RestoreAccountHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IExternalLoginStore logins,
    IEmailLinkTokens linkTokens,
    IPasswordHashing hashing,
    IBreachedPasswords breached,
    IEmailHasher emailHasher,
    ILoginThrottleStore throttle,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<RestoreAccountCommand, Done>
{
    public async Task<Done> HandleAsync(RestoreAccountCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);

        // The token first: every refusal is the same token_invalid, whatever the password.
        var payload = string.IsNullOrEmpty(command.Token) ? null : linkTokens.Read(EmailLinkKind.RestoreAccount, command.Token);
        if (payload is null || payload.UserId != command.UserId)
        {
            throw EmailLinkCheck.Invalid();
        }

        Require(payload, await accounts.FindByIdAsync(command.UserId, cancellationToken).ConfigureAwait(false), time.GetUtcNow());

        var password = PasswordPolicy.Validate(command.NewPassword, "newPassword");
        await IdentityInput.RejectBreachedAsync(breached, password, "newPassword", cancellationToken).ConfigureAwait(false);
        var hash = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var locked = await accounts.FindByIdForUpdateAsync(command.UserId, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        var account = Require(payload, locked, now);

        await accounts.RestoreAsync(account.Id, hash, SecurityStamps.Create(), cancellationToken).ConfigureAwait(false);
        var unlinked = await logins.RemoveUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);
        await throttle.ClearAsync(emailHasher.Hash(account.NormalizedEmail), cancellationToken).ConfigureAwait(false);

        outbox.Add(new EmailMessage(EmailMessageType.AccountRestored, account.Id));
        audit.Add(
            new AuditEvent(
                AuditEvents.AccountRestored, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["google_links_removed"] = unlinked.Count.ToString(CultureInfo.InvariantCulture) }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }

    /// <summary>The account the link still restores at <paramref name="now"/>, or the one token_invalid.</summary>
    private static Account Require(EmailLinkPayload payload, Account? account, DateTimeOffset now)
    {
        if (account is null || now >= payload.ExpiresAt
            || !AccountDeletion.IsRecoverable(account.DeactivatedAt, account.PurgeAfter, now)
            || !EmailLinkBinding.Matches(payload.Binding, account.SecurityStamp, account.NormalizedEmail))
        {
            throw EmailLinkCheck.Invalid();
        }

        return account;
    }
}
