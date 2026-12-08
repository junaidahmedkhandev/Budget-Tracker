using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

public sealed class ReauthTests
{
    [Fact]
    public void Every_purpose_round_trips_through_its_wire_form()
    {
        foreach (var purpose in Enum.GetValues<ReauthPurpose>())
        {
            Reauth.TryParse(Reauth.ToStored(purpose), out var parsed).ShouldBeTrue();
            parsed.ShouldBe(purpose);
        }

        Reauth.StoredPurposes.ShouldBe(["change_password", "change_email", "delete_account", "link_google", "unlink_google"], ignoreOrder: true);
        Should.Throw<ArgumentOutOfRangeException>(() => Reauth.ToStored((ReauthPurpose)99));
    }

    [Fact]
    public void Only_linking_Google_refuses_a_Google_re_auth()
    {
        foreach (var purpose in Enum.GetValues<ReauthPurpose>())
        {
            Reauth.AcceptsGoogle(purpose).ShouldBe(purpose != ReauthPurpose.LinkGoogle, purpose.ToString());
        }
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("Change_Password")]
    [InlineData("delete_book")] // a later phase's purpose, not valid yet
    public void Unknown_purposes_are_refused(string? stored) =>
        Reauth.TryParse(stored, out _).ShouldBeFalse();

    [Theory]
    [InlineData(1, false)]
    [InlineData(4, false)]
    [InlineData(5, true)]
    [InlineData(6, true)]
    public void The_fifth_wrong_password_on_a_session_ends_it(int failures, bool ends) =>
        Reauth.EndsSession(failures).ShouldBe(ends);

    [Fact]
    public void A_reauth_token_lasts_five_minutes() => Reauth.TokenLifetime.ShouldBe(TimeSpan.FromMinutes(5));

    [Fact]
    public void Every_link_kind_has_its_approved_lifetime()
    {
        EmailLinks.LifetimeOf(EmailLinkKind.VerifyEmail).ShouldBe(TimeSpan.FromHours(24));
        EmailLinks.LifetimeOf(EmailLinkKind.ChangeEmail).ShouldBe(TimeSpan.FromHours(24));
        EmailLinks.LifetimeOf(EmailLinkKind.ResetPassword).ShouldBe(TimeSpan.FromHours(1));
        EmailLinks.LifetimeOf(EmailLinkKind.RevertEmailChange).ShouldBe(TimeSpan.FromDays(7));
        Should.Throw<ArgumentOutOfRangeException>(() => EmailLinks.LifetimeOf((EmailLinkKind)99));
    }
}
