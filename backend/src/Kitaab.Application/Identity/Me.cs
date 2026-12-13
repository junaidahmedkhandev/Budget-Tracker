using System.Globalization;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>
/// A way to sign in to the account: <c>password</c>, or <c>google</c> with the Google account's address.
/// <paramref name="InboxProven"/> (B1, PLAN §10.3) is the link's flag (identity.user_logins.inbox_proven): an
/// external link that isn't inbox-proven is removed by the next password change, so the app warns before it.
/// It's always false for <c>password</c>, which is never removed that way.
/// </summary>
public sealed record SignInMethodDto(string Provider, string? DisplayName, bool InboxProven);

/// <summary>GET /v1/me (PLAN §10.3).</summary>
public sealed record MeDto(
    Guid Id,
    string Email,
    bool EmailVerified,
    bool HasPassword,
    IReadOnlyList<SignInMethodDto> Providers,
    string Locale,
    DateTimeOffset CreatedAt);

/// <summary>Builds the caller's view of their own account.</summary>
internal static class MeView
{
    public const string PasswordProvider = "password";

    /// <summary>The wire name of a stored provider (identity.user_logins.login_provider): lower case.</summary>
    public static string WireName(string provider) => provider.ToLowerInvariant();

    public static SignInMethodDto ToDto(ExternalLogin login) => new(WireName(login.Provider), login.DisplayName, login.InboxProven);

    public static async Task<MeDto> BuildAsync(IAccountStore accounts, IExternalLoginStore logins, Guid userId, CancellationToken cancellationToken)
    {
        var account = await accounts.FindByIdAsync(userId, cancellationToken).ConfigureAwait(false)
                      ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);
        var linked = await logins.ListAsync(userId, cancellationToken).ConfigureAwait(false);
        List<SignInMethodDto> providers = account.PasswordHash is null ? [] : [new SignInMethodDto(PasswordProvider, null, InboxProven: false)];
        providers.AddRange(linked.Select(ToDto));
        return new MeDto(account.Id, account.Email, account.EmailConfirmed, account.PasswordHash is not null, providers, account.Locale, account.CreatedAt);
    }
}

public sealed record GetMeQuery(Caller Caller);

public sealed class GetMeHandler(IAccountStore accounts, IExternalLoginStore logins) : IQueryHandler<GetMeQuery, MeDto>
{
    public Task<MeDto> HandleAsync(GetMeQuery query, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(query);
        return MeView.BuildAsync(accounts, logins, query.Caller.UserId, cancellationToken);
    }
}

/// <summary>PATCH /v1/me: the email language.</summary>
public sealed record UpdateMeCommand(Caller Caller, string Locale);

public sealed class UpdateMeHandler(IUnitOfWork unitOfWork, IAccountStore accounts, IExternalLoginStore logins, IAuditLog audit, TimeProvider time)
    : ICommandHandler<UpdateMeCommand, MeDto>
{
    public async Task<MeDto> HandleAsync(UpdateMeCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        if (!RegisterHandler.Locales.Contains(command.Locale))
        {
            throw new DomainRuleException(IdentityInput.LocaleInvalid, "Unknown locale.") { Field = "locale" };
        }

        await using (var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false))
        {
            await accounts.SetLocaleAsync(command.Caller.UserId, command.Locale, cancellationToken).ConfigureAwait(false);
            audit.Add(
                new AuditEvent(
                    AuditEvents.LocaleChanged, AuditEvents.ActorUser, command.Caller.UserId, AuditEvents.TargetUser, command.Caller.UserId,
                    new Dictionary<string, string>(StringComparer.Ordinal) { ["locale"] = command.Locale }),
                time.GetUtcNow());
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        }

        return await MeView.BuildAsync(accounts, logins, command.Caller.UserId, cancellationToken).ConfigureAwait(false);
    }
}

/// <summary>POST /v1/me/password. <paramref name="Reauth"/> is the endpoint filter's checked grant (purpose change_password).</summary>
public sealed record ChangePasswordCommand(Caller Caller, string NewPassword, ReauthGrant? Reauth);

/// <summary>The answer names every sign-in method the change removed, so the app can say so (PLAN §10.2).</summary>
public sealed record ChangePasswordResult(IReadOnlyList<SignInMethodDto> RemovedSignInMethods);

/// <summary>
/// Adds or changes the password from a signed-in session (PLAN §10.2): the registration policy (NFKC,
/// length in code points, the common list, HIBP failing open), the hash with nothing open, then one
/// transaction that spends the reauthToken, sets the hash and a new stamp (ending every emailed link), ends
/// every other session, and removes the Google links that aren't inbox-proven: someone who linked their own
/// Google account with a stolen session and the password must not survive the owner changing it.
/// <see cref="Account.PasswordUnconfirmed"/> doesn't change: the re-auth may have used that same password.
/// </summary>
public sealed class ChangePasswordHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IExternalLoginStore logins,
    IUsedReauthTokens usedReauth,
    IPasswordHashing hashing,
    IBreachedPasswords breached,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<ChangePasswordCommand, ChangePasswordResult>
{
    public async Task<ChangePasswordResult> HandleAsync(ChangePasswordCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var password = PasswordPolicy.Validate(command.NewPassword, "newPassword");
        await IdentityInput.RejectBreachedAsync(breached, password, "newPassword", cancellationToken).ConfigureAwait(false);
        var hash = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        var caller = command.Caller;

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByIdForUpdateAsync(caller.UserId, cancellationToken).ConfigureAwait(false)
                      ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);
        await ReauthUse.ConsumeAsync(usedReauth, command.Reauth, caller, ReauthPurpose.ChangePassword, now, cancellationToken).ConfigureAwait(false);

        var added = account.PasswordHash is null;
        await accounts.ChangePasswordAsync(account.Id, hash, SecurityStamps.Create(), cancellationToken).ConfigureAwait(false);
        var ended = await sessions.EndAllAsync(account.Id, caller.SessionId, SessionEndReason.PasswordChanged, now, cancellationToken).ConfigureAwait(false);
        var removed = await logins.RemoveUnprovenAsync(account.Id, cancellationToken).ConfigureAwait(false);

        outbox.Add(new EmailMessage(added ? EmailMessageType.PasswordAdded : EmailMessageType.PasswordChanged, account.Id));
        audit.Add(
            new AuditEvent(
                added ? AuditEvents.PasswordAdded : AuditEvents.PasswordChanged, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal)
                {
                    ["sessions_ended"] = ended.ToString(CultureInfo.InvariantCulture),
                    ["google_links_removed"] = removed.Count.ToString(CultureInfo.InvariantCulture),
                }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return new ChangePasswordResult([.. removed.Select(MeView.ToDto)]);
    }
}

/// <summary>POST /v1/me/google: link a Google account while signed in, after a password re-auth (purpose link_google).</summary>
public sealed record LinkGoogleCommand(Caller Caller, string IdToken, ReauthGrant? Reauth);

/// <summary>
/// Linking Google while signed in (PLAN §10.2): the session and a password re-auth prove the account, the
/// ID token proves the Google account. The link is inbox-proven only when the Google account's address is
/// the account's own and Google is authoritative for it. As for sign-in, an account whose password is
/// unconfirmed is refused with the reset email (2A review item 10), and one Google account per account.
/// </summary>
public sealed class LinkGoogleHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IExternalLoginStore logins,
    IUsedReauthTokens usedReauth,
    IGoogleIdTokenValidator google,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<LinkGoogleCommand, Done>
{
    public async Task<Done> HandleAsync(LinkGoogleCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var identity = await google.ValidateAsync(command.IdToken, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        var caller = command.Caller;

        try
        {
            await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
            var account = await accounts.FindByIdForUpdateAsync(caller.UserId, cancellationToken).ConfigureAwait(false)
                          ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);

            if (account.PasswordUnconfirmed)
            {
                emailLimiter.Acquire(emailHasher.Hash(account.NormalizedEmail));
                outbox.Add(new EmailMessage(EmailMessageType.GoogleLinkReset, account.Id));
                audit.Add(
                    new AuditEvent(
                        AuditEvents.GoogleLinkRefused, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                        new Dictionary<string, string>(StringComparer.Ordinal) { ["provider"] = "google", ["method"] = "signed_in" }),
                    now);
                await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
                throw new ConflictException(AuthCodes.LinkRequiresVerification);
            }

            var linkedTo = await logins.FindUserAsync(GoogleLinking.Provider, identity.Subject, cancellationToken).ConfigureAwait(false);
            var providers = await logins.ListProvidersAsync(account.Id, cancellationToken).ConfigureAwait(false);
            if (linkedTo is not null || providers.Contains(GoogleLinking.Provider))
            {
                throw new ConflictException(AuthCodes.ProviderConflict);
            }

            await ReauthUse.ConsumeAsync(usedReauth, command.Reauth, caller, ReauthPurpose.LinkGoogle, now, cancellationToken).ConfigureAwait(false);
            var googleAddress = EmailAddresses.Normalize(identity.Email);
            var proven = string.Equals(googleAddress, account.NormalizedEmail, StringComparison.Ordinal)
                         && GoogleAuthority.IsAuthoritative(googleAddress, identity.HostedDomain);
            logins.Add(account.Id, GoogleLinking.Provider, identity.Subject, proven, identity.Email);
            outbox.Add(new EmailMessage(EmailMessageType.GoogleLinked, account.Id));
            audit.Add(
                new AuditEvent(
                    AuditEvents.GoogleLinked, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                    new Dictionary<string, string>(StringComparer.Ordinal)
                    {
                        ["provider"] = "google",
                        ["method"] = "signed_in",
                        ["inbox_proven"] = proven ? "true" : "false",
                    }),
                now);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            return default;
        }
        catch (UniqueViolationException conflict) when (conflict.Constraint == IdentityConstraints.UserLoginsKey)
        {
            // The same Google account was linked somewhere at the same moment.
            throw new ConflictException(AuthCodes.ProviderConflict);
        }
    }
}

/// <summary>DELETE /v1/me/google, after a re-auth (purpose unlink_google; password or Google).</summary>
public sealed record UnlinkGoogleCommand(Caller Caller, ReauthGrant? Reauth);

/// <summary>
/// Removes the Google link (owner's review of push 2b), only if a password remains, so the account keeps a
/// way in. It's the "if it wasn't you" step of the google_linked email, so it also ends every other
/// session: a Google account linked by someone else may have signed in already. Without a Google link it
/// changes nothing (and spends nothing).
/// </summary>
public sealed class UnlinkGoogleHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IExternalLoginStore logins,
    IUsedReauthTokens usedReauth,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<UnlinkGoogleCommand, Done>
{
    public async Task<Done> HandleAsync(UnlinkGoogleCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        var caller = command.Caller;

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByIdForUpdateAsync(caller.UserId, cancellationToken).ConfigureAwait(false)
                      ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);
        if (!(await logins.ListProvidersAsync(account.Id, cancellationToken).ConfigureAwait(false)).Contains(GoogleLinking.Provider))
        {
            return default;
        }

        if (account.PasswordHash is null)
        {
            throw new ConflictException(AuthCodes.LastSignInMethod);
        }

        await ReauthUse.ConsumeAsync(usedReauth, command.Reauth, caller, ReauthPurpose.UnlinkGoogle, now, cancellationToken).ConfigureAwait(false);
        await logins.RemoveProviderAsync(account.Id, GoogleLinking.Provider, cancellationToken).ConfigureAwait(false);
        var ended = await sessions.EndAllAsync(account.Id, caller.SessionId, SessionEndReason.UserRevoked, now, cancellationToken).ConfigureAwait(false);
        outbox.Add(new EmailMessage(EmailMessageType.GoogleUnlinked, account.Id));
        audit.Add(
            new AuditEvent(
                AuditEvents.GoogleUnlinked, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal)
                {
                    ["provider"] = "google",
                    ["sessions_ended"] = ended.ToString(CultureInfo.InvariantCulture),
                }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}
