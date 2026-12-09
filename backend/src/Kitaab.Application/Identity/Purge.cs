using System.Data.Common;
using System.Globalization;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.Application.Identity;

/// <summary>A deleted account due for the purge, in the purge's order (<see cref="PurgeAfter"/>, then <see cref="Id"/>).</summary>
public sealed record PurgeCandidate(Guid Id, DateTimeOffset PurgeAfter);

/// <summary>The purge's own reads and writes (F37, ADR-0020, the 2B2 plan).</summary>
public interface IAccountPurgeStore
{
    /// <summary>
    /// Up to <paramref name="limit"/> accounts due at <paramref name="now"/>, in (purge_after, id) order and strictly
    /// after <paramref name="after"/>, with no lock. The cursor always moves on, so a failing account can't loop.
    /// </summary>
    Task<IReadOnlyList<PurgeCandidate>> ListDueAsync(DateTimeOffset now, PurgeCandidate? after, int limit, CancellationToken cancellationToken);

    /// <summary>
    /// Locks the account's row (FOR UPDATE SKIP LOCKED) if it's still due at <paramref name="now"/>
    /// (<see cref="AccountDeletion.IsDue"/>), in the caller's transaction. Null when another transaction holds it
    /// (a restore or revert in progress) or it's no longer due (restored), so the purge and a recovery never both apply.
    /// </summary>
    Task<Account?> LockDueAsync(Guid id, DateTimeOffset now, CancellationToken cancellationToken);

    /// <summary>
    /// Replaces the user's ID with <paramref name="pseudonym"/> in the audit events that name it: in
    /// <c>actor_id</c>, <c>target_id</c> and anywhere in <c>details</c>, for the rows found by those two columns and
    /// <c>details-&gt;&gt;'user_id'</c> (AuditEvent's rule), all indexed. Returns how many rows changed.
    /// </summary>
    Task<int> PseudonymizeAuditAsync(Guid userId, Guid pseudonym, CancellationToken cancellationToken);

    /// <summary>Deletes the user's outbox rows (<c>payload-&gt;&gt;'userId'</c>), sent or not; returns how many.</summary>
    Task<int> DeleteOutboxAsync(Guid userId, CancellationToken cancellationToken);

    /// <summary>
    /// Deletes the user row; the database cascades to its sessions (and their refresh tokens and used reauthTokens),
    /// logins, claims, tokens, email-change rows and plan.
    /// </summary>
    Task DeleteAccountAsync(Guid userId, CancellationToken cancellationToken);
}

/// <summary>The daily purge's work (F37): every deleted account past its purge time.</summary>
public sealed record PurgeAccountsCommand;

/// <summary>Why one account's purge failed: the exception's type and, for a database error, its SQLSTATE. Never a message, which can quote key values.</summary>
public sealed record PurgeFailure(string ExceptionType, string? SqlState);

/// <summary>Counts only: purged, skipped (held by a restore or no longer due) and failed (tried again on the next run).</summary>
public sealed record PurgeAccountsResult(int Purged, int Skipped, IReadOnlyList<PurgeFailure> Failures);

/// <summary>
/// Purges deleted accounts past <c>purge_after</c> (the 2B2 plan, "The purge"). Candidates come in batches in
/// (purge_after, id) order, always after the last one seen; each account is purged in its own transaction, under
/// its row lock taken with SKIP LOCKED and checked again. For each account:
/// <list type="bullet">
/// <item>its audit events are pseudonymized with one new UUID per account, and no mapping is kept (ADR-0020). It's a v7
/// (PLAN §6.12): its time part is the purge time, which the account_purged event records anyway, and its 74
/// random bits can't be linked back to the account;</item>
/// <item>its outbox rows are deleted;</item>
/// <item>the login-throttle rows of its current and every old address are deleted;</item>
/// <item>its email-change request and records are deleted, which ends the reservation of its old addresses;</item>
/// <item>the <see cref="IAccountPurgeStep"/>s of later phases run;</item>
/// <item>the user row is deleted with the cascade, and <c>account_purged</c> is recorded against the pseudonym.</item>
/// </list>
/// A failing account is rolled back alone and skipped for this run; the next run tries it again. The command
/// takes no user ID, so nothing about an account reaches Hangfire's stored jobs.
/// </summary>
public sealed class PurgeAccountsHandler(
    IUnitOfWork unitOfWork,
    IAccountPurgeStore purge,
    IEmailChangeStore emailChanges,
    ILoginThrottleStore throttle,
    IEmailHasher emailHasher,
    IEnumerable<IAccountPurgeStep> steps,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<PurgeAccountsCommand, PurgeAccountsResult>
{
    public const int BatchSize = 50;

    public async Task<PurgeAccountsResult> HandleAsync(PurgeAccountsCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        var (purged, skipped) = (0, 0);
        var failures = new List<PurgeFailure>();
        PurgeCandidate? after = null;
        while (true)
        {
            var batch = await purge.ListDueAsync(now, after, BatchSize, cancellationToken).ConfigureAwait(false);
            foreach (var candidate in batch)
            {
                after = candidate;
                try
                {
                    if (await PurgeOneAsync(candidate.Id, cancellationToken).ConfigureAwait(false))
                    {
                        purged++;
                    }
                    else
                    {
                        skipped++;
                    }
                }
                catch (Exception exception) when (exception is not OperationCanceledException and not OutOfMemoryException)
                {
                    failures.Add(Describe(exception));
                }
            }

            if (batch.Count < BatchSize)
            {
                return new PurgeAccountsResult(purged, skipped, failures);
            }
        }
    }

    private async Task<bool> PurgeOneAsync(Guid userId, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();
        var account = await purge.LockDueAsync(userId, now, cancellationToken).ConfigureAwait(false);
        if (account is null)
        {
            return false;
        }

        var addresses = (await emailChanges.ListChangesAsync(userId, cancellationToken).ConfigureAwait(false))
            .Select(c => c.OldNormalizedEmail)
            .Append(account.NormalizedEmail)
            .Distinct(StringComparer.Ordinal)
            .ToList();
        var pseudonym = Guid.CreateVersion7(now);
        var auditRows = await purge.PseudonymizeAuditAsync(userId, pseudonym, cancellationToken).ConfigureAwait(false);
        var outboxRows = await purge.DeleteOutboxAsync(userId, cancellationToken).ConfigureAwait(false);
        foreach (var address in addresses)
        {
            await throttle.ClearAsync(emailHasher.Hash(address), cancellationToken).ConfigureAwait(false);
        }

        await emailChanges.DeleteRequestAsync(userId, cancellationToken).ConfigureAwait(false);
        await emailChanges.DeleteChangesAsync(userId, cancellationToken).ConfigureAwait(false);
        foreach (var step in steps)
        {
            await step.PurgeAsync(userId, cancellationToken).ConfigureAwait(false);
        }

        await purge.DeleteAccountAsync(userId, cancellationToken).ConfigureAwait(false);
        audit.Add(
            new AuditEvent(
                AuditEvents.AccountPurged, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, pseudonym,
                new Dictionary<string, string>(StringComparer.Ordinal)
                {
                    ["audit_events_pseudonymized"] = auditRows.ToString(CultureInfo.InvariantCulture),
                    ["outbox_rows_deleted"] = outboxRows.ToString(CultureInfo.InvariantCulture),
                }),
            now);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return true;
    }

    /// <summary>The exception's type and the first SQLSTATE in its chain; never its message (Npgsql's detail can quote key values).</summary>
    private static PurgeFailure Describe(Exception exception)
    {
        for (var current = exception; current is not null; current = current.InnerException)
        {
            if (current is DbException { SqlState: { } sqlState })
            {
                return new PurgeFailure(exception.GetType().Name, sqlState);
            }
        }

        return new PurgeFailure(exception.GetType().Name, null);
    }
}

/// <summary>How long each kind of row is kept (PLAN §7 retention, ADR-0020; the 2B2 plan).</summary>
public static class RetentionPolicy
{
    /// <summary>Audit events: 12 months (ADR-0020).</summary>
    public static DateTimeOffset AuditEventsBefore(DateTimeOffset now) => now.AddMonths(-12);

    /// <summary>Sent (or given up) outbox rows: 7 days after they were processed.</summary>
    public static readonly TimeSpan ProcessedOutbox = TimeSpan.FromDays(7);

    /// <summary>Refresh tokens: 30 days after they expired.</summary>
    public static readonly TimeSpan RefreshTokensAfterExpiry = TimeSpan.FromDays(30);
}

/// <summary>The retention job's deletes, one statement each.</summary>
public interface IRetentionStore
{
    Task<int> DeleteAuditEventsBeforeAsync(DateTimeOffset occurredBefore, CancellationToken cancellationToken);

    Task<int> DeleteProcessedOutboxBeforeAsync(DateTimeOffset processedBefore, CancellationToken cancellationToken);

    Task<int> DeleteRefreshTokensExpiredBeforeAsync(DateTimeOffset expiredBefore, CancellationToken cancellationToken);

    Task<int> DeleteExpiredEmailChangeRequestsAsync(DateTimeOffset now, CancellationToken cancellationToken);

    Task<int> DeleteExpiredEmailChangesAsync(DateTimeOffset now, CancellationToken cancellationToken);

    Task<int> DeleteExpiredUsedReauthTokensAsync(DateTimeOffset now, CancellationToken cancellationToken);
}

/// <summary>The daily retention job's work.</summary>
public sealed record RunRetentionCommand;

/// <summary>How many rows of each kind went.</summary>
public sealed record RetentionResult(int AuditEvents, int OutboxRows, int RefreshTokens, int EmailChangeRequests, int EmailChanges, int UsedReauthTokens);

/// <summary>
/// Deletes what's past its retention (the 2B2 plan, "Retention"): audit events after 12 months, processed outbox
/// rows after 7 days, refresh tokens 30 days after they expired, and expired email-change requests, email-change
/// records and used reauthTokens. An expired change record no longer reserves its old address and its revert
/// link no longer works, so deleting it changes nothing a user can see. Each kind in its own short transaction.
/// </summary>
public sealed class RunRetentionHandler(IUnitOfWork unitOfWork, IRetentionStore retention, TimeProvider time)
    : ICommandHandler<RunRetentionCommand, RetentionResult>
{
    public async Task<RetentionResult> HandleAsync(RunRetentionCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);
        var now = time.GetUtcNow();
        return new RetentionResult(
            await InTransactionAsync(ct => retention.DeleteAuditEventsBeforeAsync(RetentionPolicy.AuditEventsBefore(now), ct), cancellationToken).ConfigureAwait(false),
            await InTransactionAsync(ct => retention.DeleteProcessedOutboxBeforeAsync(now - RetentionPolicy.ProcessedOutbox, ct), cancellationToken).ConfigureAwait(false),
            await InTransactionAsync(ct => retention.DeleteRefreshTokensExpiredBeforeAsync(now - RetentionPolicy.RefreshTokensAfterExpiry, ct), cancellationToken).ConfigureAwait(false),
            await InTransactionAsync(ct => retention.DeleteExpiredEmailChangeRequestsAsync(now, ct), cancellationToken).ConfigureAwait(false),
            await InTransactionAsync(ct => retention.DeleteExpiredEmailChangesAsync(now, ct), cancellationToken).ConfigureAwait(false),
            await InTransactionAsync(ct => retention.DeleteExpiredUsedReauthTokensAsync(now, ct), cancellationToken).ConfigureAwait(false));
    }

    private async Task<int> InTransactionAsync(Func<CancellationToken, Task<int>> delete, CancellationToken cancellationToken)
    {
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var deleted = await delete(cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return deleted;
    }
}
