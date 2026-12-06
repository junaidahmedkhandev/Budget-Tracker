using Kitaab.Application.Abstractions;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>The signed-in caller, from a validated access token.</summary>
public sealed record Caller(Guid UserId, Guid SessionId);

/// <summary>POST /v1/auth/logout: ends the caller's session.</summary>
public sealed record LogoutCommand(Caller Caller);

public sealed class LogoutHandler(IUnitOfWork unitOfWork, ISessionStore sessions, IAuditLog audit, TimeProvider time)
    : ICommandHandler<LogoutCommand, Done>
{
    public async Task<Done> HandleAsync(LogoutCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        await sessions.EndAsync(command.Caller.SessionId, SessionEndReason.SignedOut, now, cancellationToken).ConfigureAwait(false);
        audit.Add(SessionCommands.Revoked(command.Caller, command.Caller.SessionId, SessionEndReason.SignedOut), now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>GET /v1/sessions.</summary>
public sealed record ListSessionsQuery(Caller Caller);

public sealed record SessionDto(
    Guid Id,
    string DeviceName,
    string Platform,
    string AppVersion,
    DateTimeOffset CreatedAt,
    DateTimeOffset LastSeenAt,
    bool Current);

public sealed class ListSessionsHandler(ISessionStore sessions) : IQueryHandler<ListSessionsQuery, IReadOnlyList<SessionDto>>
{
    public async Task<IReadOnlyList<SessionDto>> HandleAsync(ListSessionsQuery query, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(query);
        var active = await sessions.ListActiveAsync(query.Caller.UserId, cancellationToken).ConfigureAwait(false);
        return active
            .OrderByDescending(s => s.LastSeenAt)
            .Select(s => new SessionDto(s.Id, s.DeviceName, s.Platform, s.AppVersion, s.CreatedAt, s.LastSeenAt, s.Id == query.Caller.SessionId))
            .ToArray();
    }
}

/// <summary>DELETE /v1/sessions/{id}: one of the caller's own sessions (another user's is a 404).</summary>
public sealed record RevokeSessionCommand(Caller Caller, Guid SessionId);

public sealed class RevokeSessionHandler(IUnitOfWork unitOfWork, ISessionStore sessions, IAuditLog audit, TimeProvider time)
    : ICommandHandler<RevokeSessionCommand, Done>
{
    public const string NotFound = "not_found";

    public async Task<Done> HandleAsync(RevokeSessionCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var session = await sessions.FindAsync(command.SessionId, cancellationToken).ConfigureAwait(false);
        if (session is null || session.UserId != command.Caller.UserId || !session.IsActive)
        {
            throw new NotFoundException(NotFound);
        }

        await sessions.EndAsync(session.Id, SessionEndReason.UserRevoked, now, cancellationToken).ConfigureAwait(false);
        audit.Add(SessionCommands.Revoked(command.Caller, session.Id, SessionEndReason.UserRevoked), now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }
}

/// <summary>DELETE /v1/sessions: every session except the caller's own.</summary>
public sealed record RevokeOtherSessionsCommand(Caller Caller);

public sealed class RevokeOtherSessionsHandler(IUnitOfWork unitOfWork, ISessionStore sessions, IAuditLog audit, TimeProvider time)
    : ICommandHandler<RevokeOtherSessionsCommand, int>
{
    public async Task<int> HandleAsync(RevokeOtherSessionsCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var ended = await sessions.EndAllAsync(command.Caller.UserId, command.Caller.SessionId, SessionEndReason.UserRevoked, now, cancellationToken).ConfigureAwait(false);
        if (ended > 0)
        {
            audit.Add(
                new AuditEvent(
                    AuditEvents.SessionRevoked, AuditEvents.ActorUser, command.Caller.UserId, AuditEvents.TargetUser, command.Caller.UserId,
                    new Dictionary<string, string>(StringComparer.Ordinal)
                    {
                        ["reason"] = Sessions.ToStored(SessionEndReason.UserRevoked),
                        ["count"] = ended.ToString(System.Globalization.CultureInfo.InvariantCulture),
                    }),
                now);
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return ended;
    }
}

/// <summary>
/// Checks the session behind every authenticated request (PLAN §10.2): one lookup, no cache.
/// Returns null when the session is active, otherwise the 401 code.
/// </summary>
public sealed record CheckSessionQuery(Caller Caller);

public sealed class CheckSessionHandler(ISessionStore sessions, IAccountStore accounts) : IQueryHandler<CheckSessionQuery, string?>
{
    public async Task<string?> HandleAsync(CheckSessionQuery query, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(query);
        var session = await sessions.FindAsync(query.Caller.SessionId, cancellationToken).ConfigureAwait(false);
        if (session is null || session.UserId != query.Caller.UserId)
        {
            return AuthCodes.TokenInvalid;
        }

        if (session.EndReason == SessionEndReason.AccountDeactivated)
        {
            return AuthCodes.AccountDeactivated;
        }

        if (!session.IsActive)
        {
            return AuthCodes.SessionRevoked;
        }

        var account = await accounts.FindByIdAsync(session.UserId, cancellationToken).ConfigureAwait(false);
        return account is null || account.DeactivatedAt is not null ? AuthCodes.AccountDeactivated : null;
    }
}

internal static class SessionCommands
{
    public static AuditEvent Revoked(Caller caller, Guid sessionId, SessionEndReason reason) =>
        new(
            AuditEvents.SessionRevoked, AuditEvents.ActorUser, caller.UserId, AuditEvents.TargetSession, sessionId,
            new Dictionary<string, string>(StringComparer.Ordinal) { ["reason"] = Sessions.ToStored(reason) });
}
