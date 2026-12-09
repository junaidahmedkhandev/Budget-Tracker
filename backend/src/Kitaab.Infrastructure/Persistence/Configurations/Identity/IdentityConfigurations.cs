using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Persistence.Identity;
using Microsoft.AspNetCore.DataProtection.EntityFrameworkCore;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Kitaab.Infrastructure.Persistence.Configurations.Identity;

/// <summary>
/// Identity's tables in the identity schema (PLAN §7). Applied after IdentityUserContext's own model,
/// so these settings win: table names, the unique normalized email, and our columns.
/// </summary>
internal static class IdentityModel
{
    public const string Schema = "identity";

    public static void Configure(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<User>(user =>
        {
            user.ToTable("users", Schema, table =>
            {
                table.HasCheckConstraint("ck_users_locale", "locale in ('en','ur')");
            });
            user.Property(u => u.Email).IsRequired().HasMaxLength(EmailAddresses.MaxLength);
            user.Property(u => u.NormalizedEmail).IsRequired().HasMaxLength(EmailAddresses.MaxLength);
            user.HasIndex(u => u.NormalizedEmail).IsUnique().HasDatabaseName("ux_users_normalized_email");
            user.HasIndex(u => u.NormalizedUserName).HasDatabaseName("ux_users_normalized_user_name");

            // The daily purge (2B2) walks deleted accounts in (purge_after, id) order.
            user.HasIndex(u => new { u.PurgeAfter, u.Id }).HasFilter("purge_after is not null").HasDatabaseName("ix_users_purge_after");
            user.Property(u => u.SecurityStamp).IsRequired();
            user.Property(u => u.Locale).HasMaxLength(2);
        });
        modelBuilder.Entity<IdentityUserClaim<Guid>>().ToTable("user_claims", Schema);
        modelBuilder.Entity<UserLogin>(login =>
        {
            login.ToTable("user_logins", Schema);
            login.Property(l => l.InboxProven).HasDefaultValue(false);
        });
        modelBuilder.Entity<IdentityUserToken<Guid>>().ToTable("user_tokens", Schema);
        modelBuilder.Entity<DataProtectionKey>().ToTable("data_protection_keys", Schema);
    }
}

internal sealed class SessionConfiguration : IEntityTypeConfiguration<SessionEntity>
{
    public void Configure(EntityTypeBuilder<SessionEntity> builder)
    {
        var reasons = string.Join(",", Sessions.StoredReasons.Select(r => $"'{r}'"));
        builder.ToTable("sessions", IdentityModel.Schema, table =>
        {
            table.HasCheckConstraint("ck_sessions_revoke_reason", $"revoke_reason in ({reasons})");
            table.HasCheckConstraint("ck_sessions_revoked_has_reason", "(revoked_at is null) = (revoke_reason is null)");
        });
        builder.HasKey(s => s.Id);
        builder.Property(s => s.DeviceName).HasMaxLength(100);
        builder.Property(s => s.Platform).HasMaxLength(20);
        builder.Property(s => s.AppVersion).HasMaxLength(32);
        builder.Property(s => s.RevokeReason).HasMaxLength(32);
        builder.HasOne<User>().WithMany().HasForeignKey(s => s.UserId).OnDelete(DeleteBehavior.Cascade);

        // One active session per user and device (PLAN §7).
        builder.HasIndex(s => new { s.UserId, s.DeviceId })
            .IsUnique()
            .HasFilter("revoked_at is null")
            .HasDatabaseName("ux_sessions_active_device");
    }
}

internal sealed class RefreshTokenConfiguration : IEntityTypeConfiguration<RefreshTokenEntity>
{
    public void Configure(EntityTypeBuilder<RefreshTokenEntity> builder)
    {
        builder.ToTable("refresh_tokens", IdentityModel.Schema);
        builder.HasKey(t => t.Id);
        builder.HasIndex(t => t.TokenHash).IsUnique();
        builder.HasIndex(t => t.SessionId);
        builder.HasOne<SessionEntity>().WithMany().HasForeignKey(t => t.SessionId).OnDelete(DeleteBehavior.Cascade);

        // The minutely job finds kept successor copies by when their token was consumed (ADR-0012).
        builder.HasIndex(t => t.ConsumedAt)
            .HasFilter("successor_protected is not null")
            .HasDatabaseName("ix_refresh_tokens_kept_copies");

        // The daily retention job deletes tokens 30 days after they expired (2B2).
        builder.HasIndex(t => t.ExpiresAt).HasDatabaseName("ix_refresh_tokens_expires_at");
    }
}

internal sealed class EmailChangeRequestConfiguration : IEntityTypeConfiguration<EmailChangeRequestEntity>
{
    public void Configure(EntityTypeBuilder<EmailChangeRequestEntity> builder)
    {
        builder.ToTable("email_change_requests", IdentityModel.Schema);
        builder.HasKey(r => r.Id);
        builder.Property(r => r.NewEmail).HasMaxLength(EmailAddresses.MaxLength);
        builder.Property(r => r.NewNormalizedEmail).HasMaxLength(EmailAddresses.MaxLength);
        builder.HasOne<User>().WithMany().HasForeignKey(r => r.UserId).OnDelete(DeleteBehavior.Cascade);

        // One pending change per account: a newer request replaces the older one.
        builder.HasIndex(r => r.UserId).IsUnique().HasDatabaseName("ux_email_change_requests_user");
        builder.HasIndex(r => r.ExpiresAt);
    }
}

internal sealed class EmailChangeConfiguration : IEntityTypeConfiguration<EmailChangeEntity>
{
    public void Configure(EntityTypeBuilder<EmailChangeEntity> builder)
    {
        builder.ToTable("email_changes", IdentityModel.Schema);
        builder.HasKey(c => c.Id);
        builder.Property(c => c.OldEmail).HasMaxLength(EmailAddresses.MaxLength);
        builder.Property(c => c.OldNormalizedEmail).HasMaxLength(EmailAddresses.MaxLength);
        builder.Property(c => c.RevertStamp).HasMaxLength(64);
        builder.HasOne<User>().WithMany().HasForeignKey(c => c.UserId).OnDelete(DeleteBehavior.Cascade);
        builder.HasIndex(c => c.UserId);
        builder.HasIndex(c => c.ExpiresAt);

        // An unexpired change reserves its old address for the account's revert (ADR-0029): looked up on every
        // register, Google sign-up and email change.
        builder.HasIndex(c => c.OldNormalizedEmail);
    }
}

internal sealed class UsedReauthTokenConfiguration : IEntityTypeConfiguration<UsedReauthTokenEntity>
{
    public void Configure(EntityTypeBuilder<UsedReauthTokenEntity> builder)
    {
        builder.ToTable("used_reauth_tokens", IdentityModel.Schema);
        builder.HasKey(t => t.Jti).HasName("pk_used_reauth_tokens");
        builder.HasOne<SessionEntity>().WithMany().HasForeignKey(t => t.SessionId).OnDelete(DeleteBehavior.Cascade);
        builder.HasIndex(t => t.SessionId);
        builder.HasIndex(t => t.ExpiresAt);
    }
}

internal sealed class LoginThrottleConfiguration : IEntityTypeConfiguration<LoginThrottleEntity>
{
    public void Configure(EntityTypeBuilder<LoginThrottleEntity> builder)
    {
        builder.ToTable("login_throttle", IdentityModel.Schema, table =>
            table.HasCheckConstraint("ck_login_throttle_failures", "failures > 0"));
        builder.HasKey(t => t.EmailHash);
        builder.HasIndex(t => t.LastFailureAt);
    }
}

internal sealed class AuditEventConfiguration : IEntityTypeConfiguration<AuditEventEntity>
{
    public void Configure(EntityTypeBuilder<AuditEventEntity> builder)
    {
        builder.ToTable("audit_events", IdentityModel.Schema, table =>
            table.HasCheckConstraint("ck_audit_events_actor_type", "actor_type in ('user','system','admin')"));
        builder.HasKey(e => e.Id);
        builder.Property(e => e.Id).UseIdentityAlwaysColumn();
        builder.Property(e => e.Details).HasColumnType("jsonb");
        builder.HasIndex(e => new { e.ActorId, e.OccurredAt }).HasDatabaseName("ix_audit_actor");

        // The purge (2B2) finds an account's events by actor, target and details->>'user_id' (that one is an
        // expression index, created in the AccountPurge migration's SQL); retention deletes them by age.
        builder.HasIndex(e => e.TargetId).HasDatabaseName("ix_audit_target");
        builder.HasIndex(e => e.OccurredAt).HasDatabaseName("ix_audit_occurred_at");
    }
}
