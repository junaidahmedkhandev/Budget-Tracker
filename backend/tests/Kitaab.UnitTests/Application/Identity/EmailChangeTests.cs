using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>Changing the address, confirming it and reverting it (PLAN §10.2, ADR-0029), with the Google-link rules.</summary>
public sealed class EmailChangeTests
{
    private const string NewAddress = "ali.new@example.com";

    private readonly IdentityFakes _db = new();

    private async Task<(Account Account, Caller Caller)> SignedInAsync(string email = "ali@example.com", string? password = "correct horse 42", bool passwordUnconfirmed = false)
    {
        var account = _db.AddAccount(email, password: password, passwordUnconfirmed: passwordUnconfirmed);
        var pair = await SignIn.StartSessionAsync(
            account, IdentityFakes.Device(Guid.CreateVersion7()), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit,
            _db.Time.GetUtcNow(), CancellationToken.None);
        _db.Outbox.Messages.Clear();
        return (account, new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId));
    }

    private ReauthGrant Grant(Caller caller, ReauthPurpose purpose) =>
        _db.ReauthTokens.Issued[_db.ReauthTokens.Issue(caller.UserId, caller.SessionId, purpose, _db.Time.GetUtcNow()).Token];

    private Task<Done> RequestAsync(Caller caller, string newEmail = NewAddress) =>
        _db.RequestEmailChange().HandleAsync(new RequestEmailChangeCommand(caller, newEmail, Grant(caller, ReauthPurpose.ChangeEmail)), CancellationToken.None);

    private async Task<string> ConfirmTokenAsync(Guid userId) =>
        (await _db.EmailContent().GetEmailChangeLinkAsync(userId, _db.EmailChanges.Requests[userId].Id, CancellationToken.None))!.Token;

    private Task<Done> ConfirmAsync(Guid userId, string token, Caller? signedIn = null) =>
        _db.ConfirmEmailChange().HandleAsync(new ConfirmEmailChangeCommand(userId, token, signedIn), CancellationToken.None);

    private async Task<string> RevertTokenAsync(Guid userId) =>
        (await _db.EmailContent().GetEmailChangedNoticeAsync(userId, _db.EmailChanges.Changes.Single(c => c.UserId == userId).Id, CancellationToken.None))!.RevertToken;

    private async Task ChangeAsync(Caller caller, Caller? signedIn = null)
    {
        await RequestAsync(caller);
        await ConfirmAsync(caller.UserId, await ConfirmTokenAsync(caller.UserId), signedIn);
    }

    // Asking.

    [Fact]
    public async Task A_free_address_gets_a_pending_request_the_confirm_link_and_a_notice_to_the_current_address()
    {
        var (account, caller) = await SignedInAsync();

        await RequestAsync(caller, "Ali.New@Example.com");

        var request = _db.EmailChanges.Requests[account.Id];
        (request.NewEmail, request.NewNormalizedEmail).ShouldBe(("Ali.New@Example.com", EmailAddresses.Normalize(NewAddress)));
        request.ExpiresAt.ShouldBe(_db.Time.GetUtcNow() + TimeSpan.FromHours(24));
        _db.Outbox.Messages.ShouldBe(
        [
            new EmailMessage(EmailMessageType.EmailChangeVerify, account.Id, EmailChangeId: request.Id),
            new EmailMessage(EmailMessageType.EmailChangeRequested, account.Id, EmailChangeId: request.Id),
        ]);
        _db.UsedReauth.Used.ShouldHaveSingleItem();
        _db.EmailLimiter.Acquired.ShouldHaveSingleItem("3 an hour per new address");
        _db.Accounts.Rows[account.Id].Email.ShouldBe("ali@example.com", "nothing changes until the new address confirms");
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task A_taken_address_gets_a_request_like_any_other_no_confirm_link_and_only_an_active_owner_is_told(bool holderDeactivated)
    {
        var holder = _db.AddAccount(NewAddress, deactivatedAt: holderDeactivated ? IdentityFakes.Start : null);
        var (account, caller) = await SignedInAsync();

        await RequestAsync(caller);

        // The caller's side is the same either way (the request, the notice naming the typed address, the audit).
        // A deactivated holder isn't told: its row isn't locked here, so the outbox row could outlive its purge
        // (owner's review of 2B2 push 3), and the dispatcher wouldn't send it to a deactivated account anyway.
        var request = _db.EmailChanges.Requests[account.Id];
        request.NewEmail.ShouldBe(NewAddress);
        var callerSide = new EmailMessage(EmailMessageType.EmailChangeRequested, account.Id, EmailChangeId: request.Id);
        _db.Outbox.Messages.ShouldBe(
            holderDeactivated ? [callerSide] : [new EmailMessage(EmailMessageType.EmailChangeAddressTaken, holder.Id), callerSide]);
        _db.Audit.Events.Single(e => e.EventType == AuditEvents.EmailChangeRequested).Details["address_taken"].ShouldBe("true");
        _db.UsedReauth.Used.ShouldHaveSingleItem("spent either way, so the answer looks the same");
    }

    [Fact]
    public async Task Free_and_taken_addresses_look_the_same_to_the_caller_and_both_replace_the_older_request()
    {
        // Owner's review of push 4, finding 2: the caller controls F, asks for F, then for T. F's link must die
        // whether T is free or taken, and the notice must name what was typed in both cases.
        foreach (var takenSecond in new[] { false, true })
        {
            var db = new IdentityFakes();
            var account = db.AddAccount($"ali{takenSecond}@example.com");
            var pair = await SignIn.StartSessionAsync(
                account, IdentityFakes.Device(), db.Sessions, db.RefreshTokens, db.AccessTokens, db.Outbox, db.Audit, db.Time.GetUtcNow(), CancellationToken.None);
            var caller = new Caller(account.Id, db.RefreshTokens.RowFor(pair.RefreshToken).SessionId);
            if (takenSecond)
            {
                db.AddAccount("t@example.com");
            }

            ReauthGrant NewGrant() =>
                db.ReauthTokens.Issued[db.ReauthTokens.Issue(caller.UserId, caller.SessionId, ReauthPurpose.ChangeEmail, db.Time.GetUtcNow()).Token];

            await db.RequestEmailChange().HandleAsync(new RequestEmailChangeCommand(caller, "f@example.com", NewGrant()), CancellationToken.None);
            var firstLink = (await db.EmailContent().GetEmailChangeLinkAsync(account.Id, db.EmailChanges.Requests[account.Id].Id, CancellationToken.None))!.Token;
            db.Outbox.Messages.Clear();

            await db.RequestEmailChange().HandleAsync(new RequestEmailChangeCommand(caller, "T@Example.com", NewGrant()), CancellationToken.None);

            var second = db.EmailChanges.Requests[account.Id];
            second.NewEmail.ShouldBe("T@Example.com");
            (await db.EmailContent().GetPendingAddressAsync(account.Id, second.Id, CancellationToken.None)).ShouldBe("T@Example.com", "the notice names what was typed");
            db.Outbox.Messages.Last().ShouldBe(new EmailMessage(EmailMessageType.EmailChangeRequested, account.Id, EmailChangeId: second.Id));
            (await Should.ThrowAsync<DomainRuleException>(() =>
                    db.ConfirmEmailChange().HandleAsync(new ConfirmEmailChangeCommand(account.Id, firstLink), CancellationToken.None)))
                .Code.ShouldBe(IdentityErrorCodes.TokenInvalid, $"taken second: {takenSecond}");
            db.Outbox.Messages.Any(m => m.Type == EmailMessageType.EmailChangeVerify).ShouldBe(!takenSecond, "a taken address never gets a confirm link");
        }
    }

    // The old address is reserved for the account's revert while its change record lasts (owner's review of push 4, finding 1).

    private async Task<Account> ChangedAwayFromAsync(string oldAddress)
    {
        var (account, caller) = await SignedInAsync(oldAddress);
        await ChangeAsync(caller);
        _db.Outbox.Messages.Clear();
        return account;
    }

    [Fact]
    public async Task Registering_a_reserved_address_creates_nothing_and_sends_nothing_with_the_usual_202()
    {
        var account = await ChangedAwayFromAsync("ali@example.com");
        var hashes = _db.Hashing.Hashes;

        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", "an attacker's password 1", "en"), CancellationToken.None);

        _db.Accounts.Rows.Values.ShouldNotContain(a => a.NormalizedEmail == EmailAddresses.Normalize("ali@example.com"));
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Hashing.Hashes.ShouldBe(hashes + 1, "the password is hashed as for any address");
        _db.AddressLocks.Locked.ShouldContain(EmailAddresses.Normalize("ali@example.com"));

        // The revert still works.
        await _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, await RevertTokenAsync(account.Id)), CancellationToken.None);
        _db.Accounts.Rows[account.Id].Email.ShouldBe("ali@example.com");
    }

    [Fact]
    public async Task The_reservation_ends_when_the_change_record_expires()
    {
        await ChangedAwayFromAsync("ali@example.com");
        _db.Time.Advance(TimeSpan.FromDays(7));

        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", "a later owner's password", "en"), CancellationToken.None);

        _db.Accounts.Rows.Values.ShouldContain(a => a.NormalizedEmail == EmailAddresses.Normalize("ali@example.com"));
    }

    [Fact]
    public async Task A_Google_sign_up_with_a_reserved_address_is_refused_whatever_Googles_authority()
    {
        await ChangedAwayFromAsync("ali@gmail.com");

        (await Should.ThrowAsync<ConflictException>(() =>
                _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand(FakeGoogle.Token("someone", "ali@gmail.com"), IdentityFakes.Device(), null), CancellationToken.None)))
            .Code.ShouldBe(AuthCodes.LinkRequiresSignIn);
        _db.Accounts.Rows.Values.ShouldNotContain(a => a.NormalizedEmail == EmailAddresses.Normalize("ali@gmail.com"));
    }

    [Fact]
    public async Task A_linked_sub_still_signs_in_even_with_a_reserved_address()
    {
        var account = await ChangedAwayFromAsync("ali@gmail.com");
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "own-sub", inboxProven: false, "ali@gmail.com");

        (await _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand(FakeGoogle.Token("own-sub", "ali@gmail.com"), IdentityFakes.Device(), null), CancellationToken.None))
            .User.Id.ShouldBe(account.Id);
    }

    [Fact]
    public async Task Another_accounts_change_to_a_reserved_address_is_taken_and_nobody_is_told()
    {
        await ChangedAwayFromAsync("ali@example.com");
        var (other, otherCaller) = await SignedInAsync("bilal@example.com");

        await RequestAsync(otherCaller, "ali@example.com");

        _db.EmailChanges.Requests.ShouldContainKey(other.Id);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.EmailChangeRequested, other.Id, EmailChangeId: _db.EmailChanges.Requests[other.Id].Id)]);
    }

    [Fact]
    public async Task A_confirm_to_an_address_reserved_after_the_request_is_409()
    {
        var (other, otherCaller) = await SignedInAsync("bilal@example.com");
        await RequestAsync(otherCaller, "ali@example.com");
        var token = await ConfirmTokenAsync(other.Id);

        // Meanwhile ali@example.com is registered, then changed away from: it's reserved now.
        await ChangedAwayFromAsync("ali@example.com");

        (await Should.ThrowAsync<ConflictException>(() => ConfirmAsync(other.Id, token))).Code.ShouldBe(AuthCodes.EmailAddressTaken);
    }

    [Fact]
    public async Task The_account_may_change_back_to_its_own_reserved_address()
    {
        var account = await ChangedAwayFromAsync("ali@example.com");
        var caller = new Caller(account.Id, _db.Sessions.Rows.Values.Single(s => s.UserId == account.Id && s.IsActive).Id);

        await RequestAsync(caller, "ali@example.com");
        await ConfirmAsync(account.Id, await ConfirmTokenAsync(account.Id));

        _db.Accounts.Rows[account.Id].Email.ShouldBe("ali@example.com");
    }

    [Fact]
    public async Task The_current_address_is_refused_before_anything_is_spent_or_counted()
    {
        var (_, caller) = await SignedInAsync();

        (await Should.ThrowAsync<DomainRuleException>(() => RequestAsync(caller, "ALI@example.com"))).Code.ShouldBe(IdentityErrorCodes.EmailUnchanged);

        _db.UsedReauth.Used.ShouldBeEmpty();
        _db.EmailLimiter.Acquired.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_newer_request_replaces_the_older_and_the_older_link_is_never_sent_or_accepted()
    {
        var (account, caller) = await SignedInAsync();
        await RequestAsync(caller, "first@example.com");
        var first = _db.EmailChanges.Requests[account.Id];
        var firstToken = await ConfirmTokenAsync(account.Id);

        await RequestAsync(caller, "second@example.com");

        (await _db.EmailContent().GetEmailChangeLinkAsync(account.Id, first.Id, CancellationToken.None)).ShouldBeNull("the older email is skipped");
        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, firstToken))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
        await ConfirmAsync(account.Id, await ConfirmTokenAsync(account.Id));
        _db.Accounts.Rows[account.Id].Email.ShouldBe("second@example.com");
    }

    // Confirming.

    [Fact]
    public async Task Confirming_moves_the_account_records_the_change_and_tells_the_old_address()
    {
        var (account, caller) = await SignedInAsync();
        var other = (await SignedInAsync("someone@example.com")).Caller;

        await ChangeAsync(caller);

        var after = _db.Accounts.Rows[account.Id];
        (after.Email, after.NormalizedEmail, after.EmailConfirmed).ShouldBe((NewAddress, EmailAddresses.Normalize(NewAddress), true));
        after.SecurityStamp.ShouldNotBe(account.SecurityStamp);
        _db.EmailChanges.Requests.ShouldBeEmpty();
        var change = _db.EmailChanges.Changes.ShouldHaveSingleItem();
        (change.OldEmail, change.ExpiresAt).ShouldBe(("ali@example.com", _db.Time.GetUtcNow() + TimeSpan.FromDays(7)));
        _db.Outbox.Messages.Last().ShouldBe(new EmailMessage(EmailMessageType.EmailChanged, account.Id, EmailChangeId: change.Id));
        _db.Sessions.Rows[caller.SessionId].IsActive.ShouldBeTrue("confirming ends no session");
        _db.Sessions.Rows[other.SessionId].IsActive.ShouldBeTrue();
    }

    [Fact]
    public async Task A_confirm_signed_in_to_the_same_account_confirms_the_password_but_proves_no_Google_link()
    {
        var (account, caller) = await SignedInAsync("ali@gmail.com", passwordUnconfirmed: true);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: true, "ali@gmail.com");

        await ChangeAsync(caller, signedIn: caller);

        _db.Accounts.Rows[account.Id].PasswordUnconfirmed.ShouldBeFalse();
        _db.Logins.Rows.ShouldHaveSingleItem().InboxProven.ShouldBeFalse("the session may have come from the password");
        _db.Audit.Events.Last().Details["password_confirmed"].ShouldBe("true");
    }

    [Fact]
    public async Task A_confirm_from_the_website_or_another_account_leaves_the_password_unconfirmed()
    {
        var (account, caller) = await SignedInAsync(passwordUnconfirmed: true);

        await ChangeAsync(caller, signedIn: new Caller(Guid.CreateVersion7(), Guid.CreateVersion7()));

        _db.Accounts.Rows[account.Id].PasswordUnconfirmed.ShouldBeTrue();
    }

    [Fact]
    public async Task Confirming_removes_unproven_links_and_unproves_the_rest_because_the_proof_was_for_the_old_address()
    {
        var (account, caller) = await SignedInAsync("ali@gmail.com");
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "proven-sub", inboxProven: true, "ali@gmail.com");
        _db.Logins.Add(account.Id, "Other", "unproven-key", inboxProven: false);

        await ChangeAsync(caller);

        _db.Logins.Rows.ShouldBe([new FakeLogin(account.Id, GoogleLinking.Provider, "proven-sub", false, "ali@gmail.com")]);
        _db.Audit.Events.Last().Details["google_links_removed"].ShouldBe("1");
        _db.Audit.Events.Last().Details["google_links_unproven"].ShouldBe("1");
    }

    [Fact]
    public async Task After_a_change_the_old_Google_link_goes_at_the_next_reset_or_password_change()
    {
        // The owner's review of push 3: someone who knows the password moves the account to their address and
        // resets the password there; the old owner's Google link must not survive.
        var (resetAccount, resetCaller) = await SignedInAsync("ali@gmail.com");
        _db.Logins.Add(resetAccount.Id, GoogleLinking.Provider, "ali-sub", inboxProven: true, "ali@gmail.com");
        await ChangeAsync(resetCaller);
        await _db.ResetPassword().HandleAsync(
            new ResetPasswordCommand(resetAccount.Id, (await _db.EmailContent().CreateLinkTokenAsync(EmailLinkKind.ResetPassword, resetAccount.Id, CancellationToken.None))!,
                "the new owner's password 1"),
            CancellationToken.None);
        _db.Logins.Rows.ShouldNotContain(l => l.UserId == resetAccount.Id);

        var (changedAccount, changedCaller) = await SignedInAsync("bilal@gmail.com");
        _db.Logins.Add(changedAccount.Id, GoogleLinking.Provider, "bilal-sub", inboxProven: true, "bilal@gmail.com");
        await _db.RequestEmailChange().HandleAsync(
            new RequestEmailChangeCommand(changedCaller, "bilal.new@example.com", Grant(changedCaller, ReauthPurpose.ChangeEmail)), CancellationToken.None);
        await ConfirmAsync(changedAccount.Id, await ConfirmTokenAsync(changedAccount.Id));
        var result = await _db.ChangePassword().HandleAsync(
            new ChangePasswordCommand(changedCaller, "a brand new passphrase", Grant(changedCaller, ReauthPurpose.ChangePassword)), CancellationToken.None);
        result.RemovedSignInMethods.ShouldBe([new SignInMethodDto("google", "bilal@gmail.com", InboxProven: false)]);
    }

    [Fact]
    public async Task An_address_taken_before_the_confirm_is_409_and_the_request_goes()
    {
        var (account, caller) = await SignedInAsync();
        await RequestAsync(caller);
        var token = await ConfirmTokenAsync(account.Id);
        _db.AddAccount(NewAddress);

        (await Should.ThrowAsync<ConflictException>(() => ConfirmAsync(account.Id, token))).Code.ShouldBe(AuthCodes.EmailAddressTaken);

        _db.EmailChanges.Requests.ShouldBeEmpty();
        _db.Accounts.Rows[account.Id].Email.ShouldBe("ali@example.com");
    }

    [Fact]
    public async Task Bad_expired_and_foreign_confirm_links_are_token_invalid()
    {
        var (account, caller) = await SignedInAsync();
        await RequestAsync(caller);
        var token = await ConfirmTokenAsync(account.Id);

        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, "nonsense"))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(Guid.CreateVersion7(), token))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
        var verifyLink = (await _db.EmailContent().CreateLinkTokenAsync(EmailLinkKind.VerifyEmail, account.Id, CancellationToken.None))!;
        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, verifyLink))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid, "another kind");

        _db.Time.Advance(TimeSpan.FromHours(24));
        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, token))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid, "expired");
    }

    // The lock order (IAddressLocks): the addresses are read without a lock, locked, then the row; a change
    // made while the confirm or revert waited makes the link invalid. (The fakes fail any handler that takes
    // an address lock after the row lock. The simulated concurrent write is undone with the refused transaction, so
    // these tests check that nothing was committed.)

    [Fact]
    public async Task A_confirm_whose_account_moved_while_it_waited_for_the_address_locks_is_token_invalid()
    {
        var (account, caller) = await SignedInAsync();
        await RequestAsync(caller);
        var token = await ConfirmTokenAsync(account.Id);
        var commits = _db.Commits;
        var moved = EmailAddresses.Normalize("ali.elsewhere@example.com");
        _db.AddressLocks.WhileWaiting = () =>
            _db.Accounts.Rows[account.Id] = _db.Accounts.Rows[account.Id] with { Email = "ali.elsewhere@example.com", NormalizedEmail = moved };

        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, token))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);

        _db.Commits.ShouldBe(commits, "the locks held were for the old address, so nothing is written");
    }

    [Fact]
    public async Task A_confirm_whose_request_was_replaced_while_it_waited_is_token_invalid()
    {
        var (account, caller) = await SignedInAsync();
        await RequestAsync(caller);
        var token = await ConfirmTokenAsync(account.Id);
        var commits = _db.Commits;
        _db.AddressLocks.WhileWaiting = () =>
            _db.EmailChanges.Requests[account.Id] = _db.EmailChanges.Requests[account.Id] with { Id = Guid.CreateVersion7() };

        (await Should.ThrowAsync<DomainRuleException>(() => ConfirmAsync(account.Id, token))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);

        _db.Commits.ShouldBe(commits, "the newer request has its own link");
    }

    [Fact]
    public async Task A_revert_whose_record_went_while_it_waited_for_the_address_locks_is_token_invalid()
    {
        var (account, caller) = await SignedInAsync();
        await ChangeAsync(caller);
        var revert = await RevertTokenAsync(account.Id);
        var commits = _db.Commits;
        _db.AddressLocks.WhileWaiting = () => _db.EmailChanges.Changes.Clear();

        (await Should.ThrowAsync<DomainRuleException>(() =>
            _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);

        _db.Commits.ShouldBe(commits, "a concurrent revert already used the record");
    }

    [Fact]
    public async Task A_revert_whose_account_moved_while_it_waited_for_the_address_locks_is_token_invalid()
    {
        var (account, caller) = await SignedInAsync();
        await ChangeAsync(caller);
        var revert = await RevertTokenAsync(account.Id);
        var commits = _db.Commits;
        var moved = EmailAddresses.Normalize("ali.elsewhere@example.com");
        _db.AddressLocks.WhileWaiting = () =>
            _db.Accounts.Rows[account.Id] = _db.Accounts.Rows[account.Id] with { Email = "ali.elsewhere@example.com", NormalizedEmail = moved };

        (await Should.ThrowAsync<DomainRuleException>(() =>
            _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);

        _db.Commits.ShouldBe(commits, "the locks held were for the old current address, so nothing is written");
    }

    // Reverting (ADR-0029).

    [Fact]
    public async Task Reverting_restores_the_old_address_and_leaves_only_the_reset_link_as_a_way_in()
    {
        var (account, caller) = await SignedInAsync();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "someones-google", inboxProven: false, "x@gmail.com");
        await ChangeAsync(caller);
        var revert = await RevertTokenAsync(account.Id);

        // Whoever changed it also changes the password, rotating the stamp: the revert link still works.
        await _db.ChangePassword().HandleAsync(new ChangePasswordCommand(caller, "the intruder's password", Grant(caller, ReauthPurpose.ChangePassword)), CancellationToken.None);
        _db.Outbox.Messages.Clear();

        await _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None);

        var after = _db.Accounts.Rows[account.Id];
        (after.Email, after.EmailConfirmed, after.PasswordHash, after.PasswordUnconfirmed).ShouldBe(("ali@example.com", true, null, false));
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows[caller.SessionId].EndReason.ShouldBe(SessionEndReason.EmailReverted);
        _db.EmailChanges.Changes.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordResetLink, account.Id)]);
        _db.Audit.Events.Last().EventType.ShouldBe(AuditEvents.EmailReverted);

        (await Should.ThrowAsync<DomainRuleException>(() =>
            _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid, "once only");
    }

    [Fact]
    public async Task A_revert_link_lasts_seven_days_and_needs_the_old_address_free()
    {
        var (account, caller) = await SignedInAsync();
        await ChangeAsync(caller);
        var revert = await RevertTokenAsync(account.Id);

        _db.AddAccount("ali@example.com");
        (await Should.ThrowAsync<ConflictException>(() =>
            _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None))).Code.ShouldBe(AuthCodes.EmailAddressTaken);

        _db.Time.Advance(TimeSpan.FromDays(7));
        (await Should.ThrowAsync<DomainRuleException>(() =>
            _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(account.Id, revert), CancellationToken.None))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
    }

    // The signed-in verify proves links only for an account without a password (owner's review of push 3).

    [Fact]
    public async Task A_signed_in_verify_doesnt_prove_links_of_an_account_with_a_password()
    {
        var account = _db.AddAccount(confirmed: false);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: false);
        var caller = (await SignedInAsync("someone@example.com")).Caller with { UserId = account.Id };
        var token = (await _db.EmailContent().CreateLinkTokenAsync(EmailLinkKind.VerifyEmail, account.Id, CancellationToken.None))!;

        await _db.VerifyEmail().HandleAsync(new VerifyEmailCommand(account.Id, token, caller), CancellationToken.None);

        _db.Accounts.Rows[account.Id].EmailConfirmed.ShouldBeTrue();
        _db.Logins.Rows.Single(l => l.UserId == account.Id).InboxProven.ShouldBeFalse();
    }
}
