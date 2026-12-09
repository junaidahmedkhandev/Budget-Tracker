using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kitaab.Infrastructure.Identity;

/// <summary>
/// The purge's SQL (the 2B2 plan). The lookups by a user ID inside JSON use exactly <c>details -&gt;&gt; 'user_id' = $id</c>
/// and <c>payload -&gt;&gt; 'userId' = $id</c>, with the ID as text and no cast on the column side: the same expressions
/// as the partial indexes <c>ix_audit_details_user_id</c> and <c>ix_outbox_user</c> (migration AccountPurge), or
/// PostgreSQL can't use them (reviewer, 2026-12-09). Every value is a parameter.
/// </summary>
internal sealed class EfAccountPurgeStore(KitaabDbContext db) : IAccountPurgeStore
{
    public async Task<IReadOnlyList<PurgeCandidate>> ListDueAsync(DateTimeOffset now, PurgeCandidate? after, int limit, CancellationToken cancellationToken)
    {
        // ix_users_purge_after is on (purge_after, id) where purge_after is not null: the order and the cursor.
        var rows = after is null
            ? db.Database.SqlQuery<CandidateRow>(
                $"""
                 select id as "Id", purge_after as "PurgeAfter" from identity.users
                 where deactivated_at is not null and purge_after is not null and purge_after <= {now}
                 order by purge_after, id
                 limit {limit}
                 """)
            : db.Database.SqlQuery<CandidateRow>(
                $"""
                 select id as "Id", purge_after as "PurgeAfter" from identity.users
                 where deactivated_at is not null and purge_after is not null and purge_after <= {now}
                   and (purge_after, id) > ({after.PurgeAfter}, {after.Id})
                 order by purge_after, id
                 limit {limit}
                 """);
        var list = await rows.ToListAsync(cancellationToken).ConfigureAwait(false);
        return [.. list.Select(r => new PurgeCandidate(r.Id, r.PurgeAfter))];
    }

    public async Task<Account?> LockDueAsync(Guid id, DateTimeOffset now, CancellationToken cancellationToken)
    {
        // SKIP LOCKED: a restore or a revert holding the row (it will clear purge_after) makes the purge pass it by.
        // The due check is repeated here, under the lock, with the caller's clock.
        var user = await db.Users
            .FromSql(
                $"""
                 select * from identity.users
                 where id = {id} and deactivated_at is not null and purge_after is not null and purge_after <= {now}
                 for update skip locked
                 """)
            .AsNoTracking()
            .FirstOrDefaultAsync(cancellationToken).ConfigureAwait(false);
        return user is null ? null : EfAccountStore.ToAccount(user);
    }

    /// <summary>
    /// The audit pseudonymization. @user and @pseudonym are uuids, @id and @replacement their "D" text. The user ID
    /// appears in details only under user_id (AuditEvent's rule), written as ToString("D"); the replace covers it
    /// wherever it is in a row found by any of the three indexed lookups. An integration test EXPLAINs this text.
    /// </summary>
    internal const string PseudonymizeAuditSql = """
        update identity.audit_events set
            actor_id = case when actor_id = @user then @pseudonym else actor_id end,
            target_id = case when target_id = @user then @pseudonym else target_id end,
            details = replace(details::text, @id, @replacement)::jsonb
        where actor_id = @user or target_id = @user or details ->> 'user_id' = @id
        """;

    /// <summary>The user's outbox rows; @id is the user ID's "D" text. An integration test EXPLAINs this text.</summary>
    internal const string DeleteOutboxSql = "delete from notifications.outbox_messages where payload ->> 'userId' = @id";

    public Task<int> PseudonymizeAuditAsync(Guid userId, Guid pseudonym, CancellationToken cancellationToken) =>
        db.Database.ExecuteSqlRawAsync(
            PseudonymizeAuditSql,
            [
                new NpgsqlParameter<Guid>("user", userId),
                new NpgsqlParameter<Guid>("pseudonym", pseudonym),
                new NpgsqlParameter<string>("id", userId.ToString("D")),
                new NpgsqlParameter<string>("replacement", pseudonym.ToString("D")),
            ],
            cancellationToken);

    public Task<int> DeleteOutboxAsync(Guid userId, CancellationToken cancellationToken) =>
        db.Database.ExecuteSqlRawAsync(DeleteOutboxSql, [new NpgsqlParameter<string>("id", userId.ToString("D"))], cancellationToken);

    public Task DeleteAccountAsync(Guid userId, CancellationToken cancellationToken) =>
        db.Database.ExecuteSqlAsync($"delete from identity.users where id = {userId}", cancellationToken);

    private sealed class CandidateRow
    {
        public Guid Id { get; set; }

        public DateTimeOffset PurgeAfter { get; set; }
    }
}

/// <summary>The retention job's deletes (the 2B2 plan, "Retention"), each one statement on an indexed column.</summary>
internal sealed class EfRetentionStore(KitaabDbContext db) : IRetentionStore
{
    public Task<int> DeleteAuditEventsBeforeAsync(DateTimeOffset occurredBefore, CancellationToken cancellationToken) =>
        db.AuditEvents.Where(e => e.OccurredAt < occurredBefore).ExecuteDeleteAsync(cancellationToken);

    public Task<int> DeleteProcessedOutboxBeforeAsync(DateTimeOffset processedBefore, CancellationToken cancellationToken) =>
        db.OutboxMessages.Where(m => m.ProcessedAt != null && m.ProcessedAt < processedBefore).ExecuteDeleteAsync(cancellationToken);

    public Task<int> DeleteRefreshTokensExpiredBeforeAsync(DateTimeOffset expiredBefore, CancellationToken cancellationToken) =>
        db.RefreshTokens.Where(t => t.ExpiresAt < expiredBefore).ExecuteDeleteAsync(cancellationToken);

    public Task<int> DeleteExpiredEmailChangeRequestsAsync(DateTimeOffset now, CancellationToken cancellationToken) =>
        db.EmailChangeRequests.Where(r => r.ExpiresAt <= now).ExecuteDeleteAsync(cancellationToken);

    public Task<int> DeleteExpiredEmailChangesAsync(DateTimeOffset now, CancellationToken cancellationToken) =>
        db.EmailChanges.Where(c => c.ExpiresAt <= now).ExecuteDeleteAsync(cancellationToken);

    public Task<int> DeleteExpiredUsedReauthTokensAsync(DateTimeOffset now, CancellationToken cancellationToken) =>
        db.UsedReauthTokens.Where(t => t.ExpiresAt <= now).ExecuteDeleteAsync(cancellationToken);
}
