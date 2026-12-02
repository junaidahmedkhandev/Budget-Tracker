using System.Text.Json;
using System.Text.Json.Serialization;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Persistence.Admin;

namespace Kitaab.Infrastructure.Admin;

/// <summary>
/// Turns admin.remote_config rows into a snapshot. Unknown or malformed fields throw, so a mistake in an
/// admin edit is visible at once instead of being ignored.
/// </summary>
public static class RemoteConfigParser
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow,
    };

    public static RemoteConfigSnapshot Parse(IReadOnlyDictionary<string, string> rows)
    {
        ArgumentNullException.ThrowIfNull(rows);

        var platforms = new Dictionary<ClientPlatform, PlatformVersions>();
        AddPlatform(platforms, rows, ClientPlatform.Android, RemoteConfigKeys.AndroidVersions);
        AddPlatform(platforms, rows, ClientPlatform.Ios, RemoteConfigKeys.IosVersions);

        var notices = Read<List<NoticeJson>>(rows, RemoteConfigKeys.Notices) ?? [];
        var maintenance = Read<MaintenanceJson>(rows, RemoteConfigKeys.Maintenance);

        return new RemoteConfigSnapshot(
            platforms,
            Read<Dictionary<string, bool>>(rows, RemoteConfigKeys.Flags) ?? [],
            Read<Dictionary<string, bool>>(rows, RemoteConfigKeys.KillSwitches) ?? [],
            notices.Select(n => new RemoteNotice(
                n.Id,
                n.Severity,
                n.Title,
                n.Body,
                n.MinAppVersion is null ? null : AppVersion.Parse(n.MinAppVersion),
                n.MaxAppVersion is null ? null : AppVersion.Parse(n.MaxAppVersion))).ToArray(),
            new MaintenanceState(maintenance?.Active ?? false, maintenance?.Message));
    }

    private static void AddPlatform(
        Dictionary<ClientPlatform, PlatformVersions> platforms,
        IReadOnlyDictionary<string, string> rows,
        ClientPlatform platform,
        string key)
    {
        if (Read<PlatformJson>(rows, key) is { } versions)
        {
            platforms[platform] = new PlatformVersions(
                AppVersion.Parse(versions.MinSupportedVersion),
                AppVersion.Parse(versions.LatestVersion));
        }
    }

    private static T? Read<T>(IReadOnlyDictionary<string, string> rows, string key)
        where T : class =>
        rows.TryGetValue(key, out var json)
            ? JsonSerializer.Deserialize<T>(json, Json) ?? throw new JsonException($"remote_config '{key}' is null.")
            : null;

    private sealed record PlatformJson(string MinSupportedVersion, string LatestVersion);

    private sealed record NoticeJson(
        string Id,
        string Severity,
        LocalizedText Title,
        LocalizedText Body,
        string? MinAppVersion,
        string? MaxAppVersion);

    private sealed record MaintenanceJson(bool Active, LocalizedText? Message);
}
