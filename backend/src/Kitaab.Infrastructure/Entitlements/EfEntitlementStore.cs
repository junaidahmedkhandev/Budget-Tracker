using Kitaab.Application.Entitlements;
using Kitaab.Application.Entitlements.Contracts;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Persistence.Entitlements;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace Kitaab.Infrastructure.Entitlements;

/// <summary>
/// The entitlements tables (PLAN §7). Plan definitions change only with a deployment (a migration), so
/// they are cached in memory for <see cref="PlanCacheDuration"/>; the user's own plan row is read every time.
/// </summary>
internal sealed class EfEntitlementStore(KitaabDbContext db, IMemoryCache cache) : IEntitlementStore, IDefaultPlanAssignment
{
    public static readonly TimeSpan PlanCacheDuration = TimeSpan.FromMinutes(5);

    public void AssignDefault(Guid userId, DateTimeOffset at) =>
        db.UserPlans.Add(new UserPlanEntity { UserId = userId, PlanCode = PlanEntity.Free, Source = UserPlanEntity.SourceDefault, StartsAt = at });

    public async Task<string?> FindPlanAsync(Guid userId, DateTimeOffset now, CancellationToken cancellationToken)
    {
        var plan = await db.UserPlans.AsNoTracking()
            .FirstOrDefaultAsync(p => p.UserId == userId, cancellationToken).ConfigureAwait(false);
        return plan is null || plan.StartsAt > now || plan.EndsAt <= now ? null : plan.PlanCode;
    }

    public async Task<EntitlementsDto> GetPlanAsync(string? planCode, CancellationToken cancellationToken) =>
        (await cache.GetOrCreateAsync(
            "entitlements.plan:" + (planCode ?? "(default)"),
            async entry =>
            {
                entry.AbsoluteExpirationRelativeToNow = PlanCacheDuration;
                var plan = planCode is null
                    ? await db.Plans.AsNoTracking().SingleAsync(p => p.IsDefault, cancellationToken).ConfigureAwait(false)
                    : await db.Plans.AsNoTracking().SingleAsync(p => p.Code == planCode, cancellationToken).ConfigureAwait(false);
                var features = await db.PlanFeatures.AsNoTracking()
                    .Where(f => f.PlanCode == plan.Code)
                    .ToListAsync(cancellationToken).ConfigureAwait(false);
                return new EntitlementsDto(
                    plan.Code,
                    features.ToDictionary(f => f.FeatureKey, f => f.Enabled, StringComparer.Ordinal),
                    features.Where(f => f.Quota is not null).ToDictionary(f => f.FeatureKey, f => f.Quota!.Value, StringComparer.Ordinal));
            }).ConfigureAwait(false))!;
}
