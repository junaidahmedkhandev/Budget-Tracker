using System.Text.Json;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Admin;
using Kitaab.Infrastructure.Persistence.Admin;
using Microsoft.Extensions.Logging;

namespace Kitaab.IntegrationTests.Admin;

/// <summary>
/// /v1/config survives a bad admin.remote_config row (Phase 1 review, item 4): the last good snapshot is
/// served, a failure is cached for the normal period so it costs one query and one error log per period,
/// and with no good snapshot at all the caller gets <see cref="RemoteConfigUnavailableException"/>.
/// </summary>
public sealed class RemoteConfigCacheTests
{
    private static readonly RemoteConfigSnapshot Good = Snapshot("1.2.0");
    private static readonly RemoteConfigSnapshot Newer = Snapshot("1.3.0");

    private readonly ManualTime _time = new();
    private readonly CapturingLogger _logger = new();
    private readonly RemoteConfigCache _cache;
    private int _loads;

    public RemoteConfigCacheTests() => _cache = new RemoteConfigCache(_time, _logger);

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_good_snapshot_is_read_once_per_period()
    {
        (await GetAsync(Good)).ShouldBe(Good);
        (await GetAsync(Newer)).ShouldBe(Good);
        _loads.ShouldBe(1);

        _time.Advance(RemoteConfigCache.CacheFor);

        (await GetAsync(Newer)).ShouldBe(Newer);
        _loads.ShouldBe(2);
    }

    [Fact]
    public async Task A_bad_row_after_a_good_read_serves_the_last_good_snapshot_and_logs_the_key_once()
    {
        await GetAsync(Good);
        _time.Advance(RemoteConfigCache.CacheFor);

        (await GetAsync(BadRow())).ShouldBe(Good);
        (await GetAsync(BadRow())).ShouldBe(Good);

        _loads.ShouldBe(2);
        var error = _logger.Entries.ShouldHaveSingleItem();
        error.Level.ShouldBe(LogLevel.Error);
        error.Exception.ShouldBeOfType<RemoteConfigFormatException>();
        error.State["ConfigKey"].ShouldBe(RemoteConfigKeys.Notices);
    }

    [Fact]
    public async Task With_no_good_snapshot_a_failure_is_unavailable_and_costs_one_query_and_one_log_per_period()
    {
        await Should.ThrowAsync<RemoteConfigUnavailableException>(() => GetAsync(Unreachable()));
        await Should.ThrowAsync<RemoteConfigUnavailableException>(() => GetAsync(Unreachable()));
        _loads.ShouldBe(1);
        _logger.Entries.Count.ShouldBe(1);

        _time.Advance(RemoteConfigCache.CacheFor);
        await Should.ThrowAsync<RemoteConfigUnavailableException>(() => GetAsync(Unreachable()));

        _loads.ShouldBe(2);
        _logger.Entries.Count.ShouldBe(2);
    }

    [Fact]
    public async Task Once_the_row_is_fixed_the_next_period_reads_it()
    {
        await Should.ThrowAsync<RemoteConfigUnavailableException>(() => GetAsync(BadRow()));
        _time.Advance(RemoteConfigCache.CacheFor);

        (await GetAsync(Good)).ShouldBe(Good);
    }

    [Fact]
    public async Task A_cancelled_request_is_not_cached_as_a_failure()
    {
        using var cancelled = new CancellationTokenSource();
        await cancelled.CancelAsync();

        await Should.ThrowAsync<OperationCanceledException>(() => _cache.GetAsync(
            token =>
            {
                _loads++;
                token.ThrowIfCancellationRequested();
                return Task.FromResult(Good);
            },
            cancelled.Token));

        (await GetAsync(Good)).ShouldBe(Good);
        _loads.ShouldBe(2);
        _logger.Entries.ShouldBeEmpty();
    }

    [Fact]
    public void A_malformed_row_names_its_key()
    {
        var error = Should.Throw<RemoteConfigFormatException>(() => RemoteConfigParser.Parse(
            new Dictionary<string, string> { [RemoteConfigKeys.Flags] = """{"quickText":"yes"}""" }));

        error.Key.ShouldBe(RemoteConfigKeys.Flags);
        error.InnerException.ShouldBeOfType<JsonException>();
    }

    private Task<RemoteConfigSnapshot> GetAsync(RemoteConfigSnapshot snapshot) => GetAsync(() => snapshot);

    private Task<RemoteConfigSnapshot> GetAsync(Func<RemoteConfigSnapshot> load) =>
        _cache.GetAsync(
            _ =>
            {
                _loads++;
                return Task.FromResult(load());
            },
            Cancel);

    private static Func<RemoteConfigSnapshot> BadRow() =>
        () => RemoteConfigParser.Parse(new Dictionary<string, string> { [RemoteConfigKeys.Notices] = "{not json" });

    private static Func<RemoteConfigSnapshot> Unreachable() =>
        () => throw new InvalidOperationException("connection to db-host-42 refused");

    private static RemoteConfigSnapshot Snapshot(string minimum) => new(
        new Dictionary<ClientPlatform, PlatformVersions>
        {
            [ClientPlatform.Android] = new(AppVersion.Parse(minimum), AppVersion.Parse("2.0.0")),
        },
        new Dictionary<string, bool>(),
        new Dictionary<string, bool>(),
        [],
        new MaintenanceState(false, null));

    private sealed class ManualTime : TimeProvider
    {
        private DateTimeOffset _now = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

        public override DateTimeOffset GetUtcNow() => _now;

        public void Advance(TimeSpan by) => _now += by;
    }

    private sealed class CapturingLogger : ILogger<RemoteConfigCache>
    {
        public List<(LogLevel Level, Exception? Exception, IReadOnlyDictionary<string, object?> State)> Entries { get; } = [];

        public IDisposable? BeginScope<TState>(TState state)
            where TState : notnull => null;

        public bool IsEnabled(LogLevel logLevel) => true;

        public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
        {
            var values = state as IEnumerable<KeyValuePair<string, object?>> ?? [];
            Entries.Add((logLevel, exception, values.ToDictionary(v => v.Key, v => v.Value)));
        }
    }
}
