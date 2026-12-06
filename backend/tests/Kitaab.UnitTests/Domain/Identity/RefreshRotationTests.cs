using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

/// <summary>ADR-0012 and its clarifications: one test per rule.</summary>
public sealed class RefreshRotationTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

    private static RefreshFacts Unused() => new(
        TokenExpiresAt: Now.AddDays(30),
        TokenConsumedAt: null,
        TokenRevoked: false,
        SuccessorUnused: false,
        SuccessorCopyKept: false,
        SessionCreatedAt: Now.AddDays(-10),
        SessionEnded: false,
        SameDevice: true);

    private static RefreshFacts ConsumedSecondsAgo(int seconds) => Unused() with
    {
        TokenConsumedAt = Now.AddSeconds(-seconds),
        SuccessorUnused = true,
        SuccessorCopyKept = true,
    };

    [Fact]
    public void An_unused_token_rotates() => RefreshRotation.Decide(Unused(), Now).ShouldBe(RefreshDecision.Rotate);

    [Fact]
    public void The_previous_token_within_60_s_from_the_same_device_returns_the_same_successor()
    {
        RefreshRotation.Decide(ConsumedSecondsAgo(1), Now).ShouldBe(RefreshDecision.ReturnSameSuccessor);
        RefreshRotation.Decide(ConsumedSecondsAgo(60), Now).ShouldBe(RefreshDecision.ReturnSameSuccessor);
    }

    [Fact]
    public void The_previous_token_after_60_s_is_reuse() =>
        RefreshRotation.Decide(ConsumedSecondsAgo(61), Now).ShouldBe(RefreshDecision.ReuseDetected);

    [Fact]
    public void The_previous_token_from_another_device_is_reuse_even_within_the_window() =>
        RefreshRotation.Decide(ConsumedSecondsAgo(5) with { SameDevice = false }, Now).ShouldBe(RefreshDecision.ReuseDetected);

    [Fact]
    public void An_unused_token_from_another_device_is_reuse() =>
        RefreshRotation.Decide(Unused() with { SameDevice = false }, Now).ShouldBe(RefreshDecision.ReuseDetected);

    [Fact]
    public void The_previous_token_after_its_successor_was_used_is_reuse_even_within_the_window() =>
        RefreshRotation.Decide(ConsumedSecondsAgo(5) with { SuccessorUnused = false }, Now).ShouldBe(RefreshDecision.ReuseDetected);

    [Fact]
    public void Without_the_kept_copy_the_previous_token_is_reuse() =>
        RefreshRotation.Decide(ConsumedSecondsAgo(5) with { SuccessorCopyKept = false }, Now).ShouldBe(RefreshDecision.ReuseDetected);

    [Fact]
    public void A_token_unused_for_90_days_is_expired() =>
        RefreshRotation.Decide(Unused() with { TokenExpiresAt = Now }, Now).ShouldBe(RefreshDecision.Expired);

    [Fact]
    public void A_session_365_days_old_is_expired_even_if_used_daily()
    {
        RefreshRotation.Decide(Unused() with { SessionCreatedAt = Now.AddDays(-365) }, Now).ShouldBe(RefreshDecision.Expired);
        RefreshRotation.Decide(Unused() with { SessionCreatedAt = Now.AddDays(-365).AddSeconds(1) }, Now).ShouldBe(RefreshDecision.Rotate);
    }

    [Fact]
    public void An_ended_session_or_revoked_token_is_session_ended()
    {
        RefreshRotation.Decide(Unused() with { SessionEnded = true }, Now).ShouldBe(RefreshDecision.SessionEnded);
        RefreshRotation.Decide(ConsumedSecondsAgo(1) with { TokenRevoked = true }, Now).ShouldBe(RefreshDecision.SessionEnded);
    }

    [Fact]
    public void The_kept_copy_may_be_erased_after_the_window()
    {
        RefreshRotation.SuccessorCopyExpired(Now.AddSeconds(-60), Now).ShouldBeFalse();
        RefreshRotation.SuccessorCopyExpired(Now.AddSeconds(-61), Now).ShouldBeTrue();
    }
}
