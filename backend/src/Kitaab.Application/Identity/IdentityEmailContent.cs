using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

public sealed class IdentityEmailContent(
    IAccountStore accounts,
    ISessionStore sessions,
    IEmailLinkTokens linkTokens,
    TimeProvider time) : IIdentityEmailContent
{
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
