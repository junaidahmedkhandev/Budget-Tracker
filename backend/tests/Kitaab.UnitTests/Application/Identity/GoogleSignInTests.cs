using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// Google sign-in (PLAN §10.2: the linking table, and authority from the owner's review of push 2) against
/// the in-memory stores. Gmail addresses are ones Google is authoritative for; example.com isn't.
/// </summary>
public sealed class GoogleSignInTests
{
    private const string Sub = "109876543210987654321";
    private const string Gmail = "ali@gmail.com";
    private const string Other = "ali@example.com";

    private readonly IdentityFakes _db = new();

    private Task<TokenPair> SignInAsync(string email = Gmail, string sub = Sub, string? locale = null, DeviceInfo? device = null, string? hd = null) =>
        _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand(FakeGoogle.Token(sub, email, hd), device ?? IdentityFakes.Device(), locale), CancellationToken.None);

    [Fact]
    public async Task A_new_Gmail_address_creates_a_verified_account_with_a_proven_link_and_signs_in()
    {
        var pair = await SignInAsync(locale: "ur");

        pair.IsNewAccount.ShouldBeTrue();
        var account = _db.Accounts.Rows.Values.ShouldHaveSingleItem();
        account.Id.ShouldBe(pair.User.Id);
        account.EmailConfirmed.ShouldBeTrue();
        account.PasswordHash.ShouldBeNull();
        account.PasswordUnconfirmed.ShouldBeFalse();
        account.Locale.ShouldBe("ur");
        _db.Logins.Rows.ShouldBe([new FakeLogin(account.Id, GoogleLinking.Provider, Sub, InboxProven: true, Gmail)]);
        _db.Entitlements.Assigned.ShouldBe([account.Id]);
        _db.Sessions.Rows.Values.ShouldHaveSingleItem().UserId.ShouldBe(account.Id);
        _db.Outbox.Messages.ShouldBeEmpty("no new-sign-in email for an account's very first session, and nothing to verify");
        _db.Audit.Types.ShouldBe([AuditEvents.AccountRegistered, AuditEvents.SignInSucceeded]);
        _db.Audit.Events[0].Details["provider"].ShouldBe("google");
        _db.Audit.Events[0].Details["authoritative"].ShouldBe("true");
        _db.Commits.ShouldBe(1);
    }

    [Fact]
    public async Task A_Workspace_address_with_its_own_hd_is_authoritative_too()
    {
        await SignInAsync("ali@company.com", hd: "company.com");

        _db.Accounts.Rows.Values.Single().EmailConfirmed.ShouldBeTrue();
        _db.Logins.Rows.Single().InboxProven.ShouldBeTrue();
    }

    [Fact]
    public async Task Without_authority_a_new_account_is_unverified_its_link_unproven_and_it_gets_the_in_app_verify_email()
    {
        var pair = await SignInAsync(Other);

        pair.IsNewAccount.ShouldBeTrue();
        pair.User.EmailVerified.ShouldBeFalse();
        var account = _db.Accounts.Rows.Values.ShouldHaveSingleItem();
        account.EmailConfirmed.ShouldBeFalse();
        account.PasswordUnconfirmed.ShouldBeFalse("there's no password");
        _db.Logins.Rows.ShouldBe([new FakeLogin(account.Id, GoogleLinking.Provider, Sub, InboxProven: false, Other)]);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.VerifyEmailInApp, account.Id)]);
        _db.Audit.Events[0].Details["authoritative"].ShouldBe("false");
    }

    [Fact]
    public async Task A_new_account_defaults_to_English_and_an_unknown_locale_is_refused_before_Google_is_asked()
    {
        (await SignInAsync()).IsNewAccount.ShouldBeTrue();
        _db.Accounts.Rows.Values.Single().Locale.ShouldBe("en");

        var error = await Should.ThrowAsync<DomainRuleException>(() => SignInAsync("other@gmail.com", "other-sub", locale: "fr"));
        error.Code.ShouldBe(IdentityInput.LocaleInvalid);
        _db.Google.Validations.ShouldBe(1);
    }

    [Fact]
    public async Task With_authority_a_verified_account_with_a_confirmed_password_is_linked_proven_and_its_owner_is_told()
    {
        var account = _db.AddAccount("Ali@Gmail.com");

        var pair = await SignInAsync(Gmail);

        pair.IsNewAccount.ShouldBeFalse();
        pair.User.Id.ShouldBe(account.Id);
        _db.Logins.Rows.ShouldBe([new FakeLogin(account.Id, GoogleLinking.Provider, Sub, InboxProven: true, Gmail)]);
        _db.Outbox.Messages.Select(m => m.Type).ShouldBe([EmailMessageType.GoogleLinked], "its first sign-in ever: the link is the news");
        _db.Audit.Types.ShouldContain(AuditEvents.GoogleLinked);
        _db.Accounts.Rows[account.Id].PasswordHash.ShouldBe(account.PasswordHash, "linking leaves the password alone");
        _db.Entitlements.Assigned.ShouldBeEmpty("an existing account already has its plan");
    }

    [Fact]
    public async Task Linking_on_a_new_device_tells_an_account_that_signed_in_before_about_both()
    {
        _db.AddAccount(Gmail);
        await _db.Login().HandleAsync(new LoginCommand(Gmail, "correct horse 42", IdentityFakes.Device()), CancellationToken.None);
        _db.Outbox.Messages.ShouldBeEmpty();

        await SignInAsync(Gmail, device: IdentityFakes.Device(Guid.CreateVersion7()));

        _db.Outbox.Messages.Select(m => m.Type).ShouldBe([EmailMessageType.GoogleLinked, EmailMessageType.NewSignIn], ignoreOrder: true);
    }

    [Theory]
    [InlineData(true, false)]
    [InlineData(false, false)]
    [InlineData(true, true)]
    public async Task Without_authority_an_existing_account_is_never_linked_and_nothing_is_sent(bool confirmed, bool passwordUnconfirmed)
    {
        var account = _db.AddAccount(Other, confirmed: confirmed, passwordUnconfirmed: passwordUnconfirmed);

        var error = await Should.ThrowAsync<ConflictException>(() => SignInAsync(Other));

        error.Code.ShouldBe(AuthCodes.LinkRequiresSignIn);
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBeEmpty("the address's current owner didn't ask for anything");
        _db.EmailLimiter.Acquired.ShouldBeEmpty();
        _db.Accounts.Rows[account.Id].ShouldBe(account);
    }

    [Fact]
    public async Task Without_authority_a_deactivated_account_or_one_linked_elsewhere_gets_the_same_answer()
    {
        var deactivated = _db.AddAccount(Other, deactivatedAt: IdentityFakes.Start);
        (await Should.ThrowAsync<ConflictException>(() => SignInAsync(Other))).Code.ShouldBe(AuthCodes.LinkRequiresSignIn);

        var linkedElsewhere = _db.AddAccount("bilal@example.com");
        _db.Logins.Add(linkedElsewhere.Id, GoogleLinking.Provider, "another-google-account", inboxProven: false);
        (await Should.ThrowAsync<ConflictException>(() => SignInAsync("bilal@example.com"))).Code.ShouldBe(AuthCodes.LinkRequiresSignIn);

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Accounts.Rows[deactivated.Id].ShouldBe(deactivated);
    }

    [Fact]
    public async Task A_linked_sub_still_works_without_authority_and_a_deactivated_one_is_still_401()
    {
        var linked = _db.AddAccount(Other);
        _db.Logins.Add(linked.Id, GoogleLinking.Provider, Sub, inboxProven: false);
        (await SignInAsync(Other)).User.Id.ShouldBe(linked.Id);

        _db.Accounts.Rows[linked.Id] = _db.Accounts.Rows[linked.Id] with { DeactivatedAt = IdentityFakes.Start };
        (await Should.ThrowAsync<AuthenticationFailedException>(() => SignInAsync(Other))).Code.ShouldBe(AuthCodes.AccountDeactivated);
    }

    [Fact]
    public async Task An_hd_for_another_domain_gives_no_authority()
    {
        _db.AddAccount("ali@company.com");

        (await Should.ThrowAsync<ConflictException>(() => SignInAsync("ali@company.com", hd: "other.com"))).Code.ShouldBe(AuthCodes.LinkRequiresSignIn);
    }

    [Fact]
    public async Task Signing_in_again_with_the_same_Google_account_uses_the_link()
    {
        var first = await SignInAsync();
        _db.Outbox.Messages.Clear();

        var second = await SignInAsync(device: IdentityFakes.Device(Guid.CreateVersion7()));

        second.IsNewAccount.ShouldBeFalse();
        second.User.Id.ShouldBe(first.User.Id);
        _db.Logins.Rows.Count.ShouldBe(1);
        _db.Outbox.Messages.Select(m => m.Type).ShouldBe([EmailMessageType.NewSignIn], "a second device is a new sign-in");
    }

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, true)]
    public async Task With_authority_an_unverified_account_or_an_unconfirmed_password_is_refused_with_a_reset_email(bool confirmed, bool passwordUnconfirmed)
    {
        var account = _db.AddAccount(Gmail, confirmed: confirmed, passwordUnconfirmed: passwordUnconfirmed);

        var error = await Should.ThrowAsync<ConflictException>(() => SignInAsync());

        error.Code.ShouldBe(AuthCodes.LinkRequiresVerification);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.GoogleLinkReset, account.Id)]);
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Audit.Types.ShouldBe([AuditEvents.GoogleLinkRefused]);
        _db.EmailLimiter.Acquired.ShouldHaveSingleItem("the reset email counts toward the address's hourly limit");
        _db.Accounts.Rows[account.Id].ShouldBe(account, "the account isn't changed");
    }

    [Fact]
    public async Task The_reset_email_respects_the_per_address_limit()
    {
        _db.AddAccount(Gmail, confirmed: false, passwordUnconfirmed: true);
        _db.EmailLimiter.Full = true;

        await Should.ThrowAsync<RateLimitedException>(() => SignInAsync());

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Audit.Events.ShouldBeEmpty();
    }

    [Fact]
    public async Task An_account_linked_to_a_different_Google_account_is_a_conflict_and_nothing_is_sent()
    {
        var account = _db.AddAccount(Gmail);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "another-google-account", inboxProven: true);

        var error = await Should.ThrowAsync<ConflictException>(() => SignInAsync());

        error.Code.ShouldBe(AuthCodes.ProviderConflict);
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Logins.Rows.Count.ShouldBe(1);
    }

    [Fact]
    public async Task The_sub_wins_over_the_address_an_account_with_Googles_new_address_isnt_touched()
    {
        var linked = _db.AddAccount("old.address@gmail.com");
        _db.Logins.Add(linked.Id, GoogleLinking.Provider, Sub, inboxProven: true);
        var other = _db.AddAccount(Gmail);

        var pair = await SignInAsync(Gmail);

        pair.User.Id.ShouldBe(linked.Id);
        pair.User.Email.ShouldBe("old.address@gmail.com", "the account keeps its own address");
        _db.Logins.Rows.ShouldBe([new FakeLogin(linked.Id, GoogleLinking.Provider, Sub, InboxProven: true)]);
        _db.Accounts.Rows[other.Id].ShouldBe(other);
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.UserId == linked.Id);
    }

    [Fact]
    public async Task A_deactivated_account_is_refused_whether_found_by_link_or_by_address()
    {
        var byLink = _db.AddAccount("linked@gmail.com", deactivatedAt: IdentityFakes.Start);
        _db.Logins.Add(byLink.Id, GoogleLinking.Provider, Sub, inboxProven: true);
        _db.AddAccount(Gmail, deactivatedAt: IdentityFakes.Start);

        (await Should.ThrowAsync<AuthenticationFailedException>(() => SignInAsync("anything@gmail.com"))).Code.ShouldBe(AuthCodes.AccountDeactivated);
        (await Should.ThrowAsync<AuthenticationFailedException>(() => SignInAsync(Gmail, "another-sub"))).Code.ShouldBe(AuthCodes.AccountDeactivated);

        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBeEmpty();
    }

    [Fact]
    public async Task An_invalid_token_or_Google_being_down_changes_nothing()
    {
        (await Should.ThrowAsync<AuthenticationFailedException>(() =>
                _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand("not-a-token", IdentityFakes.Device(), null), CancellationToken.None)))
            .Code.ShouldBe(AuthCodes.SocialTokenInvalid);

        _db.Google.Down = true;
        (await Should.ThrowAsync<ServiceUnavailableException>(() => SignInAsync())).Code.ShouldBe(AuthCodes.ProviderUnavailable);

        _db.Accounts.Rows.ShouldBeEmpty();
        _db.Commits.ShouldBe(0);
    }

    [Theory]
    [InlineData(IdentityConstraints.UsersNormalizedEmail)]
    [InlineData(IdentityConstraints.UserLoginsKey)]
    public async Task A_concurrent_sign_up_with_the_same_Google_account_is_retried_and_signs_in_to_its_account(string constraint)
    {
        // The other request commits first: this one's insert hits the unique index, rolls back, and then
        // sees the other request's account and link.
        var winner = new Account(
            Guid.CreateVersion7(), Gmail, EmailAddresses.Normalize(Gmail), true, null, SecurityStamps.Create(), "en", null, false);
        _db.CommitFailures.Enqueue(new UniqueViolationException(constraint, new InvalidOperationException()));
        _db.AfterRollback = () =>
        {
            _db.Accounts.Rows[winner.Id] = winner;
            _db.Logins.Add(winner.Id, GoogleLinking.Provider, Sub, inboxProven: true);
        };

        var pair = await SignInAsync();

        pair.User.Id.ShouldBe(winner.Id);
        pair.IsNewAccount.ShouldBeFalse();
        _db.Accounts.Rows.Count.ShouldBe(1);
        _db.Logins.Rows.Count.ShouldBe(1);
    }

    [Fact]
    public async Task A_first_sign_in_that_waited_on_the_address_lock_sees_the_other_ones_link_and_signs_in_to_it()
    {
        // Two first sign-ins with one Google account (4b's CI): this one waits on the address lock while the
        // other creates the account and its link and commits. The sub lookup comes after the lock, so this one
        // finds the link instead of an account "linked to another Google account" (auth_provider_conflict).
        var winner = new Account(
            Guid.CreateVersion7(), Gmail, EmailAddresses.Normalize(Gmail), true, null, SecurityStamps.Create(), "en", null, false);
        _db.AddressLocks.WhileWaiting = () =>
        {
            _db.Accounts.Rows[winner.Id] = winner;
            _db.Logins.Add(winner.Id, GoogleLinking.Provider, Sub, inboxProven: true, Gmail);
        };

        var pair = await SignInAsync();

        pair.User.Id.ShouldBe(winner.Id);
        pair.IsNewAccount.ShouldBeFalse();
        _db.Accounts.Rows.Count.ShouldBe(1);
        _db.Logins.Rows.Count.ShouldBe(1);
    }

    [Fact]
    public async Task Googles_address_is_locked_on_every_path_including_a_linked_sub()
    {
        await SignInAsync();
        _db.AddressLocks.Locked.Clear();

        await SignInAsync(device: IdentityFakes.Device(Guid.CreateVersion7()));

        _db.AddressLocks.Locked.ShouldBe([EmailAddresses.Normalize(Gmail)]);
    }

    [Fact]
    public async Task Losing_the_race_twice_is_a_409()
    {
        _db.CommitFailures.Enqueue(new UniqueViolationException(IdentityConstraints.SessionsActiveDevice, new InvalidOperationException()));
        _db.CommitFailures.Enqueue(new UniqueViolationException(IdentityConstraints.SessionsActiveDevice, new InvalidOperationException()));

        (await Should.ThrowAsync<ConflictException>(() => SignInAsync())).Code.ShouldBe(AuthCodes.SignInConflict);
        _db.Accounts.Rows.ShouldBeEmpty();
    }

    [Fact]
    public async Task Another_unique_violation_isnt_swallowed()
    {
        _db.CommitFailures.Enqueue(new UniqueViolationException("some_other_index", new InvalidOperationException()));

        await Should.ThrowAsync<UniqueViolationException>(() => SignInAsync());
    }
}
