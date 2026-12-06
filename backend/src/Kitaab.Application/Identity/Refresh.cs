using Kitaab.Application.Abstractions;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>
/// POST /v1/auth/refresh. <paramref name="BodyDeviceId"/> is the body's <c>deviceId</c> and
/// <paramref name="HeaderDeviceId"/> the X-Device-Id header: both must be the session's device.
/// </summary>
public sealed record RefreshCommand(string RefreshToken, Guid BodyDeviceId, Guid HeaderDeviceId);

/// <summary>Refresh rotation with the 60-second same-device grace (ADR-0012), decided by <see cref="RefreshRotation"/>.</summary>
public sealed class RefreshHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    ISessionStore sessions,
    IRefreshTokenStore refreshTokens,
    IRefreshSuccessorProtector protector,
    IAccessTokenIssuer accessTokens,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<RefreshCommand, TokenPair>
{
    public async Task<TokenPair> HandleAsync(RefreshCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);

        // The row lock serializes two refreshes with the same token: the second sees the first's rotation.
        var token = string.IsNullOrEmpty(command.RefreshToken)
            ? null
            : await refreshTokens.FindByHashForUpdateAsync(RefreshTokens.Hash(command.RefreshToken), cancellationToken).ConfigureAwait(false);
        var session = token is null ? null : await sessions.FindAsync(token.SessionId, cancellationToken).ConfigureAwait(false);
        if (token is null || session is null)
        {
            throw new AuthenticationFailedException(AuthCodes.RefreshInvalid);
        }

        var account = await accounts.FindByIdAsync(session.UserId, cancellationToken).ConfigureAwait(false);
        if (account is null || account.DeactivatedAt is not null)
        {
            throw new AuthenticationFailedException(AuthCodes.AccountDeactivated);
        }

        var successor = token.SuccessorId is { } successorId
            ? await refreshTokens.FindAsync(successorId, cancellationToken).ConfigureAwait(false)
            : null;
        var facts = new RefreshFacts(
            token.ExpiresAt,
            token.ConsumedAt,
            TokenRevoked: token.RevokedAt is not null,
            SuccessorUnused: successor is { ConsumedAt: null, RevokedAt: null },
            SuccessorCopyKept: token.SuccessorProtected is not null,
            session.CreatedAt,
            SessionEnded: !session.IsActive,
            SameDevice: command.BodyDeviceId == session.DeviceId && command.HeaderDeviceId == session.DeviceId);

        switch (RefreshRotation.Decide(facts, now))
        {
            case RefreshDecision.Rotate:
                {
                    var next = RefreshTokens.Create();
                    var nextId = Guid.CreateVersion7(now);
                    var nextExpiresAt = Sessions.RefreshExpiresAt(now, session.CreatedAt);
                    refreshTokens.Add(nextId, session.Id, RefreshTokens.Hash(next), now, nextExpiresAt);
                    await refreshTokens.MarkConsumedAsync(token.Id, now, nextId, protector.Protect(next), cancellationToken).ConfigureAwait(false);

                    // This token is being used, so its predecessor can no longer hand it out: erase that copy
                    // now (ADR-0012 clarifications); the minutely job only handles successors never used.
                    await refreshTokens.ClearPredecessorCopyAsync(token.Id, cancellationToken).ConfigureAwait(false);
                    return await FinishAsync(transaction, account, session, next, nextExpiresAt, now, cancellationToken).ConfigureAwait(false);
                }

            case RefreshDecision.ReturnSameSuccessor:
                {
                    var same = protector.Unprotect(token.SuccessorProtected!);
                    if (same is null || successor is null)
                    {
                        // The copy can't be read (a lost Data Protection key): treat it like no copy at all.
                        return await RevokeForReuseAsync(transaction, session, now, cancellationToken).ConfigureAwait(false);
                    }

                    return await FinishAsync(transaction, account, session, same, successor.ExpiresAt, now, cancellationToken).ConfigureAwait(false);
                }

            case RefreshDecision.ReuseDetected:
                return await RevokeForReuseAsync(transaction, session, now, cancellationToken).ConfigureAwait(false);

            case RefreshDecision.Expired:
                await sessions.EndAsync(session.Id, SessionEndReason.Expired, now, cancellationToken).ConfigureAwait(false);
                await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
                throw new AuthenticationFailedException(AuthCodes.RefreshInvalid);

            default:
                throw new AuthenticationFailedException(
                    session.EndReason == SessionEndReason.AccountDeactivated ? AuthCodes.AccountDeactivated : AuthCodes.SessionRevoked);
        }
    }

    private async Task<TokenPair> FinishAsync(
        IUnitOfWorkTransaction transaction,
        Account account,
        Session session,
        string refreshToken,
        DateTimeOffset refreshExpiresAt,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        await sessions.TouchAsync(session.Id, now, cancellationToken).ConfigureAwait(false);
        var access = accessTokens.Issue(account.Id, session.Id, now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return new TokenPair(
            access.Token, access.ExpiresAt, refreshToken, refreshExpiresAt,
            new SignedInUser(account.Id, account.Email, account.EmailConfirmed));
    }

    private async Task<TokenPair> RevokeForReuseAsync(
        IUnitOfWorkTransaction transaction, Session session, DateTimeOffset now, CancellationToken cancellationToken)
    {
        await sessions.EndAsync(session.Id, SessionEndReason.RefreshReuse, now, cancellationToken).ConfigureAwait(false);
        audit.Add(
            new AuditEvent(
                AuditEvents.RefreshReuseDetected, AuditEvents.ActorSystem, null, AuditEvents.TargetSession, session.Id,
                new Dictionary<string, string>(StringComparer.Ordinal) { ["user_id"] = session.UserId.ToString("D") }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        throw new AuthenticationFailedException(AuthCodes.RefreshReuseDetected);
    }
}

/// <summary>The minutely job's work: erase kept successor copies whose 60-second window has passed (ADR-0012).</summary>
public sealed record EraseRefreshGraceCopiesCommand;

public sealed class EraseRefreshGraceCopiesHandler(IUnitOfWork unitOfWork, IRefreshTokenStore refreshTokens, TimeProvider time)
    : ICommandHandler<EraseRefreshGraceCopiesCommand, int>
{
    public async Task<int> HandleAsync(EraseRefreshGraceCopiesCommand command, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var erased = await refreshTokens.EraseSuccessorCopiesAsync(time.GetUtcNow() - RefreshRotation.GraceWindow, cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return erased;
    }
}
