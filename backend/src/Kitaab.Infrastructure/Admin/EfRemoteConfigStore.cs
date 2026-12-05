using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.Infrastructure.Admin;

/// <summary>
/// Reads and parses admin.remote_config. Caching, the last good snapshot and failure handling are in
/// <see cref="RemoteConfigCache"/>.
/// </summary>
internal sealed class EfRemoteConfigStore(KitaabDbContext db, RemoteConfigCache cache) : IRemoteConfigStore
{
    public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) =>
        cache.GetAsync(ReadAsync, cancellationToken);

    private async Task<RemoteConfigSnapshot> ReadAsync(CancellationToken cancellationToken)
    {
        var rows = await db.RemoteConfig.AsNoTracking()
            .ToDictionaryAsync(e => e.Key, e => e.Value, StringComparer.Ordinal, cancellationToken)
            .ConfigureAwait(false);

        return RemoteConfigParser.Parse(rows);
    }
}
