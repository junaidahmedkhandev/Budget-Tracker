using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>Google sign-in (PLAN §10.2, the 2B plan's linking table) against the in-memory stores.</summary>
public sealed class GoogleSignInTests
{
    private const string Sub = "109876543210987654321";

    private readonly IdentityFakes _db = new();

    private Task<TokenPair> SignInAsync(string email = "ali@example.com", string sub = Sub, string? locale = null, DeviceInfo? device = null) =>
        _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand(FakeGoogle.Token(sub, email), device ?? IdentityFakes.Device(), locale), CancellationToken.None);

    [Fact]
    public async Task A_new_address_creates_a_verified_account_without_a_password_and_signs_in()
    {
        var pair = await SignInAsync(locale: "ur");

        pair.IsNewAccount.ShouldBeTrue();
        var account = _db.Accounts.Rows.Values.ShouldHaveSingleItem();
        account.Id.ShouldBe(pair.User.Id);
        account.EmailConfirmed.ShouldBeTrue();
        account.PasswordHash.ShouldBeNull();
        account.PasswordUnconfirmed.ShouldBeFalse();
        account.Locale.ShouldBe("ur");
        account.NormalizedEmail.ShouldBe(EmailAddresses.Normalize("ali@example.com"));
        _db.Logins.Rows.ShouldBe([(account.Id, GoogleLinking.Provider, Sub)]);
        _db.Entitlements.Assigned.ShouldBe([account.Id]);
        _db.Sessions.Rows.Values.ShouldHaveSingleItem().UserId.ShouldBe(account.Id);
        _db.Outbox.Messages.ShouldBeEmpty("no new-sign-in email for an account's very first session");
        _db.Audit.Types.ShouldBe([AuditEvents.AccountRegistered, AuditEvents.SignInSucceeded]);
        _db.Audit.Events[0].Details["provider"].ShouldBe("google");
        _db.Commits.ShouldBe(1);
    }

    [Fact]
    public async Task A_new_account_defaults_to_English_and_an_unknown_locale_is_refused_before_Google_is_asked()
    {
        (await SignInAsync()).IsNewAccount.ShouldBeTrue();
        _db.Accounts.Rows.Values.Single().Locale.ShouldBe("en");

        var error = await Should.ThrowAsync<DomainRuleException>(() => SignInAsync("other@example.com", "other-sub", locale: "fr"));
        error.Code.ShouldBe(IdentityInput.LocaleInvalid);
        _db.Google.Validations.ShouldBe(1);
    }

    [Fact]
    public async Task A_verified_account_with_a_confirmed_password_is_linked_and_its_owner_is_told()
    {
        var account = _db.AddAccount("Ali@Example.com");

        var pair = await SignInAsync("ali@example.com");

        pair.IsNewAccount.ShouldBeFalse();
        pair.User.Id.ShouldBe(account.Id);
        _db.Logins.Rows.ShouldBe([(account.Id, GoogleLinking.Provider, Sub)]);
        _db.Outbox.Messages.Select(m => m.Type).ShouldBe([EmailMessageType.GoogleLinked, EmailMessageType.NewSignIn], ignoreOrder: true);
        _db.Audit.Types.ShouldContain(AuditEvents.GoogleLinked);
        _db.Accounts.Rows[account.Id].PasswordHash.ShouldBe(account.PasswordHash, "linking leaves the password alone");
        _db.Entitlements.Assigned.ShouldBeEmpty("an existing account already has its plan");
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
    public async Task Linking_to_an_unverified_account_or_an_unconfirmed_password_is_refused_with_a_reset_email(bool confirmed, bool passwordUnconfirmed)
    {
        var account = _db.AddAccount(confirmed: confirmed, passwordUnconfirmed: passwordUnconfirmed);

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
        _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        _db.EmailLimiter.Full = true;

        await Should.ThrowAsync<RateLimitedException>(() => SignInAsync());

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Audit.Events.ShouldBeEmpty();
    }

    [Fact]
    public async Task An_account_linked_to_a_different_Google_account_is_a_conflict_and_nothing_is_sent()
    {
        var account = _db.AddAccount();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "another-google-account");

        var error = await Should.ThrowAsync<ConflictException>(() => SignInAsync());

        error.Code.ShouldBe(AuthCodes.ProviderConflict);
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Sessions.Rows.ShouldBeEmpty();
        _db.Logins.Rows.Count.ShouldBe(1);
    }

    [Fact]
    public async Task The_sub_wins_over_the_address_an_account_with_Googles_new_address_isnt_touched()
    {
        var linked = _db.AddAccount("old.address@example.com");
        _db.Logins.Add(linked.Id, GoogleLinking.Provider, Sub);
        var other = _db.AddAccount("ali@example.com");

        var pair = await SignInAsync("ali@example.com");

        pair.User.Id.ShouldBe(linked.Id);
        pair.User.Email.ShouldBe("old.address@example.com", "the account keeps its own address");
        _db.Logins.Rows.ShouldBe([(linked.Id, GoogleLinking.Provider, Sub)]);
        _db.Accounts.Rows[other.Id].ShouldBe(other);
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.UserId == linked.Id);
    }

    [Fact]
    public async Task A_deactivated_account_is_refused_whether_found_by_link_or_by_address()
    {
        var byLink = _db.AddAccount("linked@example.com", deactivatedAt: IdentityFakes.Start);
        _db.Logins.Add(byLink.Id, GoogleLinking.Provider, Sub);
        _db.AddAccount("ali@example.com", deactivatedAt: IdentityFakes.Start);

        (await Should.ThrowAsync<AuthenticationFailedException>(() => SignInAsync("anything@example.com"))).Code.ShouldBe(AuthCodes.AccountDeactivated);
        (await Should.ThrowAsync<AuthenticationFailedException>(() => SignInAsync("ali@example.com", "another-sub"))).Code.ShouldBe(AuthCodes.AccountDeactivated);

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
            Guid.CreateVersion7(), "ali@example.com", EmailAddresses.Normalize("ali@example.com"), true, null, SecurityStamps.Create(), "en", null, false);
        _db.CommitFailures.Enqueue(new UniqueViolationException(constraint, new InvalidOperationException()));
        _db.AfterRollback = () =>
        {
            _db.Accounts.Rows[winner.Id] = winner;
            _db.Logins.Add(winner.Id, GoogleLinking.Provider, Sub);
        };

        var pair = await SignInAsync();

        pair.User.Id.ShouldBe(winner.Id);
        pair.IsNewAccount.ShouldBeFalse();
        _db.Accounts.Rows.Count.ShouldBe(1);
        _db.Logins.Rows.Count.ShouldBe(1);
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
