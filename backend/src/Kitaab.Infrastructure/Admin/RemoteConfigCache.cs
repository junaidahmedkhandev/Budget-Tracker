using Kitaab.Application.Admin.RemoteConfig;
using Microsoft.Extensions.Logging;

namespace Kitaab.Infrastructure.Admin;

/// <summary>
/// Remote config for the whole process (PLAN §10.3, Phase 1 review item 4). Every app open asks for it,
/// so a read is cached for <see cref="CacheFor"/>; an admin change is visible within that time.
/// <list type="bullet">
/// <item>A read or parse that fails is cached for the same period, so a bad admin.remote_config row
/// costs one query and one error log per period, not one per request.</item>
/// <item>Meanwhile the last good snapshot is served. It's kept in memory only: after a restart with a bad
/// row, or with the database unreachable, there is none, and
/// <see cref="RemoteConfigUnavailableException"/> is thrown (503; the app keeps its cached config).
/// Serving defaults instead could lift a forced update.</item>
/// <item>A request cancelled by its caller isn't a failure and isn't cached.</item>
/// </list>
/// </summary>
internal sealed partial class RemoteConfigCache(TimeProvider time, ILogger<RemoteConfigCache> logger)
{
    public static readonly TimeSpan CacheFor = TimeSpan.FromSeconds(30);

    private readonly Lock _gate = new();
    private Entry? _current;
    private RemoteConfigSnapshot? _lastGood;

    public async Task<RemoteConfigSnapshot> GetAsync(
        Func<CancellationToken, Task<RemoteConfigSnapshot>> load,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(load);
        var now = time.GetUtcNow();
        Entry? current;
        RemoteConfigSnapshot? lastGood;
        lock (_gate)
        {
            current = _current;
            lastGood = _lastGood;
        }

        if (current is not null && now < current.ExpiresAt)
        {
            return current.Snapshot ?? lastGood ?? throw new RemoteConfigUnavailableException();
        }

        try
        {
            var snapshot = await load(cancellationToken).ConfigureAwait(false);
            lock (_gate)
            {
                _current = new Entry(snapshot, now + CacheFor);
                _lastGood = snapshot;
            }

            return snapshot;
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            lock (_gate)
            {
                _current = new Entry(null, now + CacheFor);
                lastGood = _lastGood;
            }

            if (exception is RemoteConfigFormatException format)
            {
                LogInvalidRow(logger, format.Key, lastGood is not null, exception);
            }
            else
            {
                LogUnreadable(logger, lastGood is not null, exception);
            }

            return lastGood ?? throw new RemoteConfigUnavailableException("Remote config is unavailable.", exception);
        }
    }

    [LoggerMessage(Level = LogLevel.Error, Message = "Remote config row {ConfigKey} is invalid; serving the last good snapshot: {HasLastGood}")]
    private static partial void LogInvalidRow(ILogger logger, string configKey, bool hasLastGood, Exception exception);

    [LoggerMessage(Level = LogLevel.Error, Message = "Remote config can't be read; serving the last good snapshot: {HasLastGood}")]
    private static partial void LogUnreadable(ILogger logger, bool hasLastGood, Exception exception);

    /// <summary>A cached read: the snapshot, or null for a failure.</summary>
    private sealed record Entry(RemoteConfigSnapshot? Snapshot, DateTimeOffset ExpiresAt);
}
