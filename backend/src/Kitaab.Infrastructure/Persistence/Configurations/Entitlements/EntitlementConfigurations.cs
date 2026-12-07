using Kitaab.Infrastructure.Persistence.Entitlements;
using Kitaab.Infrastructure.Persistence.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Kitaab.Infrastructure.Persistence.Configurations.Entitlements;

internal static class EntitlementsModel
{
    public const string Schema = "entitlements";
}

internal sealed class PlanConfiguration : IEntityTypeConfiguration<PlanEntity>
{
    public void Configure(EntityTypeBuilder<PlanEntity> builder)
    {
        builder.ToTable("plans", EntitlementsModel.Schema);
        builder.HasKey(p => p.Code);
        builder.Property(p => p.Code).HasMaxLength(40);
        builder.Property(p => p.Name).HasMaxLength(100);

        // Exactly one default plan at most: a user without a plan row gets it.
        builder.HasIndex(p => p.IsDefault).IsUnique().HasFilter("is_default").HasDatabaseName("ux_plans_default");

        // v1 has one plan, free, with no feature keys (owner, 2B plan Q5).
        builder.HasData(new PlanEntity { Code = PlanEntity.Free, Name = "Free", IsDefault = true });
    }
}

internal sealed class PlanFeatureConfiguration : IEntityTypeConfiguration<PlanFeatureEntity>
{
    public void Configure(EntityTypeBuilder<PlanFeatureEntity> builder)
    {
        builder.ToTable("plan_features", EntitlementsModel.Schema);
        builder.HasKey(f => new { f.PlanCode, f.FeatureKey });
        builder.Property(f => f.FeatureKey).HasMaxLength(60);
        builder.HasOne<PlanEntity>().WithMany().HasForeignKey(f => f.PlanCode).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class UserPlanConfiguration : IEntityTypeConfiguration<UserPlanEntity>
{
    public void Configure(EntityTypeBuilder<UserPlanEntity> builder)
    {
        builder.ToTable("user_plans", EntitlementsModel.Schema, table =>
            table.HasCheckConstraint("ck_user_plans_source", "source in ('default','grant','subscription')"));
        builder.HasKey(p => p.UserId);
        builder.Property(p => p.Source).HasMaxLength(20);
        builder.HasOne<User>().WithMany().HasForeignKey(p => p.UserId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<PlanEntity>().WithMany().HasForeignKey(p => p.PlanCode).OnDelete(DeleteBehavior.Restrict);
    }
}
