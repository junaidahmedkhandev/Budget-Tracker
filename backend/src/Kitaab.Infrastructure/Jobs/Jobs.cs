using System.ComponentModel.DataAnnotations;
using Hangfire;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Email;
using Kitaab.Infrastructure.Identity;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Kitaab.Infrastructure.Jobs;

/// <summary>Settings section "Jobs".</summary>
public sealed class JobsOptions
{
    public const string Section = "Jobs";

    /// <summary>Runs the in-process Hangfire server (PLAN §3.3). Off in tests that don't need jobs.</summary>
    public bool RunServer { get; set; } = true;

    [Range(1, 20)]
    public int WorkerCount { get; set; } = 2;
}

/// <summary>Identity housekeeping run by Hangfire (PLAN §3.3 jobs table).</summary>
public sealed partial class IdentityMaintenanceJobs(
    ICommandHandler<EraseRefreshGraceCopiesCommand, int> eraseGraceCopies,
    ICommandHandler<PurgeLoginThrottleCommand, int> purgeThrottle,
    ILogger<IdentityMaintenanceJobs> logger)
{
    /// <summary>Every minute: erase refresh-grace copies whose 60 s are over (ADR-0012).</summary>
    [AutomaticRetry(Attempts = 0)]
    public async Task EraseRefreshGraceCopiesAsync(CancellationToken cancellationToken)
    {
        var erased = await eraseGraceCopies.HandleAsync(new EraseRefreshGraceCopiesCommand(), cancellationToken).ConfigureAwait(false);
        if (erased > 0)
        {
            LogErased(logger, erased);
        }
    }

    /// <summary>Daily: delete login-throttle rows idle for 24 hours (PLAN §7).</summary>
    public async Task PurgeLoginThrottleAsync(CancellationToken cancellationToken)
    {
        var purged = await purgeThrottle.HandleAsync(new PurgeLoginThrottleCommand(), cancellationToken).ConfigureAwait(false);
        LogPurged(logger, purged);
    }

    [LoggerMessage(EventId = 2301, Level = LogLevel.Debug, Message = "Erased {Count} refresh-grace copies")]
    private static partial void LogErased(ILogger logger, int count);

    [LoggerMessage(EventId = 2302, Level = LogLevel.Information, Message = "Purged {Count} login-throttle rows")]
    private static partial void LogPurged(ILogger logger, int count);
}

/// <summary>
/// The daily account purge and retention (F37, ADR-0020, the 2B2 plan). Neither job takes an argument: the purge
/// sweeps every account past <c>purge_after</c>, so no user ID is ever stored with a Hangfire job. A failing
/// account is reported by exception type and SQLSTATE only, as a warning and a metric; it's tried again the next day.
/// </summary>
public sealed partial class AccountDataJobs(
    ICommandHandler<PurgeAccountsCommand, PurgeAccountsResult> purge,
    ICommandHandler<RunRetentionCommand, RetentionResult> retention,
    KitaabMetrics metrics,
    ILogger<AccountDataJobs> logger)
{
    /// <summary>Daily, 03:30 UTC: purge deleted accounts past their purge time.</summary>
    [AutomaticRetry(Attempts = 0)]
    [DisableConcurrentExecution(timeoutInSeconds: 600)]
    public async Task PurgeAccountsAsync(CancellationToken cancellationToken)
    {
        var result = await purge.HandleAsync(new PurgeAccountsCommand(), cancellationToken).ConfigureAwait(false);
        foreach (var failure in result.Failures)
        {
            metrics.AccountPurgeFailed.Add(1, new KeyValuePair<string, object?>("exception", failure.ExceptionType));
            LogPurgeFailed(logger, failure.ExceptionType, failure.SqlState ?? "none");
        }

        LogPurged(logger, result.Purged, result.Skipped, result.Failures.Count);
    }

    /// <summary>Daily, 04:00 UTC: delete what's past its retention.</summary>
    [AutomaticRetry(Attempts = 0)]
    [DisableConcurrentExecution(timeoutInSeconds: 600)]
    public async Task RunRetentionAsync(CancellationToken cancellationToken)
    {
        var deleted = await retention.HandleAsync(new RunRetentionCommand(), cancellationToken).ConfigureAwait(false);
        LogRetention(
            logger, deleted.AuditEvents, deleted.OutboxRows, deleted.RefreshTokens, deleted.EmailChangeRequests, deleted.EmailChanges, deleted.UsedReauthTokens);
    }

    [LoggerMessage(EventId = 2303, Level = LogLevel.Warning, Message = "An account couldn't be purged ({ExceptionType}, SQLSTATE {SqlState}); it's tried again on the next run")]
    private static partial void LogPurgeFailed(ILogger logger, string exceptionType, string sqlState);

    [LoggerMessage(EventId = 2304, Level = LogLevel.Information, Message = "Account purge: {Purged} purged, {Skipped} skipped, {Failed} failed")]
    private static partial void LogPurged(ILogger logger, int purged, int skipped, int failed);

    [LoggerMessage(
        EventId = 2305, Level = LogLevel.Information,
        Message = "Retention deleted {AuditEvents} audit events, {OutboxRows} outbox rows, {RefreshTokens} refresh tokens, {EmailChangeRequests} email-change requests, {EmailChanges} email-change records, {UsedReauthTokens} used reauthTokens")]
    private static partial void LogRetention(
        ILogger logger, int auditEvents, int outboxRows, int refreshTokens, int emailChangeRequests, int emailChanges, int usedReauthTokens);
}

/// <summary>Registers the recurring jobs when the API starts. Every schedule is in UTC.</summary>
internal sealed class RecurringJobsRegistration(IRecurringJobManager recurring, Microsoft.Extensions.Options.IOptions<JobsOptions> options) : IHostedService
{
    public const string OutboxSweep = "outbox-sweep";
    public const string RefreshGraceErase = "refresh-grace-erase";
    public const string LoginThrottlePurge = "login-throttle-purge";
    public const string AccountPurge = "account-purge";
    public const string Retention = "retention";

    public Task StartAsync(CancellationToken cancellationToken)
    {
        if (!options.Value.RunServer)
        {
            return Task.CompletedTask;
        }

        var utc = new RecurringJobOptions { TimeZone = TimeZoneInfo.Utc };

        // Minute-based: Hangfire has no seconds in its cron (PLAN §3.3). New outbox rows also enqueue a
        // dispatch right after their commit, so this sweep only catches what that missed.
        recurring.AddOrUpdate<OutboxDispatchJob>(OutboxSweep, job => job.RunAsync(CancellationToken.None), Cron.Minutely(), utc);
        recurring.AddOrUpdate<IdentityMaintenanceJobs>(RefreshGraceErase, job => job.EraseRefreshGraceCopiesAsync(CancellationToken.None), Cron.Minutely(), utc);
        recurring.AddOrUpdate<IdentityMaintenanceJobs>(LoginThrottlePurge, job => job.PurgeLoginThrottleAsync(CancellationToken.None), Cron.Daily(3), utc);
        recurring.AddOrUpdate<AccountDataJobs>(AccountPurge, job => job.PurgeAccountsAsync(CancellationToken.None), Cron.Daily(3, 30), utc);
        recurring.AddOrUpdate<AccountDataJobs>(Retention, job => job.RunRetentionAsync(CancellationToken.None), Cron.Daily(4), utc);
        return Task.CompletedTask;
    }

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
