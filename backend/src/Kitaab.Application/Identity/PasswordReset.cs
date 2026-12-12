using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>
/// POST /v1/auth/password/forgot. Always 202. The per-address limit is taken before the lookup, so it counts
/// the same whatever the address. An active account gets the reset link; a deactivated one a fresh deletion
/// email with a new "Keep my account" link (owner, 2B2 item 7); an address with no account (a reserved one
/// included) nothing.
/// </summary>
public sealed record ForgotPasswordCommand(string Email);

public sealed class ForgotPasswordHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<ForgotPasswordCommand, Done>
{
    public async Task<Done> HandleAsync(ForgotPasswordCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var normalizedEmail = IdentityInput.RequireEmail(command.Email);
        emailLimiter.Acquire(emailHasher.Hash(normalizedEmail));
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);

        // The late-write guard (ADR-0020): an account purged since the read gets nothing written about it. Same 202.
        if (account is not null && !await accounts.LockExistingForKeyShareAsync(account.Id, cancellationToken).ConfigureAwait(false))
        {
            account = null;
        }

        if (account is { DeactivatedAt: null })
        {
            outbox.Add(new EmailMessage(EmailMessageType.PasswordResetLink, account.Id));
            audit.Add(new AuditEvent(AuditEvents.PasswordResetRequested, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, account.Id, new Dictionary<string, string>()), now);
        }
        else if (account is not null)
        {
            // Deactivated: a fresh "Keep my account" link instead of a reset link (owner, 2B2 item 7), with no
            // device line. The dispatcher sends it only while the account can still be brought back.
            outbox.Add(new EmailMessage(EmailMessageType.AccountDeletionScheduled, account.Id));
            audit.Add(
                new AuditEvent(
                    AuditEvents.AccountDeletionEmailResent, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, account.Id,
                    new Dictionary<string, string>(StringComparer.Ordinal) { ["via"] = "forgot" }),
                now);
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>POST /v1/auth/password/reset: the link's user ID and token, and the new password.</summary>
public sealed record ResetPasswordCommand(Guid UserId, string Token, string NewPassword);

/// <summary>
/// Sets the new password (confirming it: the link proves the inbox), verifies the address, rotates the security stamp so the
/// link is spent, ends every session, removes the Google links made without proof of the inbox, clears the login delay for
/// the address, and sends the security email.
/// </summary>
public sealed class ResetPasswordHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IExternalLoginStore logins,
    IEmailLinkTokens linkTokens,
    IPasswordHashing hashing,
    IBreachedPasswords breached,
    IEmailHasher emailHasher,
    ILoginThrottleStore throttle,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<ResetPasswordCommand, Done>
{
    public async Task<Done> HandleAsync(ResetPasswordCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);

        // The password is checked before the token, so a weak password leaves the link usable.
        var password = PasswordPolicy.Validate(command.NewPassword, "newPassword");
        await IdentityInput.RejectBreachedAsync(breached, password, "newPassword", cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();

        // Checked first without a lock, so a bad link costs no hash; then hashed with no transaction or
        // connection open (owner's 2A review item 3); then checked again with the account row locked, inside
        // the short write transaction, so the link stays single-use when two requests race (item 6c).
        await EmailLinkCheck.RequireAsync(
            linkTokens, accounts, EmailLinkKind.ResetPassword, command.UserId, command.Token, now, lockAccount: false, cancellationToken).ConfigureAwait(false);
        var hash = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await EmailLinkCheck.RequireAsync(
            linkTokens, accounts, EmailLinkKind.ResetPassword, command.UserId, command.Token, now, lockAccount: true, cancellationToken).ConfigureAwait(false);
        await accounts.SetPasswordAsync(account.Id, hash, SecurityStamps.Create(), confirmEmail: true, cancellationToken).ConfigureAwait(false);
        var ended = await sessions.EndAllAsync(account.Id, except: null, SessionEndReason.PasswordReset, now, cancellationToken).ConfigureAwait(false);
        // The link proved the inbox: whoever linked Google without that proof is out too (PLAN §10.2).
        var unlinked = await logins.RemoveUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);
        await throttle.ClearAsync(emailHasher.Hash(account.NormalizedEmail), cancellationToken).ConfigureAwait(false);

        outbox.Add(new EmailMessage(EmailMessageType.PasswordWasReset, account.Id));
        audit.Add(
            new AuditEvent(
                AuditEvents.PasswordReset, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal)
                {
                    ["sessions_ended"] = ended.ToString(System.Globalization.CultureInfo.InvariantCulture),
                    ["google_links_removed"] = unlinked.Count.ToString(System.Globalization.CultureInfo.InvariantCulture),
                }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}
