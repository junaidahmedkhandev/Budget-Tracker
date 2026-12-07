using Kitaab.Application.Abstractions;
using Kitaab.Domain.SharedKernel.Monetary;
using Kitaab.Infrastructure.Persistence.Admin;
using Kitaab.Infrastructure.Persistence.Configurations.Identity;
using Kitaab.Infrastructure.Persistence.Identity;
using Kitaab.Infrastructure.Persistence.Notifications;
using Microsoft.AspNetCore.DataProtection.EntityFrameworkCore;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kitaab.Infrastructure.Persistence;

/// <summary>
/// The one DbContext (PLAN §3.3, §7): one migration history and one PostgreSQL schema per module, with
/// snake_case names. It's an Identity user context (SPEC F2), and it also stores the Data Protection
/// keys (PLAN §10.2).
/// </summary>
public sealed class KitaabDbContext(DbContextOptions<KitaabDbContext> options)
    : IdentityUserContext<User, Guid, IdentityUserClaim<Guid>, UserLogin, IdentityUserToken<Guid>>(options), IDataProtectionKeyContext
{
    /// <summary>
    /// One schema per module. The first migration creates all of them; hangfire's schema is created by
    /// Hangfire.PostgreSql itself (PrepareSchemaIfNecessary).
    /// </summary>
    public static IReadOnlyList<string> ModuleSchemas { get; } =
    [
        "reference", "identity", "books", "sync", "ledger", "attachments", "userdata", "entitlements", "notifications", "admin",
    ];

    public DbSet<CurrencyInfo> Currencies => Set<CurrencyInfo>();

    public DbSet<RemoteConfigEntry> RemoteConfig => Set<RemoteConfigEntry>();

    public DbSet<SessionEntity> Sessions => Set<SessionEntity>();

    public DbSet<RefreshTokenEntity> RefreshTokens => Set<RefreshTokenEntity>();

    public DbSet<LoginThrottleEntity> LoginThrottle => Set<LoginThrottleEntity>();

    public DbSet<AuditEventEntity> AuditEvents => Set<AuditEventEntity>();

    public DbSet<EmailChangeRequestEntity> EmailChangeRequests => Set<EmailChangeRequestEntity>();

    public DbSet<EmailChangeEntity> EmailChanges => Set<EmailChangeEntity>();

    public DbSet<UsedReauthTokenEntity> UsedReauthTokens => Set<UsedReauthTokenEntity>();

    public DbSet<Entitlements.PlanEntity> Plans => Set<Entitlements.PlanEntity>();

    public DbSet<Entitlements.PlanFeatureEntity> PlanFeatures => Set<Entitlements.PlanFeatureEntity>();

    public DbSet<Entitlements.UserPlanEntity> UserPlans => Set<Entitlements.UserPlanEntity>();

    public DbSet<OutboxMessageEntity> OutboxMessages => Set<OutboxMessageEntity>();

    public DbSet<DataProtectionKey> DataProtectionKeys => Set<DataProtectionKey>();

    /// <summary>The provider settings shared by the running API and the design-time factory.</summary>
    public static DbContextOptionsBuilder Configure(DbContextOptionsBuilder builder, string connectionString)
    {
        ArgumentNullException.ThrowIfNull(builder);
        return builder.UseNpgsql(connectionString).UseSnakeCaseNamingConvention();
    }

    /// <summary>
    /// Saves, turning a unique-index violation (PostgreSQL 23505) into <see cref="UniqueViolationException"/>
    /// with the index's name, so handlers can resolve races without knowing about Npgsql.
    /// </summary>
    public override async Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess, CancellationToken cancellationToken = default)
    {
        try
        {
            return await base.SaveChangesAsync(acceptAllChangesOnSuccess, cancellationToken).ConfigureAwait(false);
        }
        catch (DbUpdateException exception) when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation } unique)
        {
            throw new UniqueViolationException(unique.ConstraintName ?? string.Empty, exception);
        }
    }

    protected override void OnModelCreating(ModelBuilder builder)
    {
        // Identity's model first, then ours, so our table names and indexes win.
        base.OnModelCreating(builder);
        IdentityModel.Configure(builder);
        builder.ApplyConfigurationsFromAssembly(typeof(KitaabDbContext).Assembly);
    }
}
