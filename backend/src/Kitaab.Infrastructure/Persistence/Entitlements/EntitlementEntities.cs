namespace Kitaab.Infrastructure.Persistence.Entitlements;

/// <summary>entitlements.plans (PLAN §7). Exactly one plan is the default.</summary>
public sealed class PlanEntity
{
    public const string Free = "free";

    public required string Code { get; set; }

    public required string Name { get; set; }

    public bool IsDefault { get; set; }
}

/// <summary>entitlements.plan_features: a feature switch and its optional quota per plan.</summary>
public sealed class PlanFeatureEntity
{
    public required string PlanCode { get; set; }

    public required string FeatureKey { get; set; }

    public bool Enabled { get; set; }

    public int? Quota { get; set; }
}

/// <summary>entitlements.user_plans: the user's plan and where it came from.</summary>
public sealed class UserPlanEntity
{
    public const string SourceDefault = "default";

    public Guid UserId { get; set; }

    public required string PlanCode { get; set; }

    /// <summary><c>default</c>, <c>grant</c> or <c>subscription</c> (v1.1).</summary>
    public required string Source { get; set; }

    public DateTimeOffset StartsAt { get; set; }

    public DateTimeOffset? EndsAt { get; set; }
}
