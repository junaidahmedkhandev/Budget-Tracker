using Kitaab.Application.Entitlements;
using Microsoft.Extensions.Time.Testing;

namespace Kitaab.UnitTests.Application.Entitlements;

/// <summary>GET /v1/entitlements' handler (F36): the user's current plan, or the default plan without one.</summary>
public sealed class GetEntitlementsTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 8, 10, 0, 0, TimeSpan.Zero);

    [Fact]
    public async Task The_users_current_plan_is_returned()
    {
        var store = new FakeStore { UserPlan = "pro" };

        var result = await new GetEntitlementsHandler(store, new FakeTimeProvider(Now)).HandleAsync(new GetEntitlementsQuery(Guid.CreateVersion7()), CancellationToken.None);

        result.Plan.ShouldBe("pro");
        store.AskedAt.ShouldBe(Now);
    }

    [Fact]
    public async Task Without_a_current_plan_the_default_plan_applies()
    {
        var result = await new GetEntitlementsHandler(new FakeStore(), new FakeTimeProvider(Now)).HandleAsync(new GetEntitlementsQuery(Guid.CreateVersion7()), CancellationToken.None);

        result.ShouldBe(FakeStore.Free);
    }

    private sealed class FakeStore : IEntitlementStore
    {
        public static readonly EntitlementsDto Free = new("free", new Dictionary<string, bool>(), new Dictionary<string, int>());

        public string? UserPlan { get; init; }

        public DateTimeOffset? AskedAt { get; private set; }

        public Task<string?> FindPlanAsync(Guid userId, DateTimeOffset now, CancellationToken cancellationToken)
        {
            AskedAt = now;
            return Task.FromResult(UserPlan);
        }

        public Task<EntitlementsDto> GetPlanAsync(string? planCode, CancellationToken cancellationToken) =>
            Task.FromResult(planCode is null ? Free : Free with { Plan = planCode });
    }
}
