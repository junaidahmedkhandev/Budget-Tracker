using System.Globalization;
using Kitaab.Application.Abstractions;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/reauth: exactly one of <paramref name="Password"/> or <paramref name="GoogleIdToken"/>.</summary>
public sealed record ReauthCommand(Caller Caller, string? Purpose, string? Password, string? GoogleIdToken);

/// <summary>The single-use, 5-minute token for one purpose; sent back in the X-Reauth-Token header.</summary>
public sealed record ReauthResult(string ReauthToken, DateTimeOffset ExpiresAt);

/// <summary>
/// Re-authentication (PLAN §10.2, ADR-0028). With a password, it follows the sign-in order exactly (short
/// reads, a hashing slot, the atomic claim on the account's address, PBKDF2 with nothing open, a short write
/// transaction), but <b>without</b> the known-device exemption: every caller already has a session, so the
/// exemption would remove the delay in exactly the stolen-session case. Wrong passwords also count on the
/// session, and the fifth ends it. With Google, the token's <c>sub</c> must already be linked to the caller;
/// that's no guessing, so it counts toward neither.
/// </summary>
public sealed class ReauthHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IExternalLoginStore logins,
    IPasswordHashing hashing,
    IEmailHasher emailHasher,
    ILoginThrottleStore throttle,
    IGoogleIdTokenValidator google,
    IReauthTokens reauthTokens,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<ReauthCommand, ReauthResult>
{
    public async Task<ReauthResult> HandleAsync(ReauthCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        if (!Reauth.TryParse(command.Purpose, out var purpose))
        {
            throw new DomainRuleException(IdentityErrorCodes.PurposeInvalid, "Unknown purpose.") { Field = "purpose" };
        }

        if ((command.Password is null) == (command.GoogleIdToken is null))
        {
            throw new DomainRuleException(IdentityErrorCodes.ReauthOneCredential, "Send a password or a Google ID token.") { Field = "password" };
        }

        var account = await accounts.FindByIdAsync(command.Caller.UserId, cancellationToken).ConfigureAwait(false)
                      ?? throw new AuthenticationFailedException(AuthCodes.TokenInvalid);

        if (command.GoogleIdToken is { } idToken)
        {
            if (!Reauth.AcceptsGoogle(purpose))
            {
                throw new DomainRuleException(IdentityErrorCodes.ReauthPasswordRequired, "Linking Google needs the password.") { Field = "googleIdToken" };
            }

            return await GoogleAsync(command.Caller, account, purpose, idToken, cancellationToken).ConfigureAwait(false);
        }

        return await PasswordAsync(command.Caller, account, purpose, PasswordPolicy.Normalize(command.Password!), cancellationToken).ConfigureAwait(false);
    }

    private async Task<ReauthResult> PasswordAsync(Caller caller, Account account, ReauthPurpose purpose, string password, CancellationToken cancellationToken)
    {
        var emailHash = emailHasher.Hash(account.NormalizedEmail);
        PasswordVerification verification;
        string? rehashed = null;
        DateTimeOffset now;
        using (var slot = await hashing.AcquireAsync(cancellationToken).ConfigureAwait(false))
        {
            now = time.GetUtcNow();
            if (await throttle.TryClaimAttemptAsync(emailHash, now, knownDevice: false, cancellationToken).ConfigureAwait(false) is null)
            {
                var state = await throttle.GetAsync(emailHash, cancellationToken).ConfigureAwait(false);
                var wait = LoginThrottle.RemainingWait(state, now);
                throw new RateLimitedException(wait > TimeSpan.Zero ? wait : TimeSpan.FromSeconds(1), RateLimitedException.LoginDelay);
            }

            // An account without a password checks the dummy hash, takes as long, and fails.
            verification = slot.Verify(account.PasswordHash, password);
            if (verification == PasswordVerification.SuccessRehashNeeded)
            {
                rehashed = slot.Hash(password);
            }
        }

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        if (verification == PasswordVerification.Failed)
        {
            var failures = await sessions.RecordReauthFailureAsync(caller.SessionId, cancellationToken).ConfigureAwait(false);
            var ends = Reauth.EndsSession(failures);
            if (ends)
            {
                await sessions.EndAsync(caller.SessionId, SessionEndReason.ReauthFailed, now, cancellationToken).ConfigureAwait(false);
            }

            audit.Add(
                new AuditEvent(
                    AuditEvents.ReauthFailed, AuditEvents.ActorUser, caller.UserId, AuditEvents.TargetSession, caller.SessionId,
                    new Dictionary<string, string>(StringComparer.Ordinal)
                    {
                        ["method"] = "password",
                        ["failures"] = failures.ToString(CultureInfo.InvariantCulture),
                        ["session_ended"] = ends ? "true" : "false",
                    }),
                now);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            throw new AuthenticationFailedException(ends ? AuthCodes.SessionRevoked : AuthCodes.InvalidCredentials);
        }

        await throttle.ClearAsync(emailHash, cancellationToken).ConfigureAwait(false);
        await sessions.ResetReauthFailuresAsync(caller.SessionId, cancellationToken).ConfigureAwait(false);
        if (rehashed is not null)
        {
            await accounts.RehashPasswordAsync(account.Id, rehashed, cancellationToken).ConfigureAwait(false);
        }

        return await IssueAsync(transaction, caller, purpose, "password", now, cancellationToken).ConfigureAwait(false);
    }

    private async Task<ReauthResult> GoogleAsync(Caller caller, Account account, ReauthPurpose purpose, string idToken, CancellationToken cancellationToken)
    {
        var identity = await google.ValidateAsync(idToken, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        if (!await logins.IsLinkedAsync(account.Id, GoogleLinking.Provider, identity.Subject, cancellationToken).ConfigureAwait(false))
        {
            audit.Add(
                new AuditEvent(
                    AuditEvents.ReauthFailed, AuditEvents.ActorUser, caller.UserId, AuditEvents.TargetSession, caller.SessionId,
                    new Dictionary<string, string>(StringComparer.Ordinal) { ["method"] = "google" }),
                now);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            throw new AuthenticationFailedException(AuthCodes.InvalidCredentials);
        }

        return await IssueAsync(transaction, caller, purpose, "google", now, cancellationToken).ConfigureAwait(false);
    }

    private async Task<ReauthResult> IssueAsync(
        IUnitOfWorkTransaction transaction, Caller caller, ReauthPurpose purpose, string method, DateTimeOffset now, CancellationToken cancellationToken)
    {
        audit.Add(
            new AuditEvent(
                AuditEvents.ReauthSucceeded, AuditEvents.ActorUser, caller.UserId, AuditEvents.TargetSession, caller.SessionId,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["method"] = method, ["purpose"] = Reauth.ToStored(purpose) }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        var token = reauthTokens.Issue(caller.UserId, caller.SessionId, purpose, now);
        return new ReauthResult(token.Token, token.ExpiresAt);
    }
}

/// <summary>Spending a reauthToken inside the action it authorizes (ADR-0028).</summary>
public static class ReauthUse
{
    /// <summary>
    /// Checks the grant belongs to this caller and session and is for <paramref name="purpose"/> (the endpoint
    /// filter checked it too), then records it as used in the caller's transaction. Any failure is 403
    /// <c>auth_reauth_required</c>, including a second use of the same token.
    /// </summary>
    public static async Task ConsumeAsync(
        IUsedReauthTokens used, ReauthGrant? grant, Caller caller, ReauthPurpose purpose, DateTimeOffset now, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(used);
        ArgumentNullException.ThrowIfNull(caller);
        if (grant is null || grant.UserId != caller.UserId || grant.SessionId != caller.SessionId || grant.Purpose != purpose || now > grant.ExpiresAt
            || !await used.TryConsumeAsync(grant, now, cancellationToken).ConfigureAwait(false))
        {
            throw new ForbiddenException(AuthCodes.ReauthRequired);
        }
    }
}
