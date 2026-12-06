using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

public sealed class LoginThrottleTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

    [Theory]
    [InlineData(0, 0)]
    [InlineData(4, 0)]
    [InlineData(5, 2)]
    [InlineData(6, 4)]
    [InlineData(7, 8)]
    [InlineData(8, 16)]
    [InlineData(9, 32)]
    [InlineData(10, 60)]
    [InlineData(11, 60)]
    [InlineData(1_000, 60)]
    public void The_delay_is_2_to_the_n_minus_4_seconds_from_the_5th_failure_capped_at_60(int failures, int seconds) =>
        LoginThrottle.DelayAfter(failures).ShouldBe(TimeSpan.FromSeconds(seconds));

    [Fact]
    public void No_record_means_no_wait() => LoginThrottle.RemainingWait(null, Now).ShouldBe(TimeSpan.Zero);

    [Fact]
    public void The_wait_counts_down_from_the_last_failure()
    {
        var state = new LoginThrottleState(6, Now);

        LoginThrottle.RemainingWait(state, Now).ShouldBe(TimeSpan.FromSeconds(4));
        LoginThrottle.RemainingWait(state, Now.AddSeconds(3)).ShouldBe(TimeSpan.FromSeconds(1));
        LoginThrottle.RemainingWait(state, Now.AddSeconds(4)).ShouldBe(TimeSpan.Zero);
    }

    [Fact]
    public void A_record_24_hours_old_no_longer_counts()
    {
        var state = new LoginThrottleState(50, Now);

        LoginThrottle.IsStale(state, Now.AddHours(24)).ShouldBeTrue();
        LoginThrottle.IsStale(state, Now.AddHours(24).AddTicks(-1)).ShouldBeFalse();
        LoginThrottle.RemainingWait(state, Now.AddHours(24)).ShouldBe(TimeSpan.Zero);
        LoginThrottle.RecordFailure(state, Now.AddHours(24)).ShouldBe(new LoginThrottleState(1, Now.AddHours(24)));
    }

    [Fact]
    public void Each_failure_adds_one_and_moves_the_time()
    {
        var first = LoginThrottle.RecordFailure(null, Now);
        var second = LoginThrottle.RecordFailure(first, Now.AddMinutes(1));

        first.ShouldBe(new LoginThrottleState(1, Now));
        second.ShouldBe(new LoginThrottleState(2, Now.AddMinutes(1)));
    }

    [Fact]
    public void The_count_is_capped() =>
        LoginThrottle.RecordFailure(new LoginThrottleState(1_000, Now), Now).Failures.ShouldBe(1_000);
}
