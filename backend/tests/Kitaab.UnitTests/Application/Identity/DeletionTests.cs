using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// Deleting an account, "Keep my account", and the email-change revert cancelling a deletion (F37, ADR-0029, the
/// 2B2 plan): the handlers on the in-memory fakes. The same flows run end to end in the integration tests.
/// </summary>
public sealed class DeletionTests
{
    private const string Password = "correct horse 42";
    private const string NewPassword = "a brand new passphrase";

    private readonly IdentityFakes _db = new();

    private async Task<(Account Account, Caller Caller, TokenPair Pair)> SignedInAsync(string email = "ali@example.com", bool confirmed = true)
    {
        var account = _db.AddAccount(email, confirmed: confirmed);
        var pair = await SignIn.StartSessionAsync(
            account, IdentityFakes.Device(Guid.CreateVersion7()), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit,
            _db.Time.GetUtcNow(), CancellationToken.None);
        _db.Outbox.Messages.Clear();
        _db.Audit.Events.Clear();
        return (account, new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId), pair);
    }

    private ReauthGrant Grant(Caller caller, ReauthPurpose purpose = ReauthPurpose.DeleteAccount) =>
        _db.ReauthTokens.Issued[_db.ReauthTokens.Issue(caller.UserId, caller.SessionId, purpose, _db.Time.GetUtcNow()).Token];

    private Task<Done> DeleteAsync(Caller caller, ReauthGrant? grant = null) =>
        _db.DeleteAccount().HandleAsync(new DeleteAccountCommand(caller, grant ?? Grant(caller)), CancellationToken.None);

    private Task<Done> RestoreAsync(Guid userId, string token, string password = NewPassword) =>
        _db.RestoreAccount().HandleAsync(new RestoreAccountCommand(userId, token, password), CancellationToken.None);

    private async Task<string> RestoreTokenAsync(Guid userId) =>
        (await _db.EmailContent().GetDeletionNoticeAsync(userId, null, CancellationToken.None)).ShouldNotBeNull().RestoreToken;

    private static async Task ShouldBeTokenInvalidAsync(Func<Task> act, string? because = null)
    {
        var error = await Should.ThrowAsync<DomainRuleException>(act);
        error.Code.ShouldBe(IdentityErrorCodes.TokenInvalid, because);
        error.Field.ShouldBe("token");
    }

    // Deleting.

    [Fact]
    public async Task Deleting_deactivates_now_purges_in_30_days_ends_every_session_and_emails_the_restore_link()
    {
        var (account, caller, pair) = await SignedInAsync();
        var other = await SignIn.StartSessionAsync(
            account, IdentityFakes.Device(Guid.CreateVersion7()), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit,
            _db.Time.GetUtcNow(), CancellationToken.None);
        _db.Outbox.Messages.Clear();
        _db.Audit.Events.Clear();
        _db.EmailChanges.Requests[account.Id] = new EmailChangeRequest(
            Guid.CreateVersion7(), account.Id, "new@example.com", "NEW@EXAMPLE.COM", IdentityFakes.Start, IdentityFakes.Start.AddHours(24));
        var change = new EmailChangeRecord(
            Guid.CreateVersion7(), account.Id, "old@example.com", "OLD@EXAMPLE.COM", SecurityStamps.Create(), IdentityFakes.Start, IdentityFakes.Start.AddDays(7));
        _db.EmailChanges.AddChange(change);

        await DeleteAsync(caller);

        var after = _db.Accounts.Rows[account.Id];
        after.DeactivatedAt.ShouldBe(IdentityFakes.Start);
        after.PurgeAfter.ShouldBe(IdentityFakes.Start.AddDays(30));
        after.SecurityStamp.ShouldNotBe(account.SecurityStamp, "every outstanding link dies");
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.EndReason == SessionEndReason.AccountDeactivated);
        _db.RefreshTokens.RowFor(pair.RefreshToken).RevokedAt.ShouldNotBeNull();
        _db.RefreshTokens.RowFor(other.RefreshToken).RevokedAt.ShouldNotBeNull();
        _db.EmailChanges.Requests.ShouldNotContainKey(account.Id);
        _db.EmailChanges.Changes.ShouldBe([change], "kept: they reserve the old address, and their revert cancels the deletion");
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.AccountDeletionScheduled, account.Id, SessionId: caller.SessionId)]);
        _db.Audit.Events.ShouldHaveSingleItem().ShouldSatisfyAllConditions(
            e => e.EventType.ShouldBe(AuditEvents.AccountDeletionRequested),
            e => e.ActorId.ShouldBe(account.Id),
            e => e.Details["sessions_ended"].ShouldBe("2"));
        _db.UsedReauth.Used.ShouldHaveSingleItem();
    }

    [Fact]
    public async Task An_unverified_account_can_be_deleted()
    {
        var (account, caller, _) = await SignedInAsync(confirmed: false);

        await DeleteAsync(caller);

        _db.Accounts.Rows[account.Id].DeactivatedAt.ShouldNotBeNull();
    }

    [Fact]
    public async Task Another_purposes_reauthToken_is_refused_and_nothing_changes()
    {
        var (account, caller, _) = await SignedInAsync();

        (await Should.ThrowAsync<ForbiddenException>(() => DeleteAsync(caller, Grant(caller, ReauthPurpose.ChangePassword))))
            .Message.ShouldBe(AuthCodes.ReauthRequired);

        _db.Accounts.Rows[account.Id].ShouldBe(account);
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.IsActive);
    }

    // The deletion email.

    [Fact]
    public async Task The_deletion_notice_has_a_restore_token_that_expires_exactly_at_purge_after_and_the_deleting_device()
    {
        var (account, caller, _) = await SignedInAsync();
        await DeleteAsync(caller);

        var notice = (await _db.EmailContent().GetDeletionNoticeAsync(account.Id, caller.SessionId, CancellationToken.None)).ShouldNotBeNull();

        notice.PurgeAfter.ShouldBe(IdentityFakes.Start.AddDays(30));
        notice.DeletedFrom.ShouldBe(new SignInDevice("Redmi Note 11", "android", IdentityFakes.Start));
        var payload = _db.LinkTokens.Read(EmailLinkKind.RestoreAccount, notice.RestoreToken).ShouldNotBeNull();
        payload.ExpiresAt.ShouldBe(notice.PurgeAfter);
        (await _db.EmailContent().GetDeletionNoticeAsync(account.Id, null, CancellationToken.None)).ShouldNotBeNull().DeletedFrom
            .ShouldBeNull("a resend from register or forgot has no session");
    }

    [Fact]
    public async Task There_is_no_deletion_notice_for_an_active_account_or_once_purge_after_has_come()
    {
        var (account, caller, _) = await SignedInAsync();
        (await _db.EmailContent().GetDeletionNoticeAsync(account.Id, caller.SessionId, CancellationToken.None)).ShouldBeNull();

        await DeleteAsync(caller);
        _db.Time.Advance(TimeSpan.FromDays(30));

        (await _db.EmailContent().GetDeletionNoticeAsync(account.Id, caller.SessionId, CancellationToken.None)).ShouldBeNull();
    }

    [Fact]
    public async Task Only_email_changed_and_the_deletion_email_reach_a_deactivated_account()
    {
        var (account, caller, _) = await SignedInAsync();
        var content = _db.EmailContent();
        (await content.GetRecipientAsync(account.Id, EmailMessageType.AccountDeletionScheduled, CancellationToken.None))
            .ShouldBeNull("no 'will be deleted' email for an active account (restored before the dispatch)");

        await DeleteAsync(caller);

        foreach (var type in Enum.GetValues<EmailMessageType>())
        {
            var recipient = await content.GetRecipientAsync(account.Id, type, CancellationToken.None);
            if (type is EmailMessageType.EmailChanged or EmailMessageType.AccountDeletionScheduled)
            {
                recipient.ShouldBe(new EmailRecipient("ali@example.com", "en"), type.ToString());
            }
            else
            {
                recipient.ShouldBeNull(type.ToString());
            }
        }

        _db.Time.Advance(TimeSpan.FromDays(30));
        (await content.GetRecipientAsync(account.Id, EmailMessageType.AccountDeletionScheduled, CancellationToken.None)).ShouldBeNull("past purge_after");
        (await content.GetRecipientAsync(account.Id, EmailMessageType.EmailChanged, CancellationToken.None)).ShouldNotBeNull();
    }

    [Fact]
    public async Task The_restore_link_never_comes_from_the_ordinary_link_path()
    {
        var (account, caller, _) = await SignedInAsync();

        await Should.ThrowAsync<ArgumentOutOfRangeException>(() => _db.EmailContent().CreateLinkTokenAsync(EmailLinkKind.RestoreAccount, account.Id, CancellationToken.None));

        await DeleteAsync(caller);
        foreach (var kind in new[] { EmailLinkKind.VerifyEmail, EmailLinkKind.ResetPassword, EmailLinkKind.ChangeEmail })
        {
            (await _db.EmailContent().CreateLinkTokenAsync(kind, account.Id, CancellationToken.None)).ShouldBeNull(kind.ToString());
        }
    }

    // Restoring.

    [Fact]
    public async Task Keep_my_account_restores_it_with_a_new_password_and_removes_only_the_unproven_Google_links()
    {
        var (account, caller, _) = await SignedInAsync(confirmed: false);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "proven-sub", inboxProven: true, "ali@gmail.com");
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "unproven-sub", inboxProven: false, "someone@gmail.com");
        var change = new EmailChangeRecord(
            Guid.CreateVersion7(), account.Id, "old@example.com", "OLD@EXAMPLE.COM", SecurityStamps.Create(), IdentityFakes.Start, IdentityFakes.Start.AddDays(7));
        _db.EmailChanges.AddChange(change);
        _db.Throttle.Save(_db.EmailHasher.Hash(account.NormalizedEmail), new LoginThrottleState(9, IdentityFakes.Start));
        await DeleteAsync(caller);
        var token = await RestoreTokenAsync(account.Id);
        _db.Outbox.Messages.Clear();
        _db.Audit.Events.Clear();
        _db.Time.Advance(TimeSpan.FromDays(29));

        await RestoreAsync(account.Id, token);

        var after = _db.Accounts.Rows[account.Id];
        after.DeactivatedAt.ShouldBeNull();
        after.PurgeAfter.ShouldBeNull();
        after.PasswordHash.ShouldBe(FakeHashing.HashOf(NewPassword));
        after.EmailConfirmed.ShouldBeTrue("the emailed link proved the inbox");
        after.PasswordUnconfirmed.ShouldBeFalse();
        _db.Logins.Rows.ShouldHaveSingleItem().Key.ShouldBe("proven-sub");
        _db.Throttle.For("ali@example.com").ShouldBeNull();
        _db.EmailChanges.Changes.ShouldBe([change], "kept, so the old address's revert still wins");
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.AccountRestored, account.Id)]);
        _db.Audit.Events.ShouldHaveSingleItem().ShouldSatisfyAllConditions(
            e => e.EventType.ShouldBe(AuditEvents.AccountRestored),
            e => e.Details["google_links_removed"].ShouldBe("1"));
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, token), "used");
    }

    [Fact]
    public async Task A_bad_link_is_token_invalid_whatever_the_password_and_costs_no_HIBP_call_and_no_hash()
    {
        var (account, caller, _) = await SignedInAsync();
        await DeleteAsync(caller);
        var hashes = _db.Hashing.Hashes;

        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, "nonsense", "short"));
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, "nonsense"));

        _db.Breached.Checks.ShouldBe(0);
        _db.Hashing.Hashes.ShouldBe(hashes);
    }

    [Fact]
    public async Task With_a_good_link_a_weak_or_breached_password_is_refused_and_the_link_stays_usable()
    {
        var (account, caller, _) = await SignedInAsync();
        await DeleteAsync(caller);
        var token = await RestoreTokenAsync(account.Id);
        _db.Breached.Breached.Add("a breached passphrase");

        (await Should.ThrowAsync<DomainRuleException>(() => RestoreAsync(account.Id, token, "short"))).Field.ShouldBe("newPassword");
        (await Should.ThrowAsync<DomainRuleException>(() => RestoreAsync(account.Id, token, "a breached passphrase")))
            .Code.ShouldBe(IdentityErrorCodes.PasswordBreached);

        await RestoreAsync(account.Id, token);
        _db.Accounts.Rows[account.Id].DeactivatedAt.ShouldBeNull();
    }

    [Fact]
    public async Task Every_wrong_restore_link_gets_the_one_token_invalid()
    {
        var (account, caller, _) = await SignedInAsync();
        var (other, otherCaller, _) = await SignedInAsync("sara@example.com");
        await DeleteAsync(caller);
        await DeleteAsync(otherCaller);
        var token = await RestoreTokenAsync(account.Id);
        var othersToken = await RestoreTokenAsync(other.Id);
        var resetToken = _db.LinkTokens.Create(
            EmailLinkKind.ResetPassword, account.Id, EmailLinkBinding.Of(_db.Accounts.Rows[account.Id].SecurityStamp, account.NormalizedEmail),
            _db.Time.GetUtcNow().AddHours(1));

        var secondEmail = await RestoreTokenAsync(account.Id);

        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, string.Empty), "empty");
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, "link-tampered"), "unknown");
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, resetToken), "another kind");
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, othersToken), "another user's");
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(Guid.CreateVersion7(), token), "another user ID");

        // Restored with one email's link: the other email's link (same deletion) now meets an active account.
        await RestoreAsync(account.Id, token);
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, secondEmail), "an active account");

        // Deleted again: the first deletion's links stay dead (the new stamp).
        await DeleteAsync(await SignedInAgainAsync(account));
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, token), "an older deletion's link");

        // Purged.
        _db.Accounts.Rows.Remove(other.Id);
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(other.Id, othersToken), "purged");
    }

    private async Task<Caller> SignedInAgainAsync(Account account)
    {
        var pair = await SignIn.StartSessionAsync(
            _db.Accounts.Rows[account.Id], IdentityFakes.Device(Guid.CreateVersion7()), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit,
            _db.Time.GetUtcNow(), CancellationToken.None);
        return new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId);
    }

    [Fact]
    public async Task The_restore_works_one_tick_before_purge_after_and_is_refused_from_it_whether_or_not_the_purge_ran()
    {
        var (account, caller, _) = await SignedInAsync();
        var (late, lateCaller, _) = await SignedInAsync("sara@example.com");
        await DeleteAsync(caller);
        await DeleteAsync(lateCaller);
        var token = await RestoreTokenAsync(account.Id);
        var lateToken = await RestoreTokenAsync(late.Id);

        _db.Time.Advance(TimeSpan.FromDays(30) - TimeSpan.FromTicks(1));
        await RestoreAsync(account.Id, token);

        _db.Time.Advance(TimeSpan.FromTicks(1));
        await ShouldBeTokenInvalidAsync(() => RestoreAsync(late.Id, lateToken), "at purge_after, with the account still there");
        _db.Accounts.Rows[late.Id].DeactivatedAt.ShouldNotBeNull();
    }

    [Fact]
    public async Task The_purge_time_is_checked_again_with_the_row_locked()
    {
        var (account, caller, _) = await SignedInAsync();
        await DeleteAsync(caller);
        var token = await RestoreTokenAsync(account.Id);
        _db.Time.Advance(TimeSpan.FromDays(30) - TimeSpan.FromSeconds(1));

        // The hash takes time; the clock reaches purge_after before the transaction locks the row.
        _db.Hashing.OnHash = () => _db.Time.Advance(TimeSpan.FromSeconds(1));

        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, token));
        _db.Accounts.Rows[account.Id].DeactivatedAt.ShouldNotBeNull();
    }

    // The revert cancelling a deletion (2B2 item 1).

    private async Task<(Account Account, Caller Owner, string RevertToken)> ChangedByAnAttackerAsync()
    {
        var (account, caller, _) = await SignedInAsync();
        await _db.RequestEmailChange().HandleAsync(
            new RequestEmailChangeCommand(caller, "attacker@example.com", Grant(caller, ReauthPurpose.ChangeEmail)), CancellationToken.None);
        var confirm = (await _db.EmailContent().GetEmailChangeLinkAsync(account.Id, _db.EmailChanges.Requests[account.Id].Id, CancellationToken.None))!.Token;
        await _db.ConfirmEmailChange().HandleAsync(new ConfirmEmailChangeCommand(account.Id, confirm), CancellationToken.None);
        var revert = (await _db.EmailContent().GetEmailChangedNoticeAsync(account.Id, _db.EmailChanges.Changes.Single().Id, CancellationToken.None))!.RevertToken;
        return (_db.Accounts.Rows[account.Id], caller, revert);
    }

    private Task<Done> RevertAsync(Guid userId, string token) =>
        _db.RevertEmailChange().HandleAsync(new RevertEmailChangeCommand(userId, token), CancellationToken.None);

    [Fact]
    public async Task The_revert_works_on_a_deactivated_account_and_cancels_the_deletion()
    {
        var (account, caller, revert) = await ChangedByAnAttackerAsync();
        await DeleteAsync(caller);
        _db.Outbox.Messages.Clear();

        await RevertAsync(account.Id, revert);

        var after = _db.Accounts.Rows[account.Id];
        after.NormalizedEmail.ShouldBe("ALI@EXAMPLE.COM");
        after.DeactivatedAt.ShouldBeNull();
        after.PurgeAfter.ShouldBeNull();
        after.PasswordHash.ShouldBeNull();
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.AccountDeletionCancelled, account.Id)]);
        _db.Audit.Events.Last().Details["deletion_cancelled"].ShouldBe("true");
        (await _db.EmailContent().CreateLinkTokenAsync(EmailLinkKind.ResetPassword, account.Id, CancellationToken.None))
            .ShouldNotBeNull("the reset link in that email works: the account is active again");
    }

    [Fact]
    public async Task The_revert_of_an_active_account_still_sends_the_plain_reset_link()
    {
        var (account, _, revert) = await ChangedByAnAttackerAsync();
        _db.Outbox.Messages.Clear();

        await RevertAsync(account.Id, revert);

        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordResetLink, account.Id)]);
        _db.Audit.Events.Last().Details["deletion_cancelled"].ShouldBe("false");
    }

    [Fact]
    public async Task The_revert_of_a_deactivated_account_is_refused_from_purge_after()
    {
        var (account, caller, revert) = await ChangedByAnAttackerAsync();
        await DeleteAsync(caller);
        _db.Accounts.Rows[account.Id] = _db.Accounts.Rows[account.Id] with { PurgeAfter = _db.Time.GetUtcNow().AddHours(1) };

        _db.Time.Advance(TimeSpan.FromHours(1));

        await ShouldBeTokenInvalidAsync(() => RevertAsync(account.Id, revert));
        _db.Accounts.Rows[account.Id].DeactivatedAt.ShouldNotBeNull();
    }

    [Fact]
    public async Task The_attacker_restores_first_and_the_owners_revert_still_wins()
    {
        var (account, caller, revert) = await ChangedByAnAttackerAsync();
        await DeleteAsync(caller);
        await RestoreAsync(account.Id, await RestoreTokenAsync(account.Id), "the attackers own passphrase");
        var attacker = await SignedInAgainAsync(account);
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "attacker-sub", inboxProven: false, "attacker@gmail.com");

        await RevertAsync(account.Id, revert);

        var after = _db.Accounts.Rows[account.Id];
        after.NormalizedEmail.ShouldBe("ALI@EXAMPLE.COM");
        after.PasswordHash.ShouldBeNull();
        after.DeactivatedAt.ShouldBeNull();
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows[attacker.SessionId].EndReason.ShouldBe(SessionEndReason.EmailReverted);
        _db.Sessions.Rows.Values.ShouldAllBe(s => !s.IsActive);
    }

    [Fact]
    public async Task The_owner_reverts_first_and_the_attackers_restore_link_no_longer_works()
    {
        var (account, caller, revert) = await ChangedByAnAttackerAsync();
        await DeleteAsync(caller);
        var attackersLink = await RestoreTokenAsync(account.Id);

        await RevertAsync(account.Id, revert);
        var reverted = _db.Accounts.Rows[account.Id];

        await ShouldBeTokenInvalidAsync(() => RestoreAsync(account.Id, attackersLink, "the attackers own passphrase"));
        _db.Accounts.Rows[account.Id].ShouldBe(reverted);
    }
}
