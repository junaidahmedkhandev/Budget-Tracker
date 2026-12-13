using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>/v1/me, the password change and linking Google while signed in (PLAN §10.2, 2B1 push 3).</summary>
public sealed class AccountSettingsTests
{
    private const string Password = "correct horse 42";

    private readonly IdentityFakes _db = new();

    private async Task<(Account Account, Caller Caller)> SignedInAsync(
        string email = "ali@example.com", string? password = Password, bool confirmed = true, bool passwordUnconfirmed = false)
    {
        var account = _db.AddAccount(email, confirmed: confirmed, password: password, passwordUnconfirmed: passwordUnconfirmed);
        return (account, await NewSessionAsync(account));
    }

    private async Task<Caller> NewSessionAsync(Account account)
    {
        var pair = await SignIn.StartSessionAsync(
            account, IdentityFakes.Device(Guid.CreateVersion7()), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit,
            _db.Time.GetUtcNow(), CancellationToken.None);
        return new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId);
    }

    private ReauthGrant Grant(Caller caller, ReauthPurpose purpose) =>
        _db.ReauthTokens.Issued[_db.ReauthTokens.Issue(caller.UserId, caller.SessionId, purpose, _db.Time.GetUtcNow()).Token];

    private Task<ChangePasswordResult> ChangePasswordAsync(Caller caller, string newPassword = "a brand new passphrase", ReauthGrant? grant = null) =>
        _db.ChangePassword().HandleAsync(
            new ChangePasswordCommand(caller, newPassword, grant ?? Grant(caller, ReauthPurpose.ChangePassword)), CancellationToken.None);

    private Task<Done> LinkAsync(Caller caller, string sub, string email, string? hd = null) =>
        _db.LinkGoogle().HandleAsync(
            new LinkGoogleCommand(caller, FakeGoogle.Token(sub, email, hd), Grant(caller, ReauthPurpose.LinkGoogle)), CancellationToken.None);

    private Task<Done> UnlinkAsync(Caller caller) =>
        _db.UnlinkGoogle().HandleAsync(new UnlinkGoogleCommand(caller, Grant(caller, ReauthPurpose.UnlinkGoogle)), CancellationToken.None);

    // GET and PATCH /v1/me.

    [Fact]
    public async Task Me_lists_the_account_and_its_sign_in_methods()
    {
        var (account, caller) = await SignedInAsync("ali@gmail.com");
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: true, "ali@gmail.com");

        var me = await _db.GetMe().HandleAsync(new GetMeQuery(caller), CancellationToken.None);

        me.Id.ShouldBe(account.Id);
        me.Email.ShouldBe("ali@gmail.com");
        me.EmailVerified.ShouldBeTrue();
        me.HasPassword.ShouldBeTrue();
        me.Providers.ShouldBe([new SignInMethodDto("password", null, InboxProven: false), new SignInMethodDto("google", "ali@gmail.com", InboxProven: true)]);
        me.Locale.ShouldBe("en");
    }

    [Fact]
    public async Task Patch_changes_the_email_language_and_refuses_an_unknown_one()
    {
        var (account, caller) = await SignedInAsync();

        (await _db.UpdateMe().HandleAsync(new UpdateMeCommand(caller, "ur"), CancellationToken.None)).Locale.ShouldBe("ur");
        _db.Accounts.Rows[account.Id].Locale.ShouldBe("ur");

        (await Should.ThrowAsync<DomainRuleException>(() => _db.UpdateMe().HandleAsync(new UpdateMeCommand(caller, "fr"), CancellationToken.None)))
            .Code.ShouldBe(IdentityInput.LocaleInvalid);
    }

    // POST /v1/me/password.

    [Fact]
    public async Task Changing_the_password_keeps_this_session_ends_the_others_and_tells_the_owner()
    {
        var (account, caller) = await SignedInAsync();
        var other = await NewSessionAsync(account);
        var stamp = account.SecurityStamp;
        _db.Outbox.Messages.Clear();

        var result = await ChangePasswordAsync(caller);

        result.RemovedSignInMethods.ShouldBeEmpty();
        var after = _db.Accounts.Rows[account.Id];
        after.PasswordHash.ShouldBe(FakeHashing.HashOf("a brand new passphrase"));
        after.SecurityStamp.ShouldNotBe(stamp, "outstanding email links die");
        _db.Sessions.Rows[caller.SessionId].IsActive.ShouldBeTrue();
        _db.Sessions.Rows[other.SessionId].EndReason.ShouldBe(SessionEndReason.PasswordChanged);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordChanged, account.Id)]);
        _db.Audit.Events.Last().EventType.ShouldBe(AuditEvents.PasswordChanged);
    }

    [Fact]
    public async Task Adding_a_password_to_a_Google_only_account_sends_password_added()
    {
        var (account, caller) = await SignedInAsync("ali@gmail.com", password: null);
        _db.Outbox.Messages.Clear();

        await ChangePasswordAsync(caller);

        _db.Accounts.Rows[account.Id].PasswordHash.ShouldNotBeNull();
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordAdded, account.Id)]);
        _db.Audit.Events.Last().EventType.ShouldBe(AuditEvents.PasswordAdded);
    }

    [Fact]
    public async Task Changing_the_password_leaves_an_unconfirmed_password_unconfirmed()
    {
        var (account, caller) = await SignedInAsync(passwordUnconfirmed: true);

        await ChangePasswordAsync(caller);

        _db.Accounts.Rows[account.Id].PasswordUnconfirmed.ShouldBeTrue("the re-auth may have used the unconfirmed password itself");
    }

    [Fact]
    public async Task The_new_password_follows_the_registration_policy_and_nothing_changes_when_it_fails()
    {
        var (account, caller) = await SignedInAsync();
        _db.Breached.Breached.Add("a breached passphrase");

        (await Should.ThrowAsync<DomainRuleException>(() => ChangePasswordAsync(caller, "short"))).Code.ShouldBe(IdentityErrorCodes.PasswordTooShort);
        (await Should.ThrowAsync<DomainRuleException>(() => ChangePasswordAsync(caller, "a breached passphrase"))).Code.ShouldBe(IdentityErrorCodes.PasswordBreached);

        _db.Accounts.Rows[account.Id].ShouldBe(account);
        _db.UsedReauth.Used.ShouldBeEmpty("a refused change doesn't spend the token");
    }

    [Fact]
    public async Task The_reauth_token_is_spent_and_a_second_use_or_the_wrong_purpose_is_403()
    {
        var (_, caller) = await SignedInAsync();
        var grant = Grant(caller, ReauthPurpose.ChangePassword);
        await ChangePasswordAsync(caller, grant: grant);

        (await Should.ThrowAsync<ForbiddenException>(() => ChangePasswordAsync(caller, "yet another passphrase", grant))).Code.ShouldBe(AuthCodes.ReauthRequired);
        (await Should.ThrowAsync<ForbiddenException>(() => ChangePasswordAsync(caller, "yet another passphrase", Grant(caller, ReauthPurpose.DeleteAccount))))
            .Code.ShouldBe(AuthCodes.ReauthRequired);
        _db.Hashing.Hashes.ShouldBe(3, "the hash runs before the transaction, with nothing open");
    }

    [Fact]
    public async Task A_password_change_removes_unproven_Google_links_and_names_them_proven_ones_stay()
    {
        var (account, caller) = await SignedInAsync("ali@company.com");
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "personal-gmail", inboxProven: false, "ali.personal@gmail.com");

        var result = await ChangePasswordAsync(caller);

        result.RemovedSignInMethods.ShouldBe([new SignInMethodDto("google", "ali.personal@gmail.com", InboxProven: false)]);
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Audit.Events.Last().Details["google_links_removed"].ShouldBe("1");

        var (proven, provenCaller) = await SignedInAsync("bilal@gmail.com");
        _db.Logins.Add(proven.Id, GoogleLinking.Provider, "bilal-sub", inboxProven: true, "bilal@gmail.com");
        (await ChangePasswordAsync(provenCaller)).RemovedSignInMethods.ShouldBeEmpty();
        _db.Logins.Rows.ShouldHaveSingleItem();
    }

    // POST /v1/me/google.

    [Theory]
    [InlineData("ali@gmail.com", "ali@gmail.com", null, true)]           // the account's own Gmail address
    [InlineData("ali@company.com", "ali@company.com", "company.com", true)] // its own Workspace address
    [InlineData("ali@company.com", "ali@company.com", null, false)]        // same address, no authority
    [InlineData("ali@company.com", "ali.personal@gmail.com", null, false)] // authority, but for another address
    public async Task A_link_while_signed_in_is_proven_only_for_the_accounts_own_address_with_authority(
        string accountEmail, string googleEmail, string? hd, bool proven)
    {
        var (account, caller) = await SignedInAsync(accountEmail);
        _db.Outbox.Messages.Clear();

        await LinkAsync(caller, "sub-1", googleEmail, hd);

        _db.Logins.Rows.ShouldBe([new FakeLogin(account.Id, GoogleLinking.Provider, "sub-1", proven, googleEmail)]);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.GoogleLinked, account.Id)]);
        _db.Audit.Events.Last().Details["inbox_proven"].ShouldBe(proven ? "true" : "false");
        _db.UsedReauth.Used.ShouldHaveSingleItem();
    }

    [Fact]
    public async Task Linking_is_refused_while_the_password_is_unconfirmed_with_the_reset_email()
    {
        var (account, caller) = await SignedInAsync(passwordUnconfirmed: true);
        _db.Outbox.Messages.Clear();

        (await Should.ThrowAsync<ConflictException>(() => LinkAsync(caller, "sub-1", "ali@example.com"))).Code.ShouldBe(AuthCodes.LinkRequiresVerification);

        _db.Logins.Rows.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.GoogleLinkReset, account.Id)]);
        _db.UsedReauth.Used.ShouldBeEmpty();
    }

    [Fact]
    public async Task One_Google_account_per_account_and_one_account_per_Google_account()
    {
        var (account, caller) = await SignedInAsync();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "already", inboxProven: true);
        (await Should.ThrowAsync<ConflictException>(() => LinkAsync(caller, "sub-2", "x@gmail.com"))).Code.ShouldBe(AuthCodes.ProviderConflict);

        var other = _db.AddAccount("bilal@example.com");
        var (_, freshCaller) = await SignedInAsync("chand@example.com");
        _db.Logins.Add(other.Id, GoogleLinking.Provider, "taken-sub", inboxProven: true);
        (await Should.ThrowAsync<ConflictException>(() => LinkAsync(freshCaller, "taken-sub", "x@gmail.com"))).Code.ShouldBe(AuthCodes.ProviderConflict);
        _db.UsedReauth.Used.ShouldBeEmpty();
    }

    // DELETE /v1/me/google.

    [Fact]
    public async Task Unlinking_removes_Google_ends_the_other_sessions_and_tells_the_owner()
    {
        var (account, caller) = await SignedInAsync();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: true);
        var other = await NewSessionAsync(account);
        _db.Outbox.Messages.Clear();

        await UnlinkAsync(caller);

        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows[caller.SessionId].IsActive.ShouldBeTrue();
        _db.Sessions.Rows[other.SessionId].IsActive.ShouldBeFalse("a Google account linked by someone else may have signed in already");
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.GoogleUnlinked, account.Id)]);
        _db.Audit.Events.Last().EventType.ShouldBe(AuditEvents.GoogleUnlinked);
    }

    [Fact]
    public async Task Unlinking_the_only_way_in_is_409_and_without_a_link_nothing_happens()
    {
        var (account, caller) = await SignedInAsync("ali@gmail.com", password: null);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: true);
        (await Should.ThrowAsync<ConflictException>(() => UnlinkAsync(caller))).Code.ShouldBe(AuthCodes.LastSignInMethod);
        _db.Logins.Rows.ShouldHaveSingleItem();

        var (_, plain) = await SignedInAsync("bilal@example.com");
        _db.Outbox.Messages.Clear();
        await UnlinkAsync(plain);
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.UsedReauth.Used.ShouldBeEmpty();
    }

    // The back doors (owner's review of push 2), at the application level; end to end in AccountSettingsFlowTests.

    [Fact]
    public async Task A_Google_account_linked_with_a_stolen_session_and_the_password_is_gone_after_the_owner_changes_the_password()
    {
        var (account, owner) = await SignedInAsync("ali@company.com");
        var thief = await NewSessionAsync(account);
        await LinkAsync(thief, "thief-sub", "thief@gmail.com");

        await ChangePasswordAsync(owner);

        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows[thief.SessionId].IsActive.ShouldBeFalse();

        // The thief's Google account now has no link: at most it starts an empty account of its own.
        var afterwards = await _db.GoogleSignIn().HandleAsync(
            new GoogleSignInCommand(FakeGoogle.Token("thief-sub", "thief@gmail.com"), IdentityFakes.Device(), null), CancellationToken.None);
        afterwards.User.Id.ShouldNotBe(account.Id);
        afterwards.IsNewAccount.ShouldBeTrue();
    }
}
