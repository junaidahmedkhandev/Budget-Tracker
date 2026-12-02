using Kitaab.Infrastructure.Persistence.Admin;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Kitaab.Infrastructure.Persistence.Configurations.Admin;

/// <summary>admin.remote_config (PLAN §7), seeded with defaults that require nothing of any client.</summary>
internal sealed class RemoteConfigEntryConfiguration : IEntityTypeConfiguration<RemoteConfigEntry>
{
    private static readonly DateTimeOffset Seeded = new(2026, 12, 2, 0, 0, 0, TimeSpan.Zero);

    public void Configure(EntityTypeBuilder<RemoteConfigEntry> builder)
    {
        builder.ToTable("remote_config", "admin");
        builder.HasKey(e => e.Key);
        builder.Property(e => e.Value).HasColumnType("jsonb");

        builder.HasData(
            Seed(RemoteConfigKeys.AndroidVersions, """{"minSupportedVersion":"0.1.0","latestVersion":"0.1.0"}"""),
            Seed(RemoteConfigKeys.Flags, "{}"),
            Seed(RemoteConfigKeys.KillSwitches, "{}"),
            Seed(RemoteConfigKeys.Notices, "[]"),
            Seed(RemoteConfigKeys.Maintenance, """{"active":false,"message":null}"""));
    }

    private static RemoteConfigEntry Seed(string key, string value) =>
        new() { Key = key, Value = value, UpdatedAt = Seeded, UpdatedBy = "migration" };
}
