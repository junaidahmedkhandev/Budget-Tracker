using System.Text.Json;
using System.Text.Json.Serialization;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Persistence.Admin;

namespace Kitaab.Infrastructure.Admin;

/// <summary>
/// Turns admin.remote_config rows into a snapshot. Unknown or malformed fields throw
/// <see cref="RemoteConfigFormatException"/> naming the row's key, so a mistake in an admin edit is
/// visible at once instead of being ignored.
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

        var notices = ForKey(RemoteConfigKeys.Notices, () => (Read<List<NoticeJson>>(rows, RemoteConfigKeys.Notices) ?? [])
            .Select(n => new RemoteNotice(
                n.Id,
                n.Severity,
                n.Title,
                n.Body,
                n.MinAppVersion is null ? null : AppVersion.Parse(n.MinAppVersion),
                n.MaxAppVersion is null ? null : AppVersion.Parse(n.MaxAppVersion)))
            .ToArray());
        var maintenance = ForKey(RemoteConfigKeys.Maintenance, () => Read<MaintenanceJson>(rows, RemoteConfigKeys.Maintenance));

        return new RemoteConfigSnapshot(
            platforms,
            ForKey(RemoteConfigKeys.Flags, () => Read<Dictionary<string, bool>>(rows, RemoteConfigKeys.Flags) ?? []),
            ForKey(RemoteConfigKeys.KillSwitches, () => Read<Dictionary<string, bool>>(rows, RemoteConfigKeys.KillSwitches) ?? []),
            notices,
            new MaintenanceState(maintenance?.Active ?? false, maintenance?.Message));
    }

    private static void AddPlatform(
        Dictionary<ClientPlatform, PlatformVersions> platforms,
        IReadOnlyDictionary<string, string> rows,
        ClientPlatform platform,
        string key)
    {
        var versions = ForKey(key, () => Read<PlatformJson>(rows, key) is { } json
            ? new PlatformVersions(AppVersion.Parse(json.MinSupportedVersion), AppVersion.Parse(json.LatestVersion))
            : null);
        if (versions is not null)
        {
            platforms[platform] = versions;
        }
    }

    /// <summary>Runs <paramref name="parse"/> for one row, naming <paramref name="key"/> when it fails.</summary>
    private static T ForKey<T>(string key, Func<T> parse)
    {
        try
        {
            return parse();
        }
        catch (Exception exception) when (exception is JsonException or FormatException or ArgumentException)
        {
            throw new RemoteConfigFormatException(key, exception);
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

/// <summary>An admin.remote_config row that can't be parsed. <see cref="Key"/> names it; its value never appears.</summary>
public sealed class RemoteConfigFormatException(string key, Exception innerException)
    : Exception($"remote_config row '{key}' is invalid.", innerException)
{
    /// <summary>The admin.remote_config key of the row that failed.</summary>
    public string Key { get; } = key;
}
