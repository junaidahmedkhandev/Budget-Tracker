using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/login. <paramref name="Device"/> is the body's device; its ID must match the X-Device-Id header.</summary>
public sealed record LoginCommand(string Email, string Password, DeviceInfo Device);

/// <summary>The response to a sign-in or refresh (PLAN §10.3 <c>TokenPair</c>).</summary>
public sealed record TokenPair(
    string AccessToken,
    DateTimeOffset AccessTokenExpiresAt,
    string RefreshToken,
    DateTimeOffset RefreshTokenExpiresAt,
    SignedInUser User);

public sealed record SignedInUser(Guid Id, string Email, bool EmailVerified);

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
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var account = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);

        // The same queries run for unknown emails (with an ID that matches nothing), so known and unknown
        // addresses take the same path.
        var knownDevice = await sessions.IsKnownDeviceAsync(account?.Id ?? Guid.Empty, command.Device.DeviceId, cancellationToken).ConfigureAwait(false);
        var state = await throttle.GetAsync(emailHash, cancellationToken).ConfigureAwait(false);
        var wait = LoginThrottle.RemainingWait(state, now);
        if (wait > TimeSpan.Zero && !knownDevice)
        {
            throw new RateLimitedException(wait, RateLimitedException.LoginDelay);
        }

        var verification = await hashing.VerifyAsync(account?.PasswordHash, password, cancellationToken).ConfigureAwait(false);
        if (account is null || verification == PasswordVerification.Failed)
        {
            await throttle.SaveAsync(emailHash, LoginThrottle.RecordFailure(state, now), cancellationToken).ConfigureAwait(false);
            if (account is not null)
            {
                var reason = account.PasswordHash is null ? "no_password" : "wrong_password";
                audit.Add(new AuditEvent(AuditEvents.SignInFailed, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id, Details(("reason", reason))), now);
            }

            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            throw new AuthenticationFailedException(AuthCodes.InvalidCredentials);
        }

        if (account.DeactivatedAt is not null)
        {
            // Shown only after the right password, so it reveals nothing to anyone else.
            throw new AuthenticationFailedException(AuthCodes.AccountDeactivated);
        }

        if (state is not null)
        {
            await throttle.ClearAsync(emailHash, cancellationToken).ConfigureAwait(false);
        }

        if (verification == PasswordVerification.SuccessRehashNeeded)
        {
            var rehashed = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);
            await accounts.RehashPasswordAsync(account.Id, rehashed, cancellationToken).ConfigureAwait(false);
        }

        var pair = await SignIn.StartSessionAsync(
            account, command.Device, sessions, refreshTokens, accessTokens, outbox, audit, now, cancellationToken).ConfigureAwait(false);
        await accounts.RecordSignInAsync(account.Id, now, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return pair;
    }

    private static Dictionary<string, string> Details(params (string Key, string Value)[] items) =>
        items.ToDictionary(i => i.Key, i => i.Value, StringComparer.Ordinal);
}

/// <summary>Starting a session after a successful sign-in (password now; Google in 2B).</summary>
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
        var session = new Session(
            Guid.CreateVersion7(now), account.Id, device.DeviceId, device.DeviceName, device.Platform, device.AppVersion,
            now, now, EndedAt: null, EndReason: null);
        sessions.Add(session);

        var refreshToken = RefreshTokens.Create();
        var refreshExpiresAt = now + Sessions.RefreshIdleLifetime;
        refreshTokens.Add(Guid.CreateVersion7(now), session.Id, RefreshTokens.Hash(refreshToken), now, refreshExpiresAt);
        var access = accessTokens.Issue(account.Id, session.Id, now);

        if (newDevice)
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
