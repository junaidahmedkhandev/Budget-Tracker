using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

/// <summary>The Google linking rule (PLAN §10.2, the 2B plan's table), case by case.</summary>
public sealed class GoogleLinkingTests
{
    private static readonly GoogleLinkCandidate Verified = new(Deactivated: false, EmailConfirmed: true, PasswordUnconfirmed: false, HasGoogleLogin: false);

    [Fact]
    public void A_linked_sub_signs_in_to_its_account_whatever_the_address_matches()
    {
        GoogleLinking.Decide(linkedBySub: Verified, byEmail: null).ShouldBe(GoogleLinkOutcome.SignInLinked);

        // Even an unverified or unconfirmed linked account: the sub was linked when the rule allowed it.
        GoogleLinking.Decide(Verified with { EmailConfirmed = false, PasswordUnconfirmed = true }, null).ShouldBe(GoogleLinkOutcome.SignInLinked);

        // The sub wins over an address match: the account found by address isn't considered at all.
        GoogleLinking.Decide(Verified, byEmail: Verified with { HasGoogleLogin = true }).ShouldBe(GoogleLinkOutcome.SignInLinked);
    }

    [Fact]
    public void A_linked_but_deactivated_account_is_refused() =>
        GoogleLinking.Decide(Verified with { Deactivated = true }, null).ShouldBe(GoogleLinkOutcome.Deactivated);

    [Fact]
    public void No_link_and_no_account_creates_one() =>
        GoogleLinking.Decide(null, null).ShouldBe(GoogleLinkOutcome.Create);

    [Fact]
    public void A_verified_account_with_a_confirmed_password_and_no_Google_login_is_linked() =>
        GoogleLinking.Decide(null, Verified).ShouldBe(GoogleLinkOutcome.Link);

    [Theory]
    [InlineData(false, false)] // unverified address (SPEC F2)
    [InlineData(true, true)]   // verified, but the password was set without proof of the inbox (2A review item 10)
    [InlineData(false, true)]
    public void An_unverified_account_or_an_unconfirmed_password_requires_the_reset_first(bool emailConfirmed, bool passwordUnconfirmed) =>
        GoogleLinking.Decide(null, Verified with { EmailConfirmed = emailConfirmed, PasswordUnconfirmed = passwordUnconfirmed })
            .ShouldBe(GoogleLinkOutcome.RequireVerification);

    [Fact]
    public void An_account_already_linked_to_another_Google_account_is_a_conflict()
    {
        GoogleLinking.Decide(null, Verified with { HasGoogleLogin = true }).ShouldBe(GoogleLinkOutcome.ProviderConflict);

        // The conflict comes before the verification rule: no reset email is sent for it.
        GoogleLinking.Decide(null, Verified with { HasGoogleLogin = true, EmailConfirmed = false }).ShouldBe(GoogleLinkOutcome.ProviderConflict);
    }

    [Fact]
    public void A_deactivated_account_with_the_address_is_refused_before_anything_else() =>
        GoogleLinking.Decide(null, Verified with { Deactivated = true, HasGoogleLogin = true, EmailConfirmed = false })
            .ShouldBe(GoogleLinkOutcome.Deactivated);
}
