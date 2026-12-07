using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

public sealed class IdentityEmailContent(
    IAccountStore accounts,
    ISessionStore sessions,
    IEmailLinkTokens linkTokens,
    IEmailChangeStore emailChanges,
    TimeProvider time) : IIdentityEmailContent
{
    public async Task<EmailChangeLink?> GetEmailChangeLinkAsync(Guid userId, Guid requestId, CancellationToken cancellationToken)
    {
        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        var request = await emailChanges.FindRequestAsync(userId, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        if (account is not { DeactivatedAt: null } || request is null || request.Id != requestId || now >= request.ExpiresAt)
        {
            return null;
        }

        // Bound to the stamp and the NEW address: a newer request (another address) or any used link makes it fail.
        var expiresAt = now + EmailLinks.LifetimeOf(EmailLinkKind.ChangeEmail);
        var token = linkTokens.Create(EmailLinkKind.ChangeEmail, userId, EmailLinkBinding.Of(account.SecurityStamp, request.NewNormalizedEmail), expiresAt);
        return new EmailChangeLink(request.NewEmail, token);
    }

    public async Task<string?> GetPendingAddressAsync(Guid userId, Guid requestId, CancellationToken cancellationToken)
    {
        var request = await emailChanges.FindRequestAsync(userId, cancellationToken).ConfigureAwait(false);
        return request is not null && request.Id == requestId ? request.NewEmail : null;
    }

    public async Task<string?> GetAddressAsync(Guid userId, CancellationToken cancellationToken) =>
        (await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false))?.Email;

    public async Task<EmailChangedNotice?> GetEmailChangedNoticeAsync(Guid userId, Guid changeId, CancellationToken cancellationToken)
    {
        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        var change = await emailChanges.FindChangeAsync(changeId, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        if (account is null || change is null || change.UserId != userId || now >= change.ExpiresAt)
        {
            return null;
        }

        // Bound to the change's own random stamp and the old address, never to the account's stamp: a later
        // password change can't kill the owner's way back (ADR-0029). It lasts until the change record goes.
        var token = linkTokens.Create(
            EmailLinkKind.RevertEmailChange, userId, EmailLinkBinding.Of(change.RevertStamp, change.OldNormalizedEmail), change.ExpiresAt);
        return new EmailChangedNotice(change.OldEmail, account.Email, token);
    }

    public async Task<EmailRecipient?> GetRecipientAsync(Guid userId, CancellationToken cancellationToken)
    {
        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        return account is { DeactivatedAt: null } ? new EmailRecipient(account.Email, account.Locale) : null;
    }

    public async Task<string?> CreateLinkTokenAsync(EmailLinkKind kind, Guid userId, CancellationToken cancellationToken)
    {
        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        if (account is not { DeactivatedAt: null })
        {
            return null;
        }

        var expiresAt = time.GetUtcNow() + EmailLinks.LifetimeOf(kind);
        return linkTokens.Create(kind, account.Id, EmailLinkBinding.Of(account.SecurityStamp, account.NormalizedEmail), expiresAt);
    }

    public async Task<SignInDevice?> GetSignInDeviceAsync(Guid sessionId, CancellationToken cancellationToken)
    {
        var session = await sessions.FindAsync(sessionId, cancellationToken).ConfigureAwait(false);
        return session is null ? null : new SignInDevice(session.DeviceName, session.Platform, session.CreatedAt);
    }
}

/// <summary>The daily job's work: delete login-throttle rows that no longer count (PLAN §7 retention).</summary>
public sealed record PurgeLoginThrottleCommand;

public sealed class PurgeLoginThrottleHandler(IUnitOfWork unitOfWork, ILoginThrottleStore throttle, TimeProvider time)
    : ICommandHandler<PurgeLoginThrottleCommand, int>
{
    public async Task<int> HandleAsync(PurgeLoginThrottleCommand command, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var purged = await throttle.PurgeStaleAsync(time.GetUtcNow() - LoginThrottle.ResetAfter, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return purged;
    }
}
