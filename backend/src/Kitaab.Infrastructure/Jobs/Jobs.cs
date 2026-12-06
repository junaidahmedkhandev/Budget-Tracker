using System.ComponentModel.DataAnnotations;
using Hangfire;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Email;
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

/// <summary>Registers the recurring jobs when the API starts. Every schedule is in UTC.</summary>
internal sealed class RecurringJobsRegistration(IRecurringJobManager recurring, Microsoft.Extensions.Options.IOptions<JobsOptions> options) : IHostedService
{
    public const string OutboxSweep = "outbox-sweep";
    public const string RefreshGraceErase = "refresh-grace-erase";
    public const string LoginThrottlePurge = "login-throttle-purge";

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
        return Task.CompletedTask;
    }

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
