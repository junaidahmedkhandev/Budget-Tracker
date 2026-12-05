using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Admin;
using Kitaab.Infrastructure.Persistence.Admin;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kitaab.IntegrationTests.Admin;

/// <summary>The remote-config store reading admin.remote_config on PostgreSQL (jsonb values).</summary>
public sealed class EfRemoteConfigStoreTests(PostgresServer postgres)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static RemoteConfigCache NewCache() => new(TimeProvider.System, NullLogger<RemoteConfigCache>.Instance);

    [Fact]
    public async Task It_reads_the_seeded_config()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));
        var cache = NewCache();

        var snapshot = await new EfRemoteConfigStore(db, cache).GetAsync(Cancel);

        snapshot.Platforms[ClientPlatform.Android].MinSupported.ToString().ShouldBe("0.1.0");
        snapshot.Platforms[ClientPlatform.Android].Latest.ToString().ShouldBe("0.1.0");
        snapshot.Platforms.ContainsKey(ClientPlatform.Ios).ShouldBeFalse();
        snapshot.Flags.ShouldBeEmpty();
        snapshot.KillSwitches.ShouldBeEmpty();
        snapshot.Notices.ShouldBeEmpty();
        snapshot.Maintenance.Active.ShouldBeFalse();
    }

    [Fact]
    public async Task An_admin_change_is_read_once_the_cached_copy_is_gone()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));
        var cache = NewCache();
        var store = new EfRemoteConfigStore(db, cache);
        _ = await store.GetAsync(Cancel);

        await db.RemoteConfig
            .Where(e => e.Key == RemoteConfigKeys.Flags)
            .ExecuteUpdateAsync(setters => setters.SetProperty(e => e.Value, """{"quickText":true}"""), Cancel);

        (await store.GetAsync(Cancel)).Flags.ShouldBeEmpty("the cached copy is served for up to 30 seconds");
        var emptyCache = NewCache();
        (await new EfRemoteConfigStore(db, emptyCache).GetAsync(Cancel)).Flags["quickText"].ShouldBeTrue();
    }
}
