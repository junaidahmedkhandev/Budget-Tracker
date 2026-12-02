using Kitaab.Application.Abstractions;

namespace Kitaab.Application.Admin.RemoteConfig;

/// <summary>GET /v1/config: what one client platform and app version should know (PLAN §10.3).</summary>
public sealed record GetRemoteConfigQuery(ClientPlatform Platform, AppVersion? AppVersion);

/// <summary>The remote-config response (camelCase JSON).</summary>
public sealed record RemoteConfigDto(
    string MinSupportedVersion,
    string LatestVersion,
    IReadOnlyDictionary<string, bool> Flags,
    IReadOnlyDictionary<string, bool> KillSwitches,
    IReadOnlyList<NoticeDto> Notices,
    MaintenanceDto Maintenance);

public sealed record NoticeDto(string Id, string Severity, LocalizedText Title, LocalizedText Body);

public sealed record MaintenanceDto(bool Active, LocalizedText? Message);

public sealed class GetRemoteConfigHandler(IRemoteConfigStore store) : IQueryHandler<GetRemoteConfigQuery, RemoteConfigDto>
{
    public async Task<RemoteConfigDto> HandleAsync(GetRemoteConfigQuery query, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(query);

        var snapshot = await store.GetAsync(cancellationToken).ConfigureAwait(false);

        // A platform without a row has no requirements yet.
        var versions = snapshot.Platforms.TryGetValue(query.Platform, out var found)
            ? found
            : new PlatformVersions(AppVersion.Zero, AppVersion.Zero);

        var notices = snapshot.Notices
            .Where(n => AppliesTo(n, query.AppVersion))
            .Select(n => new NoticeDto(n.Id, n.Severity, n.Title, n.Body))
            .ToArray();

        return new RemoteConfigDto(
            versions.MinSupported.ToString(),
            versions.Latest.ToString(),
            snapshot.Flags,
            snapshot.KillSwitches,
            notices,
            new MaintenanceDto(snapshot.Maintenance.Active, snapshot.Maintenance.Message));
    }

    /// <summary>
    /// A notice limited to a version range is shown only to a client that reports a version inside it.
    /// </summary>
    private static bool AppliesTo(RemoteNotice notice, AppVersion? appVersion)
    {
        if (notice.MinAppVersion is null && notice.MaxAppVersion is null)
        {
            return true;
        }

        return appVersion is { } version
            && (notice.MinAppVersion is not { } min || version >= min)
            && (notice.MaxAppVersion is not { } max || version <= max);
    }
}
