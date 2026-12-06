namespace Kitaab.Domain.Identity;

/// <summary>The failure record for one normalized email (a row of identity.login_throttle).</summary>
public sealed record LoginThrottleState(int Failures, DateTimeOffset LastFailureAt);

/// <summary>
/// The progressive login delay (PLAN §10.2). It's keyed by the email, never the account, so an unknown
/// email is delayed exactly like a known one. From the 5th failure the next attempt waits
/// 2^(n−4) seconds, at most 60; the count restarts after 24 hours without a failure. No hard lockout.
/// </summary>
public static class LoginThrottle
{
    /// <summary>Failures before any delay applies.</summary>
    public const int FreeFailures = 4;

    public static readonly TimeSpan MaxDelay = TimeSpan.FromSeconds(60);

    /// <summary>A record this old no longer counts, and the daily job deletes it.</summary>
    public static readonly TimeSpan ResetAfter = TimeSpan.FromHours(24);

    /// <summary>The count is capped so it can't overflow; any count past 10 already means 60 s.</summary>
    private const int MaxCountedFailures = 1_000;

    /// <summary>The wait that follows <paramref name="failures"/> consecutive failures.</summary>
    public static TimeSpan DelayAfter(int failures)
    {
        if (failures <= FreeFailures)
        {
            return TimeSpan.Zero;
        }

        // 2, 4, 8, 16, 32 seconds, then 64 would pass the cap, so 60 from the 10th failure on.
        var exponent = failures - FreeFailures;
        return exponent >= 6 ? MaxDelay : TimeSpan.FromSeconds(1 << exponent);
    }

    /// <summary>How long the caller must still wait before the password is checked; zero when it may try now.</summary>
    public static TimeSpan RemainingWait(LoginThrottleState? state, DateTimeOffset now)
    {
        if (state is null || IsStale(state, now))
        {
            return TimeSpan.Zero;
        }

        var allowedAt = state.LastFailureAt + DelayAfter(state.Failures);
        return allowedAt > now ? allowedAt - now : TimeSpan.Zero;
    }

    /// <summary>The record after one more failure at <paramref name="now"/>.</summary>
    public static LoginThrottleState RecordFailure(LoginThrottleState? state, DateTimeOffset now) =>
        state is null || IsStale(state, now)
            ? new LoginThrottleState(1, now)
            : new LoginThrottleState(Math.Min(state.Failures + 1, MaxCountedFailures), now);

    /// <summary>True when the record is old enough to be ignored and purged.</summary>
    public static bool IsStale(LoginThrottleState state, DateTimeOffset now)
    {
        ArgumentNullException.ThrowIfNull(state);
        return now - state.LastFailureAt >= ResetAfter;
    }
}
