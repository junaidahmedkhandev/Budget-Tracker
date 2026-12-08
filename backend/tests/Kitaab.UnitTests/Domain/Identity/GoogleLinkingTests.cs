using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

/// <summary>The Google linking rule (PLAN §10.2, the 2B plan's table), case by case.</summary>
public sealed class GoogleLinkingTests
{
    private static readonly GoogleLinkCandidate Verified = new(Deactivated: false, EmailConfirmed: true, PasswordUnconfirmed: false, HasGoogleLogin: false);

    [Fact]
    public void A_linked_sub_signs_in_to_its_account_whatever_the_address_matches()
    {
        GoogleLinking.Decide(linkedBySub: Verified, byEmail: null, authoritative: true).ShouldBe(GoogleLinkOutcome.SignInLinked);

        // Even an unverified or unconfirmed linked account: the sub was linked when the rule allowed it.
        GoogleLinking.Decide(Verified with { EmailConfirmed = false, PasswordUnconfirmed = true }, null, authoritative: true).ShouldBe(GoogleLinkOutcome.SignInLinked);

        // The sub wins over an address match: the account found by address isn't considered at all.
        GoogleLinking.Decide(Verified, byEmail: Verified with { HasGoogleLogin = true }, authoritative: true).ShouldBe(GoogleLinkOutcome.SignInLinked);
    }

    [Fact]
    public void A_linked_but_deactivated_account_is_refused() =>
        GoogleLinking.Decide(Verified with { Deactivated = true }, null, authoritative: true).ShouldBe(GoogleLinkOutcome.Deactivated);

    [Fact]
    public void No_link_and_no_account_creates_one() =>
        GoogleLinking.Decide(null, null, authoritative: true).ShouldBe(GoogleLinkOutcome.Create);

    [Fact]
    public void A_verified_account_with_a_confirmed_password_and_no_Google_login_is_linked() =>
        GoogleLinking.Decide(null, Verified, authoritative: true).ShouldBe(GoogleLinkOutcome.Link);

    [Theory]
    [InlineData(false, false)] // unverified address (SPEC F2)
    [InlineData(true, true)]   // verified, but the password was set without proof of the inbox (2A review item 10)
    [InlineData(false, true)]
    public void An_unverified_account_or_an_unconfirmed_password_requires_the_reset_first(bool emailConfirmed, bool passwordUnconfirmed) =>
        GoogleLinking.Decide(null, Verified with { EmailConfirmed = emailConfirmed, PasswordUnconfirmed = passwordUnconfirmed }, authoritative: true)
            .ShouldBe(GoogleLinkOutcome.RequireVerification);

    [Fact]
    public void An_account_already_linked_to_another_Google_account_is_a_conflict()
    {
        GoogleLinking.Decide(null, Verified with { HasGoogleLogin = true }, authoritative: true).ShouldBe(GoogleLinkOutcome.ProviderConflict);

        // The conflict comes before the verification rule: no reset email is sent for it.
        GoogleLinking.Decide(null, Verified with { HasGoogleLogin = true, EmailConfirmed = false }, authoritative: true).ShouldBe(GoogleLinkOutcome.ProviderConflict);
    }

    [Fact]
    public void A_deactivated_account_with_the_address_is_refused_before_anything_else() =>
        GoogleLinking.Decide(null, Verified with { Deactivated = true, HasGoogleLogin = true, EmailConfirmed = false }, authoritative: true)
            .ShouldBe(GoogleLinkOutcome.Deactivated);

    // Authority (owner's review of push 2): an existing account is linked automatically only when Google is
    // authoritative for the address.

    [Fact]
    public void Without_authority_an_existing_account_requires_signing_in_first_and_nothing_else_changes()
    {
        GoogleLinking.Decide(null, Verified, authoritative: false).ShouldBe(GoogleLinkOutcome.RequiresSignIn);
        GoogleLinking.Decide(null, Verified with { EmailConfirmed = false, PasswordUnconfirmed = true }, authoritative: false)
            .ShouldBe(GoogleLinkOutcome.RequiresSignIn, "no reset email without authority");

        // A linked sub and a free address are decided before authority.
        GoogleLinking.Decide(Verified, null, authoritative: false).ShouldBe(GoogleLinkOutcome.SignInLinked);
        GoogleLinking.Decide(Verified with { Deactivated = true }, null, authoritative: false).ShouldBe(GoogleLinkOutcome.Deactivated);
        GoogleLinking.Decide(null, null, authoritative: false).ShouldBe(GoogleLinkOutcome.Create);
    }

    [Fact]
    public void Without_authority_the_answer_reveals_nothing_about_the_existing_accounts_state()
    {
        // Deactivated, linked to another Google account, unverified: all the same answer (owner's review of 2b).
        GoogleLinking.Decide(null, Verified with { Deactivated = true }, authoritative: false).ShouldBe(GoogleLinkOutcome.RequiresSignIn);
        GoogleLinking.Decide(null, Verified with { HasGoogleLogin = true }, authoritative: false).ShouldBe(GoogleLinkOutcome.RequiresSignIn);
        GoogleLinking.Decide(null, Verified with { Deactivated = true, HasGoogleLogin = true, EmailConfirmed = false }, authoritative: false)
            .ShouldBe(GoogleLinkOutcome.RequiresSignIn);
    }

    [Theory]
    [InlineData("ALI@GMAIL.COM", null, true)]
    [InlineData("ali@gmail.com", null, true)]
    [InlineData("ALI@GOOGLEMAIL.COM", null, true)]
    [InlineData("ALI@COMPANY.COM", "company.com", true)]   // Google Workspace: hd equals the domain
    [InlineData("ALI@COMPANY.COM", "Company.Com", true)]   // case-insensitive
    [InlineData("ALI@COMPANY.COM", null, false)]           // no hd: Google isn't authoritative
    [InlineData("ALI@COMPANY.COM", "", false)]
    [InlineData("ALI@COMPANY.COM", "other.com", false)]
    [InlineData("ALI@MAIL.COMPANY.COM", "company.com", false)] // a subdomain isn't the hosted domain
    [InlineData("ALI@COMPANY.COM", "mail.company.com", false)]
    [InlineData("ALI@GMAIL.COM.EVIL.COM", null, false)]    // look-alikes
    [InlineData("ALI@EVILGMAIL.COM", null, false)]
    [InlineData("ALI@SUB.GMAIL.COM", null, false)]
    [InlineData("\"A@GMAIL.COM\"@EVIL.COM", null, false)]  // the domain is after the last @
    [InlineData("NO-AT-SIGN", null, false)]
    [InlineData("TRAILING@", null, false)]
    public void Google_is_authoritative_only_for_Gmail_and_for_its_own_Workspace_domain(string normalizedEmail, string? hd, bool authoritative) =>
        GoogleAuthority.IsAuthoritative(normalizedEmail, hd).ShouldBe(authoritative);
}
