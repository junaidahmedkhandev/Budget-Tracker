using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/login. <paramref name="Device"/> is the body's device; its ID must match the X-Device-Id header.</summary>
public sealed record LoginCommand(string Email, string Password, DeviceInfo Device);

/// <summary>The response to a sign-in or refresh (PLAN §10.3 <c>TokenPair</c>).</summary>
/// <param name="IsNewAccount">True only when a Google sign-in created the account; false for every other sign-in and refresh.</param>
public sealed record TokenPair(
    string AccessToken,
    DateTimeOffset AccessTokenExpiresAt,
    string RefreshToken,
    DateTimeOffset RefreshTokenExpiresAt,
    SignedInUser User,
    bool IsNewAccount = false);

public sealed record SignedInUser(Guid Id, string Email, bool EmailVerified);

/// <summary>
/// Sign-in (PLAN §10.2), in this order, so no database transaction or connection is held while PBKDF2
/// runs or waits (owner's 2A review items 2 and 3):
/// <list type="number">
/// <item>Short reads: the account and whether this device is known to it. The same queries run for unknown
/// emails (with an ID that matches nothing).</item>
/// <item>A hashing slot. A request turned away by the hashing limit never counts as an attempt.</item>
/// <item>The attempt is claimed atomically (one statement that commits on its own): parallel guesses can't
/// all slip past the wait, and each one counts.</item>
/// <item>The password check, with the slot held and nothing open in the database.</item>
/// <item>A short transaction for the writes. A double tap that loses the race on the one-active-session
/// index is retried once, then answered 409 (item 6a).</item>
/// </list>
/// </summary>
public sealed class LoginHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IRefreshTokenStore refreshTokens,
    IPasswordHashing hashing,
    IEmailHasher emailHasher,
    ILoginThrottleStore throttle,
    IAccessTokenIssuer accessTokens,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<LoginCommand, TokenPair>
{
    public async Task<TokenPair> HandleAsync(LoginCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);

        var normalizedEmail = IdentityInput.RequireEmail(command.Email);
        var password = PasswordPolicy.Normalize(command.Password);
        var emailHash = emailHasher.Hash(normalizedEmail);

        var account = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);
        var knownDevice = await sessions.IsKnownDeviceAsync(account?.Id ?? Guid.Empty, command.Device.DeviceId, cancellationToken).ConfigureAwait(false);

        PasswordVerification verification;
        string? rehashed = null;
        DateTimeOffset now;
        using (var slot = await hashing.AcquireAsync(cancellationToken).ConfigureAwait(false))
        {
            now = time.GetUtcNow();
            if (await throttle.TryClaimAttemptAsync(emailHash, now, knownDevice, cancellationToken).ConfigureAwait(false) is null)
            {
                var state = await throttle.GetAsync(emailHash, cancellationToken).ConfigureAwait(false);
                var wait = LoginThrottle.RemainingWait(state, now);
                throw new RateLimitedException(wait > TimeSpan.Zero ? wait : TimeSpan.FromSeconds(1), RateLimitedException.LoginDelay);
            }

            verification = slot.Verify(account?.PasswordHash, password);
            if (verification == PasswordVerification.SuccessRehashNeeded)
            {
                rehashed = slot.Hash(password);
            }
        }

        if (account is null || verification == PasswordVerification.Failed)
        {
            if (account is not null)
            {
                await AuditFailureAsync(account, now, cancellationToken).ConfigureAwait(false);
            }

            throw new AuthenticationFailedException(AuthCodes.InvalidCredentials);
        }

        if (account.DeactivatedAt is not null)
        {
            // Shown only after the right password, so it reveals nothing to anyone else.
            throw new AuthenticationFailedException(AuthCodes.AccountDeactivated);
        }

        try
        {
            return await WriteSignInAsync(account, command.Device, emailHash, rehashed, now, cancellationToken).ConfigureAwait(false);
        }
        catch (UniqueViolationException conflict) when (conflict.Constraint == IdentityConstraints.SessionsActiveDevice)
        {
            // A double tap: the other request started a session on this device first. Retry once: this one
            // ends that session (Replaced) and starts its own.
        }

        try
        {
            return await WriteSignInAsync(account, command.Device, emailHash, rehashed, now, cancellationToken).ConfigureAwait(false);
        }
        catch (UniqueViolationException conflict) when (conflict.Constraint == IdentityConstraints.SessionsActiveDevice)
        {
            throw new ConflictException(AuthCodes.SignInConflict);
        }
    }

    private async Task<TokenPair> WriteSignInAsync(
        Account account, DeviceInfo device, byte[] emailHash, string? rehashed, DateTimeOffset now, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        await throttle.ClearAsync(emailHash, cancellationToken).ConfigureAwait(false);
        if (rehashed is not null)
        {
            await accounts.RehashPasswordAsync(account.Id, rehashed, cancellationToken).ConfigureAwait(false);
        }

        var pair = await SignIn.StartSessionAsync(
            account, device, sessions, refreshTokens, accessTokens, outbox, audit, now, cancellationToken).ConfigureAwait(false);
        await accounts.RecordSignInAsync(account.Id, now, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return pair;
    }

    private async Task AuditFailureAsync(Account account, DateTimeOffset now, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);

        // The late-write guard (ADR-0020), on every failed attempt: the account was read before the ~100 ms check,
        // and a purge may have committed since. Then nothing is written; the answer is the same 401.
        if (!await accounts.LockExistingForKeyShareAsync(account.Id, cancellationToken).ConfigureAwait(false))
        {
            return;
        }

        var reason = account.PasswordHash is null ? "no_password" : "wrong_password";
        audit.Add(
            new AuditEvent(
                AuditEvents.SignInFailed, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["reason"] = reason }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
    }
}


/// <summary>Starting a session after a successful sign-in (password or Google). A device the account never signed in
/// on gets the owner a "new sign-in" email, except for the account's first session ever.</summary>
public static class SignIn
{
    public static async Task<TokenPair> StartSessionAsync(
        Account account,
        DeviceInfo device,
        ISessionStore sessions,
        IRefreshTokenStore refreshTokens,
        IAccessTokenIssuer accessTokens,
        IOutbox outbox,
        IAuditLog audit,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(account);
        ArgumentNullException.ThrowIfNull(device);
        ArgumentNullException.ThrowIfNull(sessions);
        ArgumentNullException.ThrowIfNull(refreshTokens);
        ArgumentNullException.ThrowIfNull(accessTokens);
        ArgumentNullException.ThrowIfNull(outbox);
        ArgumentNullException.ThrowIfNull(audit);

        // One active session per user and device: a new sign-in ends the old one normally.
        var previous = await sessions.FindActiveAsync(account.Id, device.DeviceId, cancellationToken).ConfigureAwait(false);
        if (previous is not null)
        {
            await sessions.EndAsync(previous.Id, SessionEndReason.Replaced, now, cancellationToken).ConfigureAwait(false);
        }

        var newDevice = !await sessions.HasEverSignedInOnAsync(account.Id, device.DeviceId, cancellationToken).ConfigureAwait(false);

        // An account's first session ever (right after signing up, with a password or Google) has no earlier
        // device to warn (owner's decision, 2C stop C). Sessions are never deleted while the account exists.
        var warnOwner = newDevice && await sessions.HasEverSignedInAsync(account.Id, cancellationToken).ConfigureAwait(false);
        var session = new Session(
            Guid.CreateVersion7(now), account.Id, device.DeviceId, device.DeviceName, device.Platform, device.AppVersion,
            now, now, EndedAt: null, EndReason: null);
        sessions.Add(session);

        var refreshToken = RefreshTokens.Create();
        var refreshExpiresAt = Sessions.RefreshExpiresAt(now, session.CreatedAt);
        refreshTokens.Add(Guid.CreateVersion7(now), session.Id, RefreshTokens.Hash(refreshToken), now, refreshExpiresAt);
        var access = accessTokens.Issue(account.Id, session.Id, now);

        if (warnOwner)
        {
            outbox.Add(new EmailMessage(EmailMessageType.NewSignIn, account.Id, session.Id));
        }

        audit.Add(
            new AuditEvent(
                AuditEvents.SignInSucceeded, AuditEvents.ActorUser, account.Id, AuditEvents.TargetSession, session.Id,
                new Dictionary<string, string>(StringComparer.Ordinal)
                {
                    ["platform"] = device.Platform,
                    ["new_device"] = newDevice ? "true" : "false",
                }),
            now);

        return new TokenPair(
            access.Token, access.ExpiresAt, refreshToken, refreshExpiresAt,
            new SignedInUser(account.Id, account.Email, account.EmailConfirmed));
    }
}
