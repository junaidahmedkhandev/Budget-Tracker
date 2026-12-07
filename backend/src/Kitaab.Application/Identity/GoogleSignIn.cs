using Kitaab.Application.Abstractions;
using Kitaab.Application.Entitlements.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>
/// POST /v1/auth/google. <paramref name="Locale"/> is the language for a new account's emails (default
/// <c>en</c>); an existing account keeps its own. <paramref name="Device"/>'s ID must match the X-Device-Id header.
/// </summary>
public sealed record GoogleSignInCommand(string IdToken, DeviceInfo Device, string? Locale);

/// <summary>
/// Google sign-in (PLAN §10.2). The ID token is validated first, with nothing open in the database. Then
/// one short transaction locks Google's address (<see cref="IAddressLocks"/>), finds the account by Google's
/// <c>sub</c> (never by the address alone), applies
/// <see cref="GoogleLinking"/>, and signs in. A race on a unique index (the address, the login, or the
/// one-active-session index) is retried once, then answered 409.
/// </summary>
public sealed class GoogleSignInHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailChangeStore emailChanges,
    IAddressLocks addressLocks,
    IExternalLoginStore logins,
    ISessionStore sessions,
    IRefreshTokenStore refreshTokens,
    IGoogleIdTokenValidator google,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IAccessTokenIssuer accessTokens,
    IDefaultPlanAssignment entitlements,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<GoogleSignInCommand, TokenPair>
{
    private static readonly Dictionary<string, string> GoogleProvider = new(StringComparer.Ordinal) { ["provider"] = "google" };

    public async Task<TokenPair> HandleAsync(GoogleSignInCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var locale = command.Locale ?? "en";
        if (!RegisterHandler.Locales.Contains(locale))
        {
            throw new DomainRuleException(IdentityInput.LocaleInvalid, "Unknown locale.") { Field = "locale" };
        }

        var identity = await google.ValidateAsync(command.IdToken, cancellationToken).ConfigureAwait(false);
        var normalizedEmail = EmailAddresses.Normalize(identity.Email);

        try
        {
            return await AttemptAsync(command.Device, identity, normalizedEmail, locale, cancellationToken).ConfigureAwait(false);
        }
        catch (UniqueViolationException conflict) when (IsRace(conflict))
        {
            // A concurrent request created the account, the link or the device's session first: decide
            // again, now seeing its rows.
        }

        try
        {
            return await AttemptAsync(command.Device, identity, normalizedEmail, locale, cancellationToken).ConfigureAwait(false);
        }
        catch (UniqueViolationException conflict) when (IsRace(conflict))
        {
            throw new ConflictException(AuthCodes.SignInConflict);
        }
    }

    private static bool IsRace(UniqueViolationException conflict) =>
        conflict.Constraint is IdentityConstraints.UsersNormalizedEmail or IdentityConstraints.UserLoginsKey or IdentityConstraints.SessionsActiveDevice;

    private async Task<TokenPair> AttemptAsync(
        DeviceInfo device, GoogleIdentity identity, string normalizedEmail, string locale, CancellationToken cancellationToken)
    {
        var now = time.GetUtcNow();
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);

        // The address lock comes first, on every path and before the sub lookup: two first sign-ins with one
        // Google account then run one after the other, and the second sees the first's link instead of a stale
        // "not linked" (4b's CI). It also keeps the lock order (addresses, then the account row; IAddressLocks).
        await addressLocks.LockAsync([normalizedEmail], cancellationToken).ConfigureAwait(false);
        var linkedId = await logins.FindUserAsync(GoogleLinking.Provider, identity.Subject, cancellationToken).ConfigureAwait(false);
        var linked = linkedId is { } id ? await accounts.FindByIdForUpdateAsync(id, cancellationToken).ConfigureAwait(false) : null;
        Account? byEmail = null;
        var byEmailHasGoogle = false;
        var reserved = false;
        if (linked is null)
        {
            var found = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);
            reserved = found is null
                       && await emailChanges.IsReservedForAnotherAsync(normalizedEmail, exceptUserId: null, now, cancellationToken).ConfigureAwait(false);
            if (found is not null)
            {
                byEmail = await accounts.FindByIdForUpdateAsync(found.Id, cancellationToken).ConfigureAwait(false);
                byEmailHasGoogle = (await logins.ListProvidersAsync(found.Id, cancellationToken).ConfigureAwait(false)).Contains(GoogleLinking.Provider);
            }
        }

        var authoritative = GoogleAuthority.IsAuthoritative(normalizedEmail, identity.HostedDomain);
        // An address reserved for another account's 7-day revert (ADR-0029) answers as if an account had it,
        // whatever Google's authority: nobody may take it before its owner can revert.
        var outcome = reserved
            ? GoogleLinkOutcome.RequiresSignIn
            : GoogleLinking.Decide(Candidate(linked, hasGoogle: true), Candidate(byEmail, byEmailHasGoogle), authoritative);
        switch (outcome)
        {
            case GoogleLinkOutcome.Deactivated:
                // The token proves the caller holds that Google account and its address, so this tells a stranger nothing.
                throw new AuthenticationFailedException(AuthCodes.AccountDeactivated);

            case GoogleLinkOutcome.ProviderConflict:
                throw new ConflictException(AuthCodes.ProviderConflict);

            case GoogleLinkOutcome.RequiresSignIn:
                // Nothing is sent: the address's current owner didn't ask for anything.
                throw new ConflictException(AuthCodes.LinkRequiresSignIn);

            case GoogleLinkOutcome.RequireVerification:
                emailLimiter.Acquire(emailHasher.Hash(normalizedEmail));
                outbox.Add(new EmailMessage(EmailMessageType.GoogleLinkReset, byEmail!.Id));
                audit.Add(
                    new AuditEvent(AuditEvents.GoogleLinkRefused, AuditEvents.ActorUser, byEmail.Id, AuditEvents.TargetUser, byEmail.Id, GoogleProvider),
                    now);
                await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
                throw new ConflictException(AuthCodes.LinkRequiresVerification);

            case GoogleLinkOutcome.Create:
                return await CreateAsync(transaction, device, identity, normalizedEmail, locale, authoritative, now, cancellationToken).ConfigureAwait(false);

            case GoogleLinkOutcome.Link:
                // Only reached when Google is authoritative for this very address: the link is inbox-proven.
                logins.Add(byEmail!.Id, GoogleLinking.Provider, identity.Subject, inboxProven: true, identity.Email);
                outbox.Add(new EmailMessage(EmailMessageType.GoogleLinked, byEmail.Id));
                audit.Add(
                    new AuditEvent(AuditEvents.GoogleLinked, AuditEvents.ActorUser, byEmail.Id, AuditEvents.TargetUser, byEmail.Id, GoogleProvider),
                    now);
                return await SignInAsync(transaction, byEmail, device, now, cancellationToken).ConfigureAwait(false);

            default:
                return await SignInAsync(transaction, linked!, device, now, cancellationToken).ConfigureAwait(false);
        }
    }

    private async Task<TokenPair> CreateAsync(
        IUnitOfWorkTransaction transaction, DeviceInfo device, GoogleIdentity identity, string normalizedEmail, string locale, bool authoritative,
        DateTimeOffset now, CancellationToken cancellationToken)
    {
        // Without a password, so nothing is unconfirmed. Verified, and the link inbox-proven, only when Google
        // is authoritative for the address; otherwise the address is verified like a registration's, in the
        // signed-in app (a verify from the website doesn't count for this account, PLAN §10.2).
        var account = new Account(
            Guid.CreateVersion7(now), identity.Email, normalizedEmail, EmailConfirmed: authoritative, PasswordHash: null, SecurityStamps.Create(), locale,
            DeactivatedAt: null, PasswordUnconfirmed: false, CreatedAt: now);
        accounts.Add(account, now);
        logins.Add(account.Id, GoogleLinking.Provider, identity.Subject, inboxProven: authoritative, identity.Email);
        entitlements.AssignDefault(account.Id, now);
        if (!authoritative)
        {
            outbox.Add(new EmailMessage(EmailMessageType.VerifyEmailInApp, account.Id));
        }

        audit.Add(
            new AuditEvent(
                AuditEvents.AccountRegistered, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["provider"] = "google", ["authoritative"] = authoritative ? "true" : "false" }),
            now);

        var pair = await SignIn.StartSessionAsync(
            account, device, sessions, refreshTokens, accessTokens, outbox, audit, now, cancellationToken, notifyNewDevice: false).ConfigureAwait(false);
        await accounts.RecordSignInAsync(account.Id, now, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return pair with { IsNewAccount = true };
    }

    private async Task<TokenPair> SignInAsync(
        IUnitOfWorkTransaction transaction, Account account, DeviceInfo device, DateTimeOffset now, CancellationToken cancellationToken)
    {
        var pair = await SignIn.StartSessionAsync(
            account, device, sessions, refreshTokens, accessTokens, outbox, audit, now, cancellationToken).ConfigureAwait(false);
        await accounts.RecordSignInAsync(account.Id, now, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return pair;
    }

    private static GoogleLinkCandidate? Candidate(Account? account, bool hasGoogle) =>
        account is null
            ? null
            : new GoogleLinkCandidate(account.DeactivatedAt is not null, account.EmailConfirmed, account.PasswordUnconfirmed, hasGoogle);
}
