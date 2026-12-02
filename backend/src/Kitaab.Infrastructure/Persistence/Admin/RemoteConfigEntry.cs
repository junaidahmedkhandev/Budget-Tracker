namespace Kitaab.Infrastructure.Persistence.Admin;

/// <summary>One row of admin.remote_config: a key and its JSON value (PLAN §7).</summary>
public sealed class RemoteConfigEntry
{
    public required string Key { get; init; }

    /// <summary>JSON, stored as jsonb.</summary>
    public required string Value { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }

    /// <summary>The operator, or "migration" for seeded rows.</summary>
    public required string UpdatedBy { get; set; }
}

/// <summary>The keys in admin.remote_config.</summary>
public static class RemoteConfigKeys
{
    public const string AndroidVersions = "platform.android";
    public const string IosVersions = "platform.ios";
    public const string Flags = "flags";
    public const string KillSwitches = "killSwitches";
    public const string Notices = "notices";
    public const string Maintenance = "maintenance";
}
