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

/// <summary>
/// Remote config can't be read and no good snapshot is held, for example after a restart with a malformed
/// admin.remote_config row or with the database unreachable. GET /v1/config answers 503; the app keeps
/// its cached config and forced-update decision (PLAN §10.3).
/// </summary>
public sealed class RemoteConfigUnavailableException : Exception
{
    public RemoteConfigUnavailableException()
        : base("Remote config is unavailable.")
    {
    }

    public RemoteConfigUnavailableException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}
