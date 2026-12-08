using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

public sealed class SessionsTests
{
    [Theory]
    [InlineData(SessionEndReason.SignedOut, true)]
    [InlineData(SessionEndReason.Replaced, true)]
    [InlineData(SessionEndReason.Expired, true)]
    [InlineData(SessionEndReason.UserRevoked, false)]
    [InlineData(SessionEndReason.RefreshReuse, false)]
    [InlineData(SessionEndReason.PasswordReset, false)]
    [InlineData(SessionEndReason.AccountDeactivated, false)]
    [InlineData(SessionEndReason.PasswordChanged, false)]
    [InlineData(SessionEndReason.ReauthFailed, false)]
    [InlineData(SessionEndReason.EmailReverted, false)]
    public void Only_normal_endings_let_a_device_skip_the_login_delay(SessionEndReason reason, bool normal) =>
        Sessions.EndedNormally(reason).ShouldBe(normal);

    [Fact]
    public void Every_reason_round_trips_through_its_stored_form()
    {
        foreach (var reason in Enum.GetValues<SessionEndReason>())
        {
            Sessions.FromStored(Sessions.ToStored(reason)).ShouldBe(reason);
        }

        Sessions.StoredReasons.ShouldBe(
            ["signed_out", "replaced", "expired", "user_revoked", "refresh_reuse", "password_reset", "account_deactivated",
             "password_changed", "reauth_failed", "email_reverted"],
            ignoreOrder: true);
    }

    [Theory]
    [InlineData(0, 90)]
    [InlineData(274, 364)]
    [InlineData(275, 365)]
    [InlineData(276, 365)]
    [InlineData(364, 365)]
    public void A_refresh_token_expires_90_days_on_but_never_after_the_sessions_day_365(int issuedOnDay, int expiresOnDay)
    {
        var created = new DateTimeOffset(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

        Sessions.RefreshExpiresAt(created.AddDays(issuedOnDay), created).ShouldBe(created.AddDays(expiresOnDay));
    }

    [Fact]
    public void An_unknown_stored_reason_throws() =>
        Should.Throw<ArgumentOutOfRangeException>(() => Sessions.FromStored("lost"));

    [Fact]
    public void Email_link_lifetimes_are_the_approved_ones()
    {
        EmailLinks.LifetimeOf(EmailLinkKind.VerifyEmail).ShouldBe(TimeSpan.FromHours(24));
        EmailLinks.LifetimeOf(EmailLinkKind.ChangeEmail).ShouldBe(TimeSpan.FromHours(24));
        EmailLinks.LifetimeOf(EmailLinkKind.ResetPassword).ShouldBe(TimeSpan.FromHours(1));
    }
}
