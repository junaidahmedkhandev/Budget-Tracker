using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>
/// POST /v1/auth/email/verify: the link's user ID and token, posted by the website or the app.
/// <paramref name="SignedIn"/> is the caller when the request carries a valid access token (the app,
/// signed in, opening the link); an invalid or missing token makes it null, never a 401.
/// </summary>
public sealed record VerifyEmailCommand(Guid UserId, string Token, Caller? SignedIn = null);

/// <summary>
/// Verifies the address. The password is confirmed too (<see cref="Account.PasswordUnconfirmed"/> cleared),
/// and the account's Google links marked inbox-proven, only when the request is signed in to this same
/// account: that proves the inbox's owner also holds a session for the account. A verify from the website,
/// signed out, or signed in as someone else verifies the address and leaves both as they were (owner's 2A
/// review item 10).
/// <para>
/// Except for an unverified account with a Google link that isn't inbox-proven (made through Google where
/// Google isn't authoritative for the address): there a signed-out verify doesn't verify at all, answering
/// <c>verify_requires_sign_in</c> and leaving the link usable. Otherwise the inbox's current owner, clicking
/// an email they didn't ask for, would unlock the verified-only actions for whoever holds that Google account
/// (PLAN §10.2, owner's review of 2B1 push 2).
/// </para>
/// </summary>
public sealed class VerifyEmailHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IExternalLoginStore logins,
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
            linkTokens, accounts, EmailLinkKind.VerifyEmail, command.UserId, command.Token, now, lockAccount: true, cancellationToken).ConfigureAwait(false);

        var signedInHere = command.SignedIn is { } caller && caller.UserId == account.Id;
        if (!signedInHere && !account.EmailConfirmed && await logins.HasUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false))
        {
            // Nothing changes, the stamp included, so the same link still works in the signed-in app.
            throw new DomainRuleException(IdentityErrorCodes.VerifyRequiresSignIn, "This link works only in the signed-in app.") { Field = "token" };
        }

        var confirmPassword = signedInHere;
        // Links are proven only when the account has no password: then the session can only have come from its
        // Google sign-in, so the inbox's owner holds that Google account. With a password, the session may have
        // come from the password and proves nothing about a link's holder (owner's review of push 3).
        if (signedInHere && account.PasswordHash is null)
        {
            await logins.MarkInboxProvenAsync(account.Id, cancellationToken).ConfigureAwait(false);
        }

        await accounts.ConfirmEmailAsync(account.Id, SecurityStamps.Create(), confirmPassword, cancellationToken).ConfigureAwait(false);
        audit.Add(
            new AuditEvent(
                AuditEvents.EmailVerified, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["password_confirmed"] = confirmPassword ? "true" : "false" }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>POST /v1/auth/email/resend. Always 202. Sends the normal verification link.</summary>
public sealed record ResendVerificationCommand(string Email);

public sealed class ResendVerificationHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IExternalLoginStore logins,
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
            // An account made through Google without authority gets the variant that says to open it in the app.
            var inApp = await logins.HasUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);
            outbox.Add(new EmailMessage(inApp ? EmailMessageType.VerifyEmailInApp : EmailMessageType.VerifyEmail, account.Id));
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>
/// Checks an email-link token (PLAN §10.2). Every failure (malformed, tampered, another kind, another
/// user, expired, already used, address changed, account deactivated) is the same
/// <c>token_invalid</c>, so a response never says which. With <c>lockAccount</c> the account row is
/// locked (FOR UPDATE) until the transaction ends, so the same link can't be used twice at once: the
/// second use waits, then sees the rotated security stamp.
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
        bool lockAccount,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(linkTokens);
        ArgumentNullException.ThrowIfNull(accounts);

        var payload = string.IsNullOrEmpty(token) ? null : linkTokens.Read(kind, token);
        if (payload is null || payload.UserId != userId || now >= payload.ExpiresAt)
        {
            throw Invalid();
        }

        var account = lockAccount
            ? await accounts.FindByIdForUpdateAsync(userId, cancellationToken).ConfigureAwait(false)
            : await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false);
        if (account is null || account.DeactivatedAt is not null
            || !EmailLinkBinding.Matches(payload.Binding, account.SecurityStamp, account.NormalizedEmail))
        {
            throw Invalid();
        }

        return account;
    }

    internal static DomainRuleException Invalid() =>
        new(IdentityErrorCodes.TokenInvalid, "The link is invalid, expired or already used.") { Field = "token" };
}
