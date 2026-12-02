using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace Kitaab.Infrastructure.Admin;

/// <summary>
/// Reads admin.remote_config. Every app open asks for config, so the parsed snapshot is cached for 30
/// seconds; an admin change is visible within that time.
/// </summary>
internal sealed class EfRemoteConfigStore(KitaabDbContext db, IMemoryCache cache) : IRemoteConfigStore
{
    private const string CacheKey = "remote-config";
    private static readonly TimeSpan CacheFor = TimeSpan.FromSeconds(30);

    public async Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken)
    {
        if (cache.TryGetValue(CacheKey, out RemoteConfigSnapshot? cached) && cached is not null)
        {
            return cached;
        }

        var rows = await db.RemoteConfig.AsNoTracking()
            .ToDictionaryAsync(e => e.Key, e => e.Value, StringComparer.Ordinal, cancellationToken)
            .ConfigureAwait(false);

        var snapshot = RemoteConfigParser.Parse(rows);
        cache.Set(CacheKey, snapshot, CacheFor);
        return snapshot;
    }
}
