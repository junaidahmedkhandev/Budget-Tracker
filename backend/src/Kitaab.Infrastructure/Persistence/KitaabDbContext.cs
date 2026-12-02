using Kitaab.Domain.SharedKernel.Monetary;
using Kitaab.Infrastructure.Persistence.Admin;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.Infrastructure.Persistence;

/// <summary>
/// The one DbContext (PLAN §3.3, §7): one migration history and one PostgreSQL schema per module, with
/// snake_case names.
/// </summary>
public sealed class KitaabDbContext(DbContextOptions<KitaabDbContext> options) : DbContext(options)
{
    /// <summary>
    /// One schema per module. The first migration creates all of them; hangfire's schema is created by
    /// Hangfire.PostgreSql in Phase 2.
    /// </summary>
    public static IReadOnlyList<string> ModuleSchemas { get; } =
    [
        "reference", "identity", "books", "sync", "ledger", "attachments", "userdata", "entitlements", "notifications", "admin",
    ];

    public DbSet<CurrencyInfo> Currencies => Set<CurrencyInfo>();

    public DbSet<RemoteConfigEntry> RemoteConfig => Set<RemoteConfigEntry>();

    /// <summary>The provider settings shared by the running API and the design-time factory.</summary>
    public static DbContextOptionsBuilder Configure(DbContextOptionsBuilder builder, string connectionString)
    {
        ArgumentNullException.ThrowIfNull(builder);
        return builder.UseNpgsql(connectionString).UseSnakeCaseNamingConvention();
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder) =>
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(KitaabDbContext).Assembly);
}
