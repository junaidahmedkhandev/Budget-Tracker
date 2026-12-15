using System.Text.Json;
using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Persistence.Identity;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kitaab.Infrastructure.Identity;

internal sealed class EfAccountStore(KitaabDbContext db) : IAccountStore
{
    public async Task<Account?> FindByEmailAsync(string normalizedEmail, CancellationToken cancellationToken)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.NormalizedEmail == normalizedEmail, cancellationToken).ConfigureAwait(false);
        return user is null ? null : ToAccount(user);
    }

    public async Task<Account?> FindByIdAsync(Guid id, CancellationToken cancellationToken)
    {
        var user = await db.Users.FindAsync([id], cancellationToken).ConfigureAwait(false);
        return user is null ? null : ToAccount(user);
    }

    public async Task<Account?> FindByIdForUpdateAsync(Guid id, CancellationToken cancellationToken)
    {
        var user = await db.Users
            .FromSql($"select * from identity.users where id = {id} for update")
            .FirstOrDefaultAsync(cancellationToken).ConfigureAwait(false);
        if (user is null)
        {
            return null;
        }

        // The row is locked now; an instance tracked from an earlier read in this request would still hold
        // the values from before the lock (say, a security stamp a concurrent request has since rotated).
        await db.Entry(user).ReloadAsync(cancellationToken).ConfigureAwait(false);
        return ToAccount(user);
    }

    public void Add(Account account, DateTimeOffset createdAt)
    {
        ArgumentNullException.ThrowIfNull(account);
        db.Users.Add(new User
        {
            Id = account.Id,
            Email = account.Email,
            NormalizedEmail = account.NormalizedEmail,
            EmailConfirmed = account.EmailConfirmed,
            PasswordHash = account.PasswordHash,
            SecurityStamp = account.SecurityStamp,
            ConcurrencyStamp = SecurityStamps.Create(),
            Locale = account.Locale,
            PasswordUnconfirmed = account.PasswordUnconfirmed,
            CreatedAt = createdAt,
            LockoutEnabled = false,
        });
    }

    public async Task ConfirmEmailAsync(Guid id, string newSecurityStamp, bool confirmPassword, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.EmailConfirmed = true;
        user.SecurityStamp = newSecurityStamp;
        if (confirmPassword)
        {
            user.PasswordUnconfirmed = false;
        }
    }

    public async Task SetPasswordAsync(Guid id, string passwordHash, string newSecurityStamp, bool confirmEmail, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.PasswordHash = passwordHash;
        user.SecurityStamp = newSecurityStamp;
        user.EmailConfirmed |= confirmEmail;
        user.PasswordUnconfirmed = false; // set through an emailed link, which proves the inbox
    }

    public async Task RehashPasswordAsync(Guid id, string passwordHash, CancellationToken cancellationToken) =>
        (await RequireAsync(id, cancellationToken).ConfigureAwait(false)).PasswordHash = passwordHash;

    public async Task RecordSignInAsync(Guid id, DateTimeOffset at, CancellationToken cancellationToken) =>
        (await RequireAsync(id, cancellationToken).ConfigureAwait(false)).LastSignInAt = at;

    public async Task ChangePasswordAsync(Guid id, string passwordHash, string newSecurityStamp, CancellationToken cancellationToken)
    {
        // PasswordUnconfirmed and EmailConfirmed are left as they are (PLAN §10.2).
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.PasswordHash = passwordHash;
        user.SecurityStamp = newSecurityStamp;
    }

    public async Task SetLocaleAsync(Guid id, string locale, CancellationToken cancellationToken) =>
        (await RequireAsync(id, cancellationToken).ConfigureAwait(false)).Locale = locale;

    public async Task ChangeEmailAsync(Guid id, string email, string normalizedEmail, string newSecurityStamp, bool confirmPassword, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.Email = email;
        user.NormalizedEmail = normalizedEmail;
        user.EmailConfirmed = true;
        user.SecurityStamp = newSecurityStamp;
        if (confirmPassword)
        {
            user.PasswordUnconfirmed = false;
        }
    }

    public async Task RevertEmailAsync(Guid id, string email, string normalizedEmail, string newSecurityStamp, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.Email = email;
        user.NormalizedEmail = normalizedEmail;
        user.EmailConfirmed = true;
        user.SecurityStamp = newSecurityStamp;
        user.PasswordHash = null; // whoever changed the address may know it; the reset link sets a new one
        user.PasswordUnconfirmed = false;
    }

    public async Task DeactivateAsync(Guid id, DateTimeOffset at, DateTimeOffset purgeAfter, string newSecurityStamp, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.DeactivatedAt = at;
        user.PurgeAfter = purgeAfter;
        user.SecurityStamp = newSecurityStamp;
    }

    public async Task RestoreAsync(Guid id, string passwordHash, string newSecurityStamp, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.DeactivatedAt = null;
        user.PurgeAfter = null;
        user.PasswordHash = passwordHash;
        user.SecurityStamp = newSecurityStamp;
        user.EmailConfirmed = true; // set through an emailed link, which proves the inbox
        user.PasswordUnconfirmed = false;
    }

    public async Task<bool> LockExistingForKeyShareAsync(Guid id, CancellationToken cancellationToken)
    {
        var locked = await db.Database
            .SqlQuery<int>($"select 1 as \"Value\" from identity.users where id = {id} for key share")
            .ToListAsync(cancellationToken).ConfigureAwait(false);
        return locked.Count == 1;
    }

    public async Task ReactivateAsync(Guid id, CancellationToken cancellationToken)
    {
        var user = await RequireAsync(id, cancellationToken).ConfigureAwait(false);
        user.DeactivatedAt = null;
        user.PurgeAfter = null;
    }

    private async Task<User> RequireAsync(Guid id, CancellationToken cancellationToken) =>
        await db.Users.FindAsync([id], cancellationToken).ConfigureAwait(false)
        ?? throw new InvalidOperationException("The account doesn't exist.");

    internal static Account ToAccount(User user) => new(
        user.Id, user.Email!, user.NormalizedEmail!, user.EmailConfirmed, user.PasswordHash, user.SecurityStamp!, user.Locale, user.DeactivatedAt, user.PasswordUnconfirmed,
        user.CreatedAt, user.PurgeAfter);
}

/// <summary>identity.user_logins (Identity's standard table), keyed by (provider, provider key).</summary>
internal sealed class EfExternalLoginStore(KitaabDbContext db) : IExternalLoginStore
{
    public async Task<Guid?> FindUserAsync(string provider, string providerKey, CancellationToken cancellationToken)
    {
        var login = await db.UserLogins.AsNoTracking()
            .FirstOrDefaultAsync(l => l.LoginProvider == provider && l.ProviderKey == providerKey, cancellationToken).ConfigureAwait(false);
        return login?.UserId;
    }

    public async Task<IReadOnlyList<string>> ListProvidersAsync(Guid userId, CancellationToken cancellationToken) =>
        await db.UserLogins.AsNoTracking()
            .Where(l => l.UserId == userId).Select(l => l.LoginProvider).Distinct()
            .ToListAsync(cancellationToken).ConfigureAwait(false);

    public Task<bool> IsLinkedAsync(Guid userId, string provider, string providerKey, CancellationToken cancellationToken) =>
        db.UserLogins.AnyAsync(l => l.UserId == userId && l.LoginProvider == provider && l.ProviderKey == providerKey, cancellationToken);

    public async Task<IReadOnlyList<ExternalLogin>> ListAsync(Guid userId, CancellationToken cancellationToken) =>
        await db.UserLogins.AsNoTracking()
            .Where(l => l.UserId == userId)
            .Select(l => new ExternalLogin(l.LoginProvider, l.ProviderDisplayName, l.InboxProven))
            .ToListAsync(cancellationToken).ConfigureAwait(false);

    public void Add(Guid userId, string provider, string providerKey, bool inboxProven, string? displayName = null) =>
        db.UserLogins.Add(new UserLogin
        {
            UserId = userId,
            LoginProvider = provider,
            ProviderKey = providerKey,
            ProviderDisplayName = displayName,
            InboxProven = inboxProven,
        });

    public Task<int> RemoveProviderAsync(Guid userId, string provider, CancellationToken cancellationToken) =>
        db.UserLogins.Where(l => l.UserId == userId && l.LoginProvider == provider).ExecuteDeleteAsync(cancellationToken);

    public Task<bool> HasUnprovenAsync(Guid userId, CancellationToken cancellationToken) =>
        db.UserLogins.AnyAsync(l => l.UserId == userId && !l.InboxProven, cancellationToken);

    public Task MarkInboxProvenAsync(Guid userId, CancellationToken cancellationToken) =>
        db.UserLogins.Where(l => l.UserId == userId && !l.InboxProven)
            .ExecuteUpdateAsync(set => set.SetProperty(l => l.InboxProven, true), cancellationToken);

    public Task<int> MarkInboxUnprovenAsync(Guid userId, CancellationToken cancellationToken) =>
        db.UserLogins.Where(l => l.UserId == userId && l.InboxProven)
            .ExecuteUpdateAsync(set => set.SetProperty(l => l.InboxProven, false), cancellationToken);

    public async Task<IReadOnlyList<ExternalLogin>> RemoveUnprovenAsync(Guid userId, CancellationToken cancellationToken)
    {
        // Read, then delete exactly those rows (the account row is locked by the caller's transaction).
        var unproven = await db.UserLogins.AsNoTracking()
            .Where(l => l.UserId == userId && !l.InboxProven)
            .Select(l => new { l.LoginProvider, l.ProviderKey, l.ProviderDisplayName })
            .ToListAsync(cancellationToken).ConfigureAwait(false);
        foreach (var login in unproven)
        {
            await db.UserLogins
                .Where(l => l.LoginProvider == login.LoginProvider && l.ProviderKey == login.ProviderKey)
                .ExecuteDeleteAsync(cancellationToken).ConfigureAwait(false);
        }

        return [.. unproven.Select(l => new ExternalLogin(l.LoginProvider, l.ProviderDisplayName, InboxProven: false))];
    }

    public Task<int> RemoveAllAsync(Guid userId, CancellationToken cancellationToken) =>
        db.UserLogins.Where(l => l.UserId == userId).ExecuteDeleteAsync(cancellationToken);
}

internal sealed class EfSessionStore(KitaabDbContext db) : ISessionStore
{
    private static readonly string[] NormalEndings =
        [.. Enum.GetValues<SessionEndReason>().Where(Sessions.EndedNormally).Select(Sessions.ToStored)];

    public async Task<Session?> FindAsync(Guid sessionId, CancellationToken cancellationToken)
    {
        var session = await db.Sessions.FindAsync([sessionId], cancellationToken).ConfigureAwait(false);
        return session is null ? null : ToSession(session);
    }

    public async Task<Session?> FindActiveAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken)
    {
        var session = await db.Sessions
            .FirstOrDefaultAsync(s => s.UserId == userId && s.DeviceId == deviceId && s.RevokedAt == null, cancellationToken)
            .ConfigureAwait(false);
        return session is null ? null : ToSession(session);
    }

    public Task<bool> IsKnownDeviceAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken) =>
        db.Sessions.AnyAsync(
            s => s.UserId == userId && s.DeviceId == deviceId && (s.RevokedAt == null || NormalEndings.Contains(s.RevokeReason!)),
            cancellationToken);

    public Task<bool> HasEverSignedInOnAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken) =>
        db.Sessions.AnyAsync(s => s.UserId == userId && s.DeviceId == deviceId, cancellationToken);

    public Task<bool> HasEverSignedInAsync(Guid userId, CancellationToken cancellationToken) =>
        db.Sessions.AnyAsync(s => s.UserId == userId, cancellationToken);

    public async Task<IReadOnlyList<Session>> ListActiveAsync(Guid userId, CancellationToken cancellationToken)
    {
        var sessions = await db.Sessions.AsNoTracking()
            .Where(s => s.UserId == userId && s.RevokedAt == null)
            .ToListAsync(cancellationToken).ConfigureAwait(false);
        return [.. sessions.Select(ToSession)];
    }

    public void Add(Session session)
    {
        ArgumentNullException.ThrowIfNull(session);
        db.Sessions.Add(new SessionEntity
        {
            Id = session.Id,
            UserId = session.UserId,
            DeviceId = session.DeviceId,
            DeviceName = session.DeviceName,
            Platform = session.Platform,
            AppVersion = session.AppVersion,
            CreatedAt = session.CreatedAt,
            LastSeenAt = session.LastSeenAt,
        });
    }

    public async Task EndAsync(Guid sessionId, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var session = await db.Sessions.FindAsync([sessionId], cancellationToken).ConfigureAwait(false);
        if (session is null || session.RevokedAt is not null)
        {
            return;
        }

        session.RevokedAt = at;
        session.RevokeReason = Sessions.ToStored(reason);

        // The row must be ended before a new active one for the same device is inserted (unique index).
        await db.SaveChangesAsync(cancellationToken).ConfigureAwait(false);
        await RevokeTokensAsync([sessionId], at, cancellationToken).ConfigureAwait(false);
    }

    public async Task<int> EndAllAsync(Guid userId, Guid? except, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var sessions = await db.Sessions
            .Where(s => s.UserId == userId && s.RevokedAt == null && s.Id != except)
            .ToListAsync(cancellationToken).ConfigureAwait(false);
        foreach (var session in sessions)
        {
            session.RevokedAt = at;
            session.RevokeReason = Sessions.ToStored(reason);
        }

        await db.SaveChangesAsync(cancellationToken).ConfigureAwait(false);
        await RevokeTokensAsync([.. sessions.Select(s => s.Id)], at, cancellationToken).ConfigureAwait(false);
        return sessions.Count;
    }

    public async Task TouchAsync(Guid sessionId, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var session = await db.Sessions.FindAsync([sessionId], cancellationToken).ConfigureAwait(false);
        if (session is not null)
        {
            session.LastSeenAt = at;
        }
    }

    public async Task<int> RecordReauthFailureAsync(Guid sessionId, CancellationToken cancellationToken)
    {
        // One atomic increment (the row is locked until the transaction ends), then the count it left.
        await db.Sessions.Where(s => s.Id == sessionId)
            .ExecuteUpdateAsync(set => set.SetProperty(s => s.ReauthFailures, s => s.ReauthFailures + 1), cancellationToken).ConfigureAwait(false);
        return await db.Sessions.AsNoTracking().Where(s => s.Id == sessionId).Select(s => s.ReauthFailures)
            .SingleAsync(cancellationToken).ConfigureAwait(false);
    }

    public Task ResetReauthFailuresAsync(Guid sessionId, CancellationToken cancellationToken) =>
        db.Sessions.Where(s => s.Id == sessionId && s.ReauthFailures != 0)
            .ExecuteUpdateAsync(set => set.SetProperty(s => s.ReauthFailures, 0), cancellationToken);

    /// <summary>Revokes every token of the sessions and erases their kept copies, in the same transaction.</summary>
    private Task<int> RevokeTokensAsync(Guid[] sessionIds, DateTimeOffset at, CancellationToken cancellationToken) =>
        sessionIds.Length == 0
            ? Task.FromResult(0)
            : db.RefreshTokens
                .Where(t => sessionIds.Contains(t.SessionId) && t.RevokedAt == null)
                .ExecuteUpdateAsync(set => set.SetProperty(t => t.RevokedAt, at).SetProperty(t => t.SuccessorProtected, (string?)null), cancellationToken);

    private static Session ToSession(SessionEntity s) => new(
        s.Id, s.UserId, s.DeviceId, s.DeviceName, s.Platform, s.AppVersion, s.CreatedAt, s.LastSeenAt, s.RevokedAt,
        s.RevokeReason is null ? null : Sessions.FromStored(s.RevokeReason));
}

internal sealed class EfRefreshTokenStore(KitaabDbContext db) : IRefreshTokenStore
{
    public async Task<RefreshTokenRow?> FindByHashForUpdateAsync(byte[] tokenHash, CancellationToken cancellationToken)
    {
        // FOR UPDATE: a second refresh with the same token waits here until the first commits (ADR-0012).
        var token = await db.RefreshTokens
            .FromSql($"select * from identity.refresh_tokens where token_hash = {tokenHash} for update")
            .FirstOrDefaultAsync(cancellationToken).ConfigureAwait(false);
        return token is null ? null : ToRow(token);
    }

    public async Task<RefreshTokenRow?> FindAsync(Guid id, CancellationToken cancellationToken)
    {
        var token = await db.RefreshTokens.FindAsync([id], cancellationToken).ConfigureAwait(false);
        return token is null ? null : ToRow(token);
    }

    public void Add(Guid id, Guid sessionId, byte[] tokenHash, DateTimeOffset createdAt, DateTimeOffset expiresAt) =>
        db.RefreshTokens.Add(new RefreshTokenEntity
        {
            Id = id,
            SessionId = sessionId,
            TokenHash = tokenHash,
            CreatedAt = createdAt,
            ExpiresAt = expiresAt,
        });

    public async Task MarkConsumedAsync(Guid id, DateTimeOffset at, Guid successorId, string successorProtected, CancellationToken cancellationToken)
    {
        var token = await db.RefreshTokens.FindAsync([id], cancellationToken).ConfigureAwait(false)
            ?? throw new InvalidOperationException("The refresh token doesn't exist.");
        token.ConsumedAt = at;
        token.SuccessorId = successorId;
        token.SuccessorProtected = successorProtected;
    }

    public Task<int> EraseSuccessorCopiesAsync(DateTimeOffset consumedBefore, CancellationToken cancellationToken) =>
        db.RefreshTokens
            .Where(t => t.SuccessorProtected != null && t.ConsumedAt < consumedBefore)
            .ExecuteUpdateAsync(set => set.SetProperty(t => t.SuccessorProtected, (string?)null), cancellationToken);

    public Task ClearPredecessorCopyAsync(Guid successorId, CancellationToken cancellationToken) =>
        db.RefreshTokens
            .Where(t => t.SuccessorId == successorId && t.SuccessorProtected != null)
            .ExecuteUpdateAsync(set => set.SetProperty(t => t.SuccessorProtected, (string?)null), cancellationToken);

    private static RefreshTokenRow ToRow(RefreshTokenEntity t) =>
        new(t.Id, t.SessionId, t.ExpiresAt, t.ConsumedAt, t.SuccessorId, t.SuccessorProtected, t.RevokedAt);
}

internal sealed class EfLoginThrottleStore(KitaabDbContext db) : ILoginThrottleStore
{
    public async Task<LoginThrottleState?> GetAsync(byte[] emailHash, CancellationToken cancellationToken)
    {
        var row = await db.LoginThrottle.AsNoTracking()
            .FirstOrDefaultAsync(t => t.EmailHash == emailHash, cancellationToken).ConfigureAwait(false);
        return row is null ? null : new LoginThrottleState(row.Failures, row.LastFailureAt);
    }

    /// <summary>
    /// The claim (PLAN §10.2; owner's 2A review item 2), one statement, so parallel guesses can't all slip
    /// past the wait: the row is inserted, or updated only when the wait has passed, the device is known, or
    /// the row is stale (then the count restarts at 1). The delay expression is
    /// <see cref="LoginThrottle.DelayAfter"/> in SQL; an integration test checks they agree for every count.
    /// It runs on its own connection use, outside any transaction, so it commits at once.
    /// </summary>
    public async Task<LoginThrottleState?> TryClaimAttemptAsync(byte[] emailHash, DateTimeOffset now, bool knownDevice, CancellationToken cancellationToken)
    {
        const string Sql = """
            insert into identity.login_throttle as t (email_hash, failures, last_failure_at)
            values (@hash, 1, @now)
            on conflict (email_hash) do update set
                failures = case when t.last_failure_at <= @now - interval '24 hours' then 1 else least(t.failures + 1, @cap) end,
                last_failure_at = @now
            where @known
               or t.last_failure_at <= @now - interval '24 hours'
               or @now >= t.last_failure_at + make_interval(secs => case
                    when t.failures <= @free then 0
                    when t.failures - @free >= 6 then @max
                    else power(2, t.failures - @free) end)
            returning failures, last_failure_at
            """;

        var connection = db.Database.GetDbConnection();
        await db.Database.OpenConnectionAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            await using var command = connection.CreateCommand();
            command.CommandText = Sql;
            command.Parameters.Add(new NpgsqlParameter("hash", emailHash));
            command.Parameters.Add(new NpgsqlParameter("now", now));
            command.Parameters.Add(new NpgsqlParameter("known", knownDevice));
            command.Parameters.Add(new NpgsqlParameter("cap", LoginThrottle.MaxCountedFailures));
            command.Parameters.Add(new NpgsqlParameter("free", LoginThrottle.FreeFailures));
            command.Parameters.Add(new NpgsqlParameter("max", (int)LoginThrottle.MaxDelay.TotalSeconds));
            await using var reader = await command.ExecuteReaderAsync(cancellationToken).ConfigureAwait(false);
            return await reader.ReadAsync(cancellationToken).ConfigureAwait(false)
                ? new LoginThrottleState(reader.GetInt32(0), reader.GetFieldValue<DateTimeOffset>(1))
                : null;
        }
        finally
        {
            await db.Database.CloseConnectionAsync().ConfigureAwait(false);
        }
    }

    public Task ClearAsync(byte[] emailHash, CancellationToken cancellationToken) =>
        db.LoginThrottle.Where(t => t.EmailHash == emailHash).ExecuteDeleteAsync(cancellationToken);

    public Task<int> PurgeStaleAsync(DateTimeOffset lastFailureBefore, CancellationToken cancellationToken) =>
        db.LoginThrottle.Where(t => t.LastFailureAt < lastFailureBefore).ExecuteDeleteAsync(cancellationToken);
}

/// <summary>identity.used_reauth_tokens (ADR-0028).</summary>
internal sealed class EfUsedReauthTokens(KitaabDbContext db) : IUsedReauthTokens
{
    /// <summary>
    /// One statement in the caller's transaction. A parallel use of the same jti waits on the primary key until
    /// the first transaction ends, then inserts nothing (and so gets false).
    /// </summary>
    public async Task<bool> TryConsumeAsync(ReauthGrant grant, DateTimeOffset usedAt, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(grant);
        var inserted = await db.Database.ExecuteSqlAsync(
            $"""
             insert into identity.used_reauth_tokens (jti, session_id, used_at, expires_at)
             values ({grant.Jti}, {grant.SessionId}, {usedAt}, {grant.ExpiresAt})
             on conflict (jti) do nothing
             """,
            cancellationToken).ConfigureAwait(false);
        return inserted == 1;
    }

    public Task<bool> IsUsedAsync(Guid jti, CancellationToken cancellationToken) =>
        db.UsedReauthTokens.AsNoTracking().AnyAsync(t => t.Jti == jti, cancellationToken);
}

/// <summary>identity.audit_events, written in the caller's transaction with the request's correlation ID.</summary>
internal sealed class EfAuditLog(KitaabDbContext db, IHttpContextAccessor http) : IAuditLog
{
    public void Add(AuditEvent auditEvent, DateTimeOffset at)
    {
        ArgumentNullException.ThrowIfNull(auditEvent);
        db.AuditEvents.Add(new AuditEventEntity
        {
            OccurredAt = at,
            ActorType = auditEvent.ActorType,
            ActorId = auditEvent.ActorId,
            EventType = auditEvent.EventType,
            TargetType = auditEvent.TargetType,
            TargetId = auditEvent.TargetId,
            Details = JsonSerializer.Serialize(auditEvent.Details),
            CorrelationId = http.HttpContext?.TraceIdentifier,
        });
    }
}
