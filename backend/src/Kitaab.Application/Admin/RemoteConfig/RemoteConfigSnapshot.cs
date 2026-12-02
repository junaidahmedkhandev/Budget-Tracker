namespace Kitaab.Application.Admin.RemoteConfig;

/// <summary>The client platforms that read remote config.</summary>
public enum ClientPlatform
{
    Android,
    Ios,
}

/// <summary>Text shown in the app, in both supported languages.</summary>
public sealed record LocalizedText(string En, string Ur);

/// <summary>Version requirements for one platform. Below <see cref="MinSupported"/> the app must update.</summary>
public sealed record PlatformVersions(AppVersion MinSupported, AppVersion Latest);

/// <summary>An in-app notice, optionally limited to a range of app versions.</summary>
public sealed record RemoteNotice(
    string Id,
    string Severity,
    LocalizedText Title,
    LocalizedText Body,
    AppVersion? MinAppVersion,
    AppVersion? MaxAppVersion);

/// <summary>Whether the service is in planned maintenance, with an optional message.</summary>
public sealed record MaintenanceState(bool Active, LocalizedText? Message);

/// <summary>Everything in admin.remote_config, parsed (PLAN §10.3).</summary>
public sealed record RemoteConfigSnapshot(
    IReadOnlyDictionary<ClientPlatform, PlatformVersions> Platforms,
    IReadOnlyDictionary<string, bool> Flags,
    IReadOnlyDictionary<string, bool> KillSwitches,
    IReadOnlyList<RemoteNotice> Notices,
    MaintenanceState Maintenance);

/// <summary>Reads remote config. Implemented in Infrastructure over admin.remote_config.</summary>
public interface IRemoteConfigStore
{
    Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken);
}
