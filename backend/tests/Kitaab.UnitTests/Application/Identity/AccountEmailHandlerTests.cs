using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>Register, verify, resend, forgot and reset (PLAN §10.2): the same answers for existing and unknown addresses.</summary>
public sealed class AccountEmailHandlerTests
{
    private const string Strong = "correct horse 42";

    private readonly IdentityFakes _db = new();

    private Task<Done> RegisterAsync(string email, string password = Strong, string locale = "ur") =>
        _db.Register().HandleAsync(new RegisterCommand(email, password, locale), CancellationToken.None);

    private Task<Done> ResendAsync(string email) =>
        _db.ResendVerification()
            .HandleAsync(new ResendVerificationCommand(email), CancellationToken.None);

    private Task<Done> ForgotAsync(string email) =>
        new ForgotPasswordHandler(_db, _db.Accounts, _db.EmailHasher, _db.EmailLimiter, _db.Outbox, _db.Audit, _db.Time)
            .HandleAsync(new ForgotPasswordCommand(email), CancellationToken.None);

    private Task<Done> VerifyAsync(Guid userId, string token) =>
        _db.VerifyEmail()
            .HandleAsync(new VerifyEmailCommand(userId, token), CancellationToken.None);

    private Task<Done> ResetAsync(Guid userId, string token, string password = "a new long passphrase") =>
        _db.ResetPassword()
            .HandleAsync(new ResetPasswordCommand(userId, token, password), CancellationToken.None);

    private IdentityEmailContent EmailContent() => _db.EmailContent();

    private async Task<string> LinkAsync(EmailLinkKind kind, Guid userId) =>
        (await EmailContent().CreateLinkTokenAsync(kind, userId, CancellationToken.None))!;

    [Fact]
    public async Task Registering_a_new_address_creates_an_unverified_account_and_queues_the_verification_email()
    {
        await RegisterAsync("Ali@Example.com");

        var account = _db.Accounts.Rows.Values.ShouldHaveSingleItem();
        account.ShouldSatisfyAllConditions(
            () => account.Email.ShouldBe("Ali@Example.com"),
            () => account.NormalizedEmail.ShouldBe("ALI@EXAMPLE.COM"),
            () => account.EmailConfirmed.ShouldBeFalse(),
            () => account.PasswordHash.ShouldBe(FakeHashing.HashOf(Strong)),
            () => account.Locale.ShouldBe("ur"));
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.VerifyEmail, account.Id)]);
        _db.Audit.Types.ShouldBe([AuditEvents.AccountRegistered]);
    }

    [Fact]
    public async Task Registering_a_verified_address_again_changes_nothing_but_tells_its_owner()
    {
        var existing = _db.AddAccount();

        await RegisterAsync("ali@example.com", "another long password");

        _db.Accounts.Rows.Values.ShouldHaveSingleItem().PasswordHash.ShouldBe(existing.PasswordHash);
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.AlreadyRegistered, existing.Id)]);
        _db.Audit.Events.ShouldHaveSingleItem().ShouldSatisfyAllConditions(
            e => e.EventType.ShouldBe(AuditEvents.RegistrationExistingEmail),
            e => e.ActorId.ShouldBeNull(),
            e => e.TargetId.ShouldBe(existing.Id));
    }

    [Fact]
    public async Task Registering_an_unverified_address_again_sends_finish_sign_up_not_a_verify_link()
    {
        var existing = _db.AddAccount(confirmed: false);

        await RegisterAsync("ali@example.com");

        // A verify link would let whoever registered first keep the account (owner's 2A review item 1).
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.FinishSignUp, existing.Id)]);
    }

    /// <summary>A new, an active, a deactivated and a reserved address (the reservation is the active account's old address).</summary>
    private static readonly string[] FourAddresses = ["new@example.com", "ali@example.com", "d@example.com", "old@example.com"];

    private (Account Active, Account Deactivated) AddActiveDeactivatedAndReserved()
    {
        var active = _db.AddAccount();
        var deactivated = _db.AddAccount("d@example.com", deactivatedAt: IdentityFakes.Start);
        _db.EmailChanges.AddChange(new EmailChangeRecord(
            Guid.CreateVersion7(), active.Id, "old@example.com", "OLD@EXAMPLE.COM", SecurityStamps.Create(), IdentityFakes.Start, IdentityFakes.Start.AddDays(7)));
        return (active, deactivated);
    }

    [Fact]
    public async Task Register_takes_the_shared_limit_once_for_a_new_an_active_a_deactivated_and_a_reserved_address_before_the_lookup()
    {
        var (active, deactivated) = AddActiveDeactivatedAndReserved();
        var hashesBefore = new List<int>();
        _db.EmailLimiter.OnAcquire = () =>
        {
            _db.TransactionOpen.ShouldBeFalse("taken before the lookup, which runs in the transaction");
            hashesBefore.Add(_db.Hashing.Hashes);
        };

        foreach (var email in FourAddresses)
        {
            await RegisterAsync(email);
        }

        // One take per request, keyed by the address, before its hash; then the same work (one hash, one address
        // lock, one commit) whatever the address, as since 2A.
        _db.EmailLimiter.Acquired.ShouldBe([.. FourAddresses.Select(e => Convert.ToHexString(_db.EmailHasher.Hash(EmailAddresses.Normalize(e))))]);
        hashesBefore.ShouldBe([0, 1, 2, 3]);
        _db.Hashing.Hashes.ShouldBe(4);
        _db.AddressLocks.Locked.Count.ShouldBe(4);
        _db.Commits.ShouldBe(4);

        // Emails on every path again: the verify link, the owner told, the deletion email resent (item 7); a reserved
        // address stays silent.
        var created = _db.Accounts.Rows.Values.Single(a => a.NormalizedEmail == "NEW@EXAMPLE.COM");
        _db.Outbox.Messages.ShouldBe(
        [
            new EmailMessage(EmailMessageType.VerifyEmail, created.Id),
            new EmailMessage(EmailMessageType.AlreadyRegistered, active.Id),
            new EmailMessage(EmailMessageType.AccountDeletionScheduled, deactivated.Id),
        ]);
    }

    [Fact]
    public async Task With_the_limit_used_up_register_answers_429_for_all_four_alike_before_any_hash_account_or_email()
    {
        AddActiveDeactivatedAndReserved();
        var accounts = _db.Accounts.Rows.Count;
        _db.EmailLimiter.Full = true;

        foreach (var email in FourAddresses)
        {
            await Should.ThrowAsync<RateLimitedException>(() => RegisterAsync(email), email);
        }

        _db.Hashing.Hashes.ShouldBe(0);
        _db.Accounts.Rows.Count.ShouldBe(accounts);
        _db.AddressLocks.Locked.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Audit.Events.ShouldBeEmpty();
    }

    [Fact]
    public async Task The_limit_is_taken_once_even_when_a_parallel_registration_wins_the_race()
    {
        _db.CommitFailures.Enqueue(new UniqueViolationException(IdentityConstraints.UsersNormalizedEmail, new InvalidOperationException("raced")));
        _db.AfterRollback = () => _db.AddAccount("ali@example.com");

        await RegisterAsync("ali@example.com");

        _db.EmailLimiter.Acquired.ShouldHaveSingleItem("not again on the retry");
        _db.Hashing.Hashes.ShouldBe(1);
    }

    [Fact]
    public async Task A_deactivated_address_gets_a_fresh_deletion_email_with_no_device_and_nothing_else()
    {
        var deleted = _db.AddAccount(deactivatedAt: IdentityFakes.Start);

        await RegisterAsync("ali@example.com", "another long password");

        // 2B2 item 7: whoever registered and deleted the account mustn't leave the owner one email as the only way back.
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.AccountDeletionScheduled, deleted.Id)]);
        _db.Accounts.Rows.Values.ShouldHaveSingleItem().ShouldBe(deleted);
        _db.Audit.Events.ShouldHaveSingleItem().ShouldSatisfyAllConditions(
            e => e.EventType.ShouldBe(AuditEvents.AccountDeletionEmailResent),
            e => e.TargetId.ShouldBe(deleted.Id),
            e => e.Details["via"].ShouldBe("register"));
    }

    [Theory]
    [InlineData("short", IdentityErrorCodes.PasswordTooShort)]
    [InlineData("qwertyuiop", IdentityErrorCodes.PasswordCommon)]
    public async Task A_weak_password_is_refused_before_anything_is_looked_up(string password, string code)
    {
        _db.AddAccount();

        var error = await Should.ThrowAsync<DomainRuleException>(() => RegisterAsync("ali@example.com", password));

        error.Code.ShouldBe(code);
        error.Field.ShouldBe("password");
        _db.EmailLimiter.Acquired.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_breached_password_is_refused()
    {
        _db.Breached.Breached.Add(Strong);

        (await Should.ThrowAsync<DomainRuleException>(() => RegisterAsync("new@example.com")))
            .Code.ShouldBe(IdentityErrorCodes.PasswordBreached);
        _db.Accounts.Rows.ShouldBeEmpty();
    }

    [Theory]
    [InlineData("not-an-email", "en", IdentityErrorCodes.EmailInvalid, "email")]
    [InlineData("ali@example.com", "fr", IdentityInput.LocaleInvalid, "locale")]
    public async Task Malformed_input_is_a_validation_error(string email, string locale, string code, string field)
    {
        var error = await Should.ThrowAsync<DomainRuleException>(() => RegisterAsync(email, Strong, locale));

        error.Code.ShouldBe(code);
        error.Field.ShouldBe(field);
    }

    [Fact]
    public async Task The_per_address_limit_applies_to_new_and_existing_addresses_alike()
    {
        _db.AddAccount();
        _db.EmailLimiter.Full = true;

        await Should.ThrowAsync<RateLimitedException>(() => RegisterAsync("ali@example.com"));
        await Should.ThrowAsync<RateLimitedException>(() => RegisterAsync("new@example.com"));
        await Should.ThrowAsync<RateLimitedException>(() => ResendAsync("ali@example.com"));
        await Should.ThrowAsync<RateLimitedException>(() => ForgotAsync("new@example.com"));
        _db.Outbox.Messages.ShouldBeEmpty();
    }

    [Fact]
    public async Task Resend_queues_a_verification_only_for_an_unverified_active_account()
    {
        var unverified = _db.AddAccount("u@example.com", confirmed: false);
        _db.AddAccount("v@example.com");
        _db.AddAccount("d@example.com", confirmed: false, deactivatedAt: IdentityFakes.Start);

        foreach (var email in new[] { "u@example.com", "v@example.com", "d@example.com", "nobody@example.com" })
        {
            await ResendAsync(email);
        }

        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.VerifyEmail, unverified.Id)]);
        _db.Commits.ShouldBe(4);
    }

    [Fact]
    public async Task Forgot_queues_a_reset_link_for_an_active_account_and_a_fresh_deletion_email_for_a_deactivated_one()
    {
        var account = _db.AddAccount();
        var deleted = _db.AddAccount("d@example.com", deactivatedAt: IdentityFakes.Start);
        _db.EmailChanges.AddChange(new EmailChangeRecord(
            Guid.CreateVersion7(), account.Id, "old@example.com", "OLD@EXAMPLE.COM", SecurityStamps.Create(), IdentityFakes.Start, IdentityFakes.Start.AddDays(7)));

        await ForgotAsync("ali@example.com");
        await ForgotAsync("d@example.com");
        await ForgotAsync("nobody@example.com");
        await ForgotAsync("old@example.com");

        // A reserved address has no account, so it stays silent (2B1's rule); every call took the limit alike.
        _db.Outbox.Messages.ShouldBe(
        [
            new EmailMessage(EmailMessageType.PasswordResetLink, account.Id),
            new EmailMessage(EmailMessageType.AccountDeletionScheduled, deleted.Id),
        ]);
        _db.Audit.Types.ShouldBe([AuditEvents.PasswordResetRequested, AuditEvents.AccountDeletionEmailResent]);
        _db.Audit.Events.Last().Details["via"].ShouldBe("forgot");
        _db.EmailLimiter.Acquired.Count.ShouldBe(4);
    }

    [Fact]
    public async Task A_verification_link_verifies_once_and_is_then_spent()
    {
        var account = _db.AddAccount(confirmed: false);
        var token = await LinkAsync(EmailLinkKind.VerifyEmail, account.Id);

        await VerifyAsync(account.Id, token);

        _db.Accounts.Rows[account.Id].EmailConfirmed.ShouldBeTrue();
        _db.Accounts.Rows[account.Id].SecurityStamp.ShouldNotBe(account.SecurityStamp);
        _db.Audit.Types.ShouldBe([AuditEvents.EmailVerified]);
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, token));
    }

    [Fact]
    public async Task A_verification_link_expires_after_24_hours()
    {
        var account = _db.AddAccount(confirmed: false);
        var token = await LinkAsync(EmailLinkKind.VerifyEmail, account.Id);

        _db.Time.Advance(TimeSpan.FromHours(24));

        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, token));
    }

    [Fact]
    public async Task A_link_for_another_user_another_kind_or_a_made_up_token_is_the_same_token_invalid()
    {
        var account = _db.AddAccount(confirmed: false);
        var other = _db.AddAccount("sara@example.com", confirmed: false);
        var verify = await LinkAsync(EmailLinkKind.VerifyEmail, account.Id);
        var reset = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);

        await ShouldBeTokenInvalidAsync(() => VerifyAsync(other.Id, verify));
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, reset));
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, "made-up"));
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, string.Empty));
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(Guid.CreateVersion7(), verify));
    }

    [Fact]
    public async Task Using_one_link_spends_the_others()
    {
        var account = _db.AddAccount(confirmed: false);
        var verify = await LinkAsync(EmailLinkKind.VerifyEmail, account.Id);
        var reset = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);

        await ResetAsync(account.Id, reset);

        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, verify));
    }

    [Fact]
    public async Task A_deactivated_account_gets_no_link_and_its_old_links_fail()
    {
        var account = _db.AddAccount(confirmed: false);
        var token = await LinkAsync(EmailLinkKind.VerifyEmail, account.Id);
        _db.Accounts.Rows[account.Id] = account with { DeactivatedAt = IdentityFakes.Start };

        (await EmailContent().CreateLinkTokenAsync(EmailLinkKind.VerifyEmail, account.Id, CancellationToken.None)).ShouldBeNull();
        (await EmailContent().GetRecipientAsync(account.Id, EmailMessageType.VerifyEmail, CancellationToken.None)).ShouldBeNull();
        await ShouldBeTokenInvalidAsync(() => VerifyAsync(account.Id, token));
    }

    [Fact]
    public async Task A_reset_sets_the_password_verifies_the_address_ends_every_session_and_clears_the_delay()
    {
        var account = _db.AddAccount(confirmed: false);
        var pair = await _db.Login().HandleAsync(new LoginCommand("ali@example.com", Strong, IdentityFakes.Device()), CancellationToken.None);
        await _db.Login().HandleAsync(new LoginCommand("ali@example.com", Strong, IdentityFakes.Device(Guid.CreateVersion7())), CancellationToken.None);
        _db.Throttle.Save(_db.EmailHasher.Hash(account.NormalizedEmail), new LoginThrottleState(9, IdentityFakes.Start));
        _db.Outbox.Messages.Clear();
        var token = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);

        await ResetAsync(account.Id, token);

        var after = _db.Accounts.Rows[account.Id];
        after.PasswordHash.ShouldBe(FakeHashing.HashOf("a new long passphrase"));
        after.EmailConfirmed.ShouldBeTrue();
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.EndReason == SessionEndReason.PasswordReset);
        _db.RefreshTokens.RowFor(pair.RefreshToken).RevokedAt.ShouldNotBeNull();
        _db.Throttle.For("ali@example.com").ShouldBeNull();
        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordWasReset, account.Id)]);
        _db.Audit.Events.Last().Details["sessions_ended"].ShouldBe("2");
        await ShouldBeTokenInvalidAsync(() => ResetAsync(account.Id, token));
    }

    [Fact]
    public async Task A_weak_new_password_is_refused_and_leaves_the_link_usable()
    {
        var account = _db.AddAccount();
        var token = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);
        _db.Breached.Breached.Add("a breached passphrase");

        (await Should.ThrowAsync<DomainRuleException>(() => ResetAsync(account.Id, token, "short"))).Field.ShouldBe("newPassword");
        (await Should.ThrowAsync<DomainRuleException>(() => ResetAsync(account.Id, token, "a breached passphrase")))
            .Code.ShouldBe(IdentityErrorCodes.PasswordBreached);

        await ResetAsync(account.Id, token);
    }

    [Fact]
    public async Task A_reset_link_expires_after_an_hour()
    {
        var account = _db.AddAccount();
        var token = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);

        _db.Time.Advance(TimeSpan.FromHours(1));

        await ShouldBeTokenInvalidAsync(() => ResetAsync(account.Id, token));
    }

    [Fact]
    public async Task The_new_sign_in_email_names_the_session_device()
    {
        var account = _db.AddAccount();
        var pair = await _db.Login().HandleAsync(new LoginCommand("ali@example.com", Strong, IdentityFakes.Device()), CancellationToken.None);
        var sessionId = _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId;

        (await EmailContent().GetSignInDeviceAsync(sessionId, CancellationToken.None))
            .ShouldBe(new Kitaab.Application.Identity.Contracts.SignInDevice("Redmi Note 11", "android", IdentityFakes.Start));
        (await EmailContent().GetSignInDeviceAsync(Guid.CreateVersion7(), CancellationToken.None)).ShouldBeNull();
        (await EmailContent().GetRecipientAsync(account.Id, EmailMessageType.NewSignIn, CancellationToken.None))
            .ShouldBe(new Kitaab.Application.Identity.Contracts.EmailRecipient("ali@example.com", "en"));
    }

    private static async Task ShouldBeTokenInvalidAsync(Func<Task> act)
    {
        var error = await Should.ThrowAsync<DomainRuleException>(act);
        error.Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
        error.Field.ShouldBe("token");
    }
}
