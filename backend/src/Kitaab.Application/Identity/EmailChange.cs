using System.Globalization;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/me/email. <paramref name="Reauth"/> is the endpoint filter's checked grant (purpose change_email).</summary>
public sealed record RequestEmailChangeCommand(Caller Caller, string NewEmail, ReauthGrant? Reauth);

/// <summary>
/// Asking to change the address (PLAN §10.2). Always 202, and the same effects the caller can see, so they
/// can't tell whether the new address has an account (owner's review of push 4):
/// <list type="bullet">
/// <item>The pending request is written in every case (one per account, 24 h; a newer one replaces it).</item>
/// <item>Free: the confirm link goes to the new address. Taken by an account (any state): no link, so it can never
/// be confirmed, and that account's owner is told. Reserved for another account's revert (ADR-0029): no link,
/// and nobody is told.</item>
/// <item>The current address gets a notice naming the typed address: if it wasn't you, reset your password now,
/// which rotates the stamp and so kills the pending link.</item>
/// </list>
/// </summary>
public sealed class RequestEmailChangeHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailChangeStore emailChanges,
    IUsedReauthTokens usedReauth,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<RequestEmailChangeCommand, Done>
{
    public async Task<Done> HandleAsync(RequestEmailChangeCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var newNormalized = IdentityInput.RequireEmail(command.NewEmail, "newEmail");
        var now = time.GetUtcNow();
        var caller = command.Caller;

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByIdForUpdateAsync(caller.UserId, cancellationToken).ConfigureAwait(false)
                      ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);
        if (string.Equals(newNormalized, account.NormalizedEmail, StringComparison.Ordinal))
        {
            // The caller's own address: nothing to hide from them.
            throw new DomainRuleException(IdentityErrorCodes.EmailUnchanged, "That's already the address.") { Field = "newEmail" };
        }

        emailLimiter.Acquire(emailHasher.Hash(newNormalized));
        await ReauthUse.ConsumeAsync(usedReauth, command.Reauth, caller, ReauthPurpose.ChangeEmail, now, cancellationToken).ConfigureAwait(false);

        // The request is written in every case (same row, same effect on an older request's link), and the notice
        // always names what the caller typed, so nothing in the caller's own inbox says whether the address is
        // taken (owner's review of push 4). Only a free address gets the confirm link; a taken one can never be
        // confirmed. An address reserved for another account's revert counts as taken, and its account isn't told.
        var holder = await accounts.FindByEmailAsync(newNormalized, cancellationToken).ConfigureAwait(false);
        var taken = holder is not null
                    || await emailChanges.IsReservedForAnotherAsync(newNormalized, account.Id, now, cancellationToken).ConfigureAwait(false);
        var request = new EmailChangeRequest(
            Guid.CreateVersion7(now), account.Id, command.NewEmail, newNormalized, now, now + EmailLinks.LifetimeOf(EmailLinkKind.ChangeEmail));
        await emailChanges.ReplaceRequestAsync(request, cancellationToken).ConfigureAwait(false);
        if (!taken)
        {
            outbox.Add(new EmailMessage(EmailMessageType.EmailChangeVerify, account.Id, EmailChangeId: request.Id));
        }
        else if (holder is { DeactivatedAt: null })
        {
            // Only an active holder is told (owner's review of 2B2 push 3): a deactivated one would never be sent the
            // email (IdentityEmailContent), and its row isn't locked here, so the row could outlive a purge of the
            // holder with the real ID in it. Locking the holder's row too could deadlock two accounts changing to each
            // other's addresses. Nothing the caller sees changes: the same 202, notice, request row and audit.
            outbox.Add(new EmailMessage(EmailMessageType.EmailChangeAddressTaken, holder.Id));
        }

        outbox.Add(new EmailMessage(EmailMessageType.EmailChangeRequested, account.Id, EmailChangeId: request.Id));
        audit.Add(
            new AuditEvent(
                AuditEvents.EmailChangeRequested, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["address_taken"] = taken ? "true" : "false" }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>
/// POST /v1/me/email/confirm: the link's user ID and token, from the website or the app. <paramref name="SignedIn"/>
/// is the caller when a valid access token came with it (missing or invalid is no caller, never a 401).
/// </summary>
public sealed record ConfirmEmailChangeCommand(Guid UserId, string Token, Caller? SignedIn = null);

/// <summary>
/// Confirms a pending change (PLAN §10.2), under both addresses' locks and then the account's row lock
/// (<see cref="IAddressLocks"/>'s order): the new address (verified), a new
/// stamp, the request deleted, the change recorded for the 7-day revert (ADR-0029), and the email-changed
/// notice with the revert link to the OLD address. Every Google link of the account loses its inbox proof:
/// unproven ones are removed, and the rest are marked unproven, because any proof was for the old address
/// (owner's review of push 3). A confirm signed in to the same account clears
/// <see cref="Account.PasswordUnconfirmed"/> (2A's verify rule) but never proves a Google link: the session
/// may have come from the password. Other sessions aren't ended.
/// </summary>
public sealed class ConfirmEmailChangeHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailChangeStore emailChanges,
    IAddressLocks addressLocks,
    IExternalLoginStore logins,
    IEmailLinkTokens linkTokens,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<ConfirmEmailChangeCommand, Done>
{
    public async Task<Done> HandleAsync(ConfirmEmailChangeCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        var payload = string.IsNullOrEmpty(command.Token) ? null : linkTokens.Read(EmailLinkKind.ChangeEmail, command.Token);
        if (payload is null || payload.UserId != command.UserId || now >= payload.ExpiresAt)
        {
            throw EmailLinkCheck.Invalid();
        }

        try
        {
            await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);

            // Lock order (IAddressLocks): read both addresses without a lock, lock them, then lock the row and
            // check that neither the account's address nor the request changed while this waited.
            var unlocked = await accounts.FindByIdAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            var seen = await emailChanges.FindRequestAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            if (unlocked is null || seen is null)
            {
                throw EmailLinkCheck.Invalid();
            }

            await addressLocks.LockAsync([seen.NewNormalizedEmail, unlocked.NormalizedEmail], cancellationToken).ConfigureAwait(false);
            var account = await accounts.FindByIdForUpdateAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            var pending = await emailChanges.FindRequestAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            if (account is not { DeactivatedAt: null } || pending is null || now >= pending.ExpiresAt
                || !string.Equals(account.NormalizedEmail, unlocked.NormalizedEmail, StringComparison.Ordinal)
                || pending.Id != seen.Id || !string.Equals(pending.NewNormalizedEmail, seen.NewNormalizedEmail, StringComparison.Ordinal)
                || !EmailLinkBinding.Matches(payload.Binding, account.SecurityStamp, pending.NewNormalizedEmail))
            {
                throw EmailLinkCheck.Invalid();
            }

            var request = pending;
            if (await accounts.FindByEmailAsync(request.NewNormalizedEmail, cancellationToken).ConfigureAwait(false) is not null
                || await emailChanges.IsReservedForAnotherAsync(request.NewNormalizedEmail, account.Id, now, cancellationToken).ConfigureAwait(false))
            {
                throw new UniqueViolationException(IdentityConstraints.UsersNormalizedEmail, new InvalidOperationException("The address was taken."));
            }

            var change = new EmailChangeRecord(
                Guid.CreateVersion7(now), account.Id, account.Email, account.NormalizedEmail, SecurityStamps.Create(), now,
                now + EmailLinks.LifetimeOf(EmailLinkKind.RevertEmailChange));
            var confirmPassword = command.SignedIn is { } caller && caller.UserId == account.Id;
            await accounts.ChangeEmailAsync(account.Id, request.NewEmail, request.NewNormalizedEmail, SecurityStamps.Create(), confirmPassword, cancellationToken)
                .ConfigureAwait(false);
            emailChanges.AddChange(change);
            await emailChanges.DeleteRequestAsync(account.Id, cancellationToken).ConfigureAwait(false);
            var removed = await logins.RemoveUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);
            var demoted = await logins.MarkInboxUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);

            outbox.Add(new EmailMessage(EmailMessageType.EmailChanged, account.Id, EmailChangeId: change.Id));
            audit.Add(
                new AuditEvent(
                    AuditEvents.EmailChanged, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                    new Dictionary<string, string>(StringComparer.Ordinal)
                    {
                        ["password_confirmed"] = confirmPassword ? "true" : "false",
                        ["google_links_removed"] = removed.Count.ToString(CultureInfo.InvariantCulture),
                        ["google_links_unproven"] = demoted.ToString(CultureInfo.InvariantCulture),
                    }),
                now);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            return default;
        }
        catch (UniqueViolationException taken) when (taken.Constraint == IdentityConstraints.UsersNormalizedEmail)
        {
            // Another account got the address after the request: the confirmer holds that inbox's link, so saying
            // so reveals nothing to them. The request goes.
            await using var cleanup = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
            await emailChanges.DeleteRequestAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            await cleanup.CommitAsync(cancellationToken).ConfigureAwait(false);
            throw new ConflictException(AuthCodes.EmailAddressTaken);
        }
    }
}

/// <summary>POST /v1/me/email/revert: the "this wasn't me" link's user ID and token, from the old address (ADR-0029).</summary>
public sealed record RevertEmailChangeCommand(Guid UserId, string Token);

/// <summary>
/// Reverts a confirmed change within 7 days (ADR-0029): the old address back (verified), the password and
/// every Google link removed (whoever changed the address may have set or linked them), every session ended,
/// a new stamp, the account's change records and any pending request deleted, and a password-reset link
/// sent to the restored address, which then is the only way in. The link is bound to the change's own
/// random stamp and the old address, so a later password change can't kill it.
/// <para>
/// It also works on a deactivated account until its <c>purge_after</c>, and then cancels the deletion (owner, 2B2
/// item 1), sending <see cref="EmailMessageType.AccountDeletionCancelled"/> (with the reset link) instead. A restore
/// by "Keep my account" keeps the change records, so this still wins after one.
/// </para>
/// </summary>
public sealed class RevertEmailChangeHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IEmailChangeStore emailChanges,
    IAddressLocks addressLocks,
    IExternalLoginStore logins,
    IEmailLinkTokens linkTokens,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<RevertEmailChangeCommand, Done>
{
    public async Task<Done> HandleAsync(RevertEmailChangeCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        var payload = string.IsNullOrEmpty(command.Token) ? null : linkTokens.Read(EmailLinkKind.RevertEmailChange, command.Token);
        if (payload is null || payload.UserId != command.UserId || now >= payload.ExpiresAt)
        {
            throw EmailLinkCheck.Invalid();
        }

        try
        {
            await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);

            // Lock order (IAddressLocks): find the record and the current address without a lock, lock both
            // addresses, then lock the row and check that the address and the record are still the same.
            var unlocked = await accounts.FindByIdAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            var seen = unlocked is null ? null : await MatchAsync(unlocked.Id, payload, now, cancellationToken).ConfigureAwait(false);
            if (unlocked is null || seen is null)
            {
                throw EmailLinkCheck.Invalid();
            }

            await addressLocks.LockAsync([seen.OldNormalizedEmail, unlocked.NormalizedEmail], cancellationToken).ConfigureAwait(false);
            var account = await accounts.FindByIdForUpdateAsync(command.UserId, cancellationToken).ConfigureAwait(false);
            var match = account is null ? null : await MatchAsync(account.Id, payload, now, cancellationToken).ConfigureAwait(false);

            // A deactivated account is reverted too while it can still be brought back, and the revert cancels its
            // deletion (owner, 2B2 item 1): whoever changed the address may have deleted the account so that the
            // "Keep my account" link goes to them. From purge_after on it's refused, whether or not the purge ran
            // (checked with the row locked, so the purge, which locks it too, can't apply as well).
            var deletionPending = account is { DeactivatedAt: not null };
            if (account is null
                || (deletionPending && !AccountDeletion.IsRecoverable(account.DeactivatedAt, account.PurgeAfter, time.GetUtcNow()))
                || match is null || match.Id != seen.Id
                || !string.Equals(account.NormalizedEmail, unlocked.NormalizedEmail, StringComparison.Ordinal))
            {
                throw EmailLinkCheck.Invalid();
            }

            var holder = await accounts.FindByEmailAsync(match.OldNormalizedEmail, cancellationToken).ConfigureAwait(false);
            if (holder is not null && holder.Id != account.Id)
            {
                throw new ConflictException(AuthCodes.EmailAddressTaken);
            }

            await accounts.RevertEmailAsync(account.Id, match.OldEmail, match.OldNormalizedEmail, SecurityStamps.Create(), cancellationToken).ConfigureAwait(false);
            if (deletionPending)
            {
                await accounts.ReactivateAsync(account.Id, cancellationToken).ConfigureAwait(false);
            }

            var unlinked = await logins.RemoveAllAsync(account.Id, cancellationToken).ConfigureAwait(false);
            var ended = await sessions.EndAllAsync(account.Id, except: null, SessionEndReason.EmailReverted, now, cancellationToken).ConfigureAwait(false);
            await emailChanges.DeleteChangesAsync(account.Id, cancellationToken).ConfigureAwait(false);
            await emailChanges.DeleteRequestAsync(account.Id, cancellationToken).ConfigureAwait(false);

            // The reset link is the only way back in; after a cancelled deletion its email says so too.
            outbox.Add(new EmailMessage(deletionPending ? EmailMessageType.AccountDeletionCancelled : EmailMessageType.PasswordResetLink, account.Id));
            audit.Add(
                new AuditEvent(
                    AuditEvents.EmailReverted, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                    new Dictionary<string, string>(StringComparer.Ordinal)
                    {
                        ["sessions_ended"] = ended.ToString(CultureInfo.InvariantCulture),
                        ["google_links_removed"] = unlinked.ToString(CultureInfo.InvariantCulture),
                        ["deletion_cancelled"] = deletionPending ? "true" : "false",
                    }),
                now);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            return default;
        }
        catch (UniqueViolationException taken) when (taken.Constraint == IdentityConstraints.UsersNormalizedEmail)
        {
            throw new ConflictException(AuthCodes.EmailAddressTaken);
        }
    }

    /// <summary>The unexpired change record the link is bound to, if any.</summary>
    private async Task<EmailChangeRecord?> MatchAsync(Guid userId, EmailLinkPayload payload, DateTimeOffset now, CancellationToken cancellationToken)
    {
        // Every record is checked (constant time each), so the time taken doesn't say which matched.
        EmailChangeRecord? match = null;
        foreach (var change in await emailChanges.ListChangesAsync(userId, cancellationToken).ConfigureAwait(false))
        {
            if (now < change.ExpiresAt && EmailLinkBinding.Matches(payload.Binding, change.RevertStamp, change.OldNormalizedEmail))
            {
                match = change;
            }
        }

        return match;
    }
}
