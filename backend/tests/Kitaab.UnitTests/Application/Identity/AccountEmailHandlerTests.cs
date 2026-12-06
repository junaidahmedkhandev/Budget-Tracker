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
        new ResendVerificationHandler(_db, _db.Accounts, _db.EmailHasher, _db.EmailLimiter, _db.Outbox)
            .HandleAsync(new ResendVerificationCommand(email), CancellationToken.None);

    private Task<Done> ForgotAsync(string email) =>
        new ForgotPasswordHandler(_db, _db.Accounts, _db.EmailHasher, _db.EmailLimiter, _db.Outbox, _db.Audit, _db.Time)
            .HandleAsync(new ForgotPasswordCommand(email), CancellationToken.None);

    private Task<Done> VerifyAsync(Guid userId, string token) =>
        new VerifyEmailHandler(_db, _db.Accounts, _db.LinkTokens, _db.Audit, _db.Time)
            .HandleAsync(new VerifyEmailCommand(userId, token), CancellationToken.None);

    private Task<Done> ResetAsync(Guid userId, string token, string password = "a new long passphrase") =>
        new ResetPasswordHandler(_db, _db.Accounts, _db.Sessions, _db.LinkTokens, _db.Hashing, _db.Breached, _db.EmailHasher, _db.Throttle, _db.Outbox, _db.Audit, _db.Time)
            .HandleAsync(new ResetPasswordCommand(userId, token, password), CancellationToken.None);

    private IdentityEmailContent EmailContent() => new(_db.Accounts, _db.Sessions, _db.LinkTokens, _db.Time);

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

    [Fact]
    public async Task A_new_and_an_existing_address_take_the_same_path_one_hash_each()
    {
        _db.AddAccount();

        await RegisterAsync("ali@example.com");
        await RegisterAsync("new@example.com");

        _db.Hashing.Hashes.ShouldBe(2);
        _db.EmailLimiter.Acquired.Count.ShouldBe(2);
        _db.Commits.ShouldBe(2);
    }

    [Fact]
    public async Task A_deactivated_address_gets_nothing()
    {
        _db.AddAccount(deactivatedAt: IdentityFakes.Start);

        await RegisterAsync("ali@example.com");

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Accounts.Rows.Count.ShouldBe(1);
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
    public async Task Forgot_queues_a_reset_link_only_for_an_active_account()
    {
        var account = _db.AddAccount();
        _db.AddAccount("d@example.com", deactivatedAt: IdentityFakes.Start);

        await ForgotAsync("ali@example.com");
        await ForgotAsync("d@example.com");
        await ForgotAsync("nobody@example.com");

        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.PasswordResetLink, account.Id)]);
        _db.Audit.Types.ShouldBe([AuditEvents.PasswordResetRequested]);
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
        (await EmailContent().GetRecipientAsync(account.Id, CancellationToken.None)).ShouldBeNull();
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
        (await EmailContent().GetRecipientAsync(account.Id, CancellationToken.None))
            .ShouldBe(new Kitaab.Application.Identity.Contracts.EmailRecipient("ali@example.com", "en"));
    }

    private static async Task ShouldBeTokenInvalidAsync(Func<Task> act)
    {
        var error = await Should.ThrowAsync<DomainRuleException>(act);
        error.Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
        error.Field.ShouldBe("token");
    }
}
