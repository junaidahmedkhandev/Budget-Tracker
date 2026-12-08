using Kitaab.Application.Abstractions;

namespace Kitaab.Application.Entitlements;

/// <summary>
/// What a user may use (F36): a plan, its features (on or off) and their quotas, as keyed maps. v1 has
/// one plan, <c>free</c>, with no feature keys: every v1 feature is always free (owner, 2B plan Q5).
/// </summary>
public sealed record EntitlementsDto(
    string Plan,
    IReadOnlyDictionary<string, bool> Features,
    IReadOnlyDictionary<string, int> Quotas);

/// <summary>The entitlements tables (PLAN §7: entitlements.plans, plan_features, user_plans).</summary>
public interface IEntitlementStore
{
    /// <summary>The user's current plan code, or null when the user has no plan row (then the default plan applies).</summary>
    Task<string?> FindPlanAsync(Guid userId, DateTimeOffset now, CancellationToken cancellationToken);

    /// <summary>A plan's definition; <paramref name="planCode"/> null means the default plan.</summary>
    Task<EntitlementsDto> GetPlanAsync(string? planCode, CancellationToken cancellationToken);
}

/// <summary>GET /v1/entitlements, for the signed-in user.</summary>
public sealed record GetEntitlementsQuery(Guid UserId);

public sealed class GetEntitlementsHandler(IEntitlementStore entitlements, TimeProvider time) : IQueryHandler<GetEntitlementsQuery, EntitlementsDto>
{
    public async Task<EntitlementsDto> HandleAsync(GetEntitlementsQuery query, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(query);
        var plan = await entitlements.FindPlanAsync(query.UserId, time.GetUtcNow(), cancellationToken).ConfigureAwait(false);
        return await entitlements.GetPlanAsync(plan, cancellationToken).ConfigureAwait(false);
    }
}
