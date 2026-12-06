using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/email/verify: the link's user ID and token, posted by the website or the app.</summary>
public sealed record VerifyEmailCommand(Guid UserId, string Token);

public sealed class VerifyEmailHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailLinkTokens linkTokens,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<VerifyEmailCommand, Done>
{
    public async Task<Done> HandleAsync(VerifyEmailCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await EmailLinkCheck.RequireAsync(
            linkTokens, accounts, EmailLinkKind.VerifyEmail, command.UserId, command.Token, now, cancellationToken).ConfigureAwait(false);

        await accounts.ConfirmEmailAsync(account.Id, SecurityStamps.Create(), cancellationToken).ConfigureAwait(false);
        audit.Add(new AuditEvent(AuditEvents.EmailVerified, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id, new Dictionary<string, string>()), now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>POST /v1/auth/email/resend. Always 202.</summary>
public sealed record ResendVerificationCommand(string Email);

public sealed class ResendVerificationHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox) : ICommandHandler<ResendVerificationCommand, Done>
{
    public async Task<Done> HandleAsync(ResendVerificationCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var normalizedEmail = IdentityInput.RequireEmail(command.Email);
        emailLimiter.Acquire(emailHasher.Hash(normalizedEmail));

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);
        if (account is { EmailConfirmed: false, DeactivatedAt: null })
        {
            outbox.Add(new EmailMessage(EmailMessageType.VerifyEmail, account.Id));
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>
/// Checks an email-link token (PLAN §10.2). Every failure (malformed, tampered, another kind, another
/// user, expired, already used, address changed, account deactivated) is the same
/// <c>token_invalid</c>, so a response never says which.
/// </summary>
public static class EmailLinkCheck
{
    public static async Task<Account> RequireAsync(
        IEmailLinkTokens linkTokens,
        IAccountStore accounts,
        EmailLinkKind kind,
        Guid userId,
        string token,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(linkTokens);
        ArgumentNullException.ThrowIfNull(accounts);

        var payload = string.IsNullOrEmpty(token) ? null : linkTokens.Read(kind, token);
        if (payload is null || payload.UserId != userId || now >= payload.ExpiresAt)
        {
            throw Invalid();
        }

        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        if (account is null || account.DeactivatedAt is not null
            || !EmailLinkBinding.Matches(payload.Binding, account.SecurityStamp, account.NormalizedEmail))
        {
            throw Invalid();
        }

        return account;
    }

    private static DomainRuleException Invalid() =>
        new(IdentityErrorCodes.TokenInvalid, "The link is invalid, expired or already used.") { Field = "token" };
}
