using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// Sign-in (PLAN §10.2), including the owner's 2A review item 3: a device with an active or normally
/// ended session for the account skips the login delay; revoked sessions don't; known and unknown emails
/// behave the same for everyone else.
/// </summary>
public sealed class LoginHandlerTests
{
    private const string Password = "correct horse 42";
    private const string Wrong = "wrong horse 4242";

    private readonly IdentityFakes _db = new();

    private Task<TokenPair> LoginAsync(string email, string password, DeviceInfo? device = null) =>
        _db.Login().HandleAsync(new LoginCommand(email, password, device ?? IdentityFakes.Device()), CancellationToken.None);

    /// <summary>Fails <paramref name="times"/> times, each after waiting out any delay, as a patient attacker would.</summary>
    private async Task FailTimesAsync(string email, int times, DeviceInfo? device = null)
    {
        for (var i = 0; i < times; i++)
        {
            _db.Time.Advance(LoginThrottle.RemainingWait(_db.Throttle.For(email), _db.Time.GetUtcNow()));
            (await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync(email, Wrong, device)))
                .Code.ShouldBe(AuthCodes.InvalidCredentials);
        }
    }

    [Fact]
    public async Task The_right_password_starts_a_session_with_a_token_pair()
    {
        var account = _db.AddAccount();
        var device = IdentityFakes.Device();

        var pair = await LoginAsync("ALI@example.com", Password, device);

        pair.User.ShouldBe(new SignedInUser(account.Id, account.Email, true));
        pair.AccessTokenExpiresAt.ShouldBe(IdentityFakes.Start.AddMinutes(15));
        pair.RefreshTokenExpiresAt.ShouldBe(IdentityFakes.Start.AddDays(90));
        var session = _db.Sessions.Rows.Values.ShouldHaveSingleItem();
        session.ShouldSatisfyAllConditions(
            () => session.UserId.ShouldBe(account.Id),
            () => session.DeviceId.ShouldBe(device.DeviceId),
            () => session.DeviceName.ShouldBe("Redmi Note 11"),
            () => session.IsActive.ShouldBeTrue());
        _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId.ShouldBe(session.Id);
        _db.Accounts.SignIns[account.Id].ShouldBe(IdentityFakes.Start);
        _db.Commits.ShouldBe(1);
    }

    [Fact]
    public async Task An_accounts_first_sign_in_ever_sends_no_new_sign_in_email()
    {
        var account = _db.AddAccount();

        await LoginAsync("ali@example.com", Password, IdentityFakes.Device());

        _db.Sessions.Rows.Values.ShouldHaveSingleItem().UserId.ShouldBe(account.Id);
        _db.Outbox.Messages.ShouldBeEmpty("there's no earlier device to warn");
        _db.Audit.Events.Single(e => e.EventType == AuditEvents.SignInSucceeded).Details["new_device"].ShouldBe("true");
    }

    [Fact]
    public async Task A_second_device_sends_the_new_sign_in_email_and_signing_in_there_again_does_not()
    {
        var account = _db.AddAccount();
        var phone = IdentityFakes.Device();
        var tablet = IdentityFakes.Device(Guid.CreateVersion7());
        await LoginAsync("ali@example.com", Password, phone);

        var second = await LoginAsync("ali@example.com", Password, tablet);
        await LoginAsync("ali@example.com", Password, tablet);
        await LoginAsync("ali@example.com", Password, phone);

        var newSignIn = _db.Outbox.Messages.ShouldHaveSingleItem();
        newSignIn.Type.ShouldBe(EmailMessageType.NewSignIn);
        newSignIn.UserId.ShouldBe(account.Id);
        newSignIn.SessionId.ShouldBe(_db.RefreshTokens.RowFor(second.RefreshToken).SessionId);
        _db.Audit.Events.Where(e => e.EventType == AuditEvents.SignInSucceeded)
            .Select(e => e.Details["new_device"]).ShouldBe(["true", "true", "false", "false"]);
    }

    [Fact]
    public async Task A_new_device_is_told_even_after_every_earlier_session_ended()
    {
        _db.AddAccount();
        await LoginAsync("ali@example.com", Password, IdentityFakes.Device());
        await _db.Sessions.EndAsync(_db.Sessions.Rows.Keys.Single(), SessionEndReason.SignedOut, IdentityFakes.Start, CancellationToken.None);

        await LoginAsync("ali@example.com", Password, IdentityFakes.Device(Guid.CreateVersion7()));

        _db.Outbox.Messages.Select(m => m.Type).ShouldBe([EmailMessageType.NewSignIn]);
    }

    [Fact]
    public async Task Another_accounts_sessions_do_not_count()
    {
        _db.AddAccount();
        _db.AddAccount("bilal@example.com");
        var device = IdentityFakes.Device();

        await LoginAsync("ali@example.com", Password, device);
        await LoginAsync("bilal@example.com", Password, device);

        _db.Outbox.Messages.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_new_sign_in_on_the_same_device_replaces_the_old_session()
    {
        _db.AddAccount();
        var device = IdentityFakes.Device();

        var first = await LoginAsync("ali@example.com", Password, device);
        await LoginAsync("ali@example.com", Password, device);

        var old = _db.Sessions.Rows[_db.RefreshTokens.RowFor(first.RefreshToken).SessionId];
        old.EndReason.ShouldBe(SessionEndReason.Replaced);
        _db.Sessions.Rows.Values.Count(s => s.IsActive).ShouldBe(1);
        _db.RefreshTokens.RowFor(first.RefreshToken).RevokedAt.ShouldNotBeNull();
    }

    [Fact]
    public async Task A_wrong_password_and_an_unknown_email_get_the_same_answer_and_one_hash_check_each()
    {
        _db.AddAccount();

        var known = await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync("ali@example.com", Wrong));
        var unknown = await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync("nobody@example.com", Wrong));

        known.Code.ShouldBe(AuthCodes.InvalidCredentials);
        unknown.Code.ShouldBe(known.Code);
        _db.Hashing.Verifications.ShouldBe(2);
        _db.Throttle.For("ali@example.com")!.Failures.ShouldBe(1);
        _db.Throttle.For("nobody@example.com")!.Failures.ShouldBe(1);
        _db.Sessions.Rows.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_failure_on_a_known_account_is_audited_without_the_email()
    {
        var account = _db.AddAccount();
        _db.AddAccount("google@example.com", password: null);

        await FailTimesAsync("ali@example.com", 1);
        await FailTimesAsync("google@example.com", 1);
        await FailTimesAsync("nobody@example.com", 1);

        var failures = _db.Audit.Events.Where(e => e.EventType == AuditEvents.SignInFailed).ToList();
        failures.Select(e => e.Details["reason"]).ShouldBe(["wrong_password", "no_password"]);
        failures[0].ActorId.ShouldBe(account.Id);
        failures.SelectMany(e => e.Details.Values).ShouldNotContain(v => v.Contains('@', StringComparison.Ordinal));
    }

    [Fact]
    public async Task From_the_5th_failure_the_next_attempt_waits_and_the_password_is_not_checked()
    {
        _db.AddAccount();
        await FailTimesAsync("ali@example.com", 5);
        var checks = _db.Hashing.Verifications;

        var limited = await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Password));

        limited.RetryAfter.ShouldBe(TimeSpan.FromSeconds(2));
        _db.Hashing.Verifications.ShouldBe(checks);
        _db.Throttle.For("ali@example.com")!.Failures.ShouldBe(5);

        _db.Time.Advance(TimeSpan.FromSeconds(2));
        (await LoginAsync("ali@example.com", Password)).ShouldNotBeNull();
        _db.Throttle.For("ali@example.com").ShouldBeNull();
    }

    [Fact]
    public async Task An_unknown_email_is_delayed_exactly_like_a_known_one()
    {
        _db.AddAccount();
        await FailTimesAsync("ali@example.com", 6);
        var known = await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Wrong));
        await FailTimesAsync("nobody@example.com", 6);
        var unknown = await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("nobody@example.com", Wrong));

        unknown.RetryAfter.ShouldBe(known.RetryAfter);
        known.RetryAfter.ShouldBe(TimeSpan.FromSeconds(4));
    }

    [Fact]
    public async Task A_device_with_an_active_session_skips_the_delay_but_its_failures_still_count()
    {
        _db.AddAccount();
        var phone = IdentityFakes.Device();
        await LoginAsync("ali@example.com", Password, phone);
        await FailTimesAsync("ali@example.com", 9);

        // Someone else is delayed for 32 s; the user's own phone isn't.
        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Password));
        await FailTimesAsync("ali@example.com", 1, phone);
        _db.Throttle.For("ali@example.com")!.Failures.ShouldBe(10);
        (await LoginAsync("ali@example.com", Password, phone)).ShouldNotBeNull();
    }

    [Theory]
    [InlineData(SessionEndReason.SignedOut)]
    [InlineData(SessionEndReason.Replaced)]
    [InlineData(SessionEndReason.Expired)]
    public async Task A_device_whose_session_ended_normally_skips_the_delay(SessionEndReason reason)
    {
        var account = _db.AddAccount();
        var phone = IdentityFakes.Device();
        var pair = await LoginAsync("ali@example.com", Password, phone);
        await _db.Sessions.EndAsync(_db.RefreshTokens.RowFor(pair.RefreshToken).SessionId, reason, IdentityFakes.Start, CancellationToken.None);
        await FailTimesAsync("ali@example.com", 7);

        (await LoginAsync("ali@example.com", Password, phone)).User.Id.ShouldBe(account.Id);
    }

    [Theory]
    [InlineData(SessionEndReason.UserRevoked)]
    [InlineData(SessionEndReason.RefreshReuse)]
    [InlineData(SessionEndReason.PasswordReset)]
    [InlineData(SessionEndReason.AccountDeactivated)]
    public async Task A_device_whose_session_was_revoked_gets_the_delay_like_anyone_else(SessionEndReason reason)
    {
        _db.AddAccount();
        var stolen = IdentityFakes.Device();
        var pair = await LoginAsync("ali@example.com", Password, stolen);
        await _db.Sessions.EndAsync(_db.RefreshTokens.RowFor(pair.RefreshToken).SessionId, reason, IdentityFakes.Start, CancellationToken.None);
        await FailTimesAsync("ali@example.com", 7, stolen);

        (await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Password, stolen)))
            .RetryAfter.ShouldBe(TimeSpan.FromSeconds(8));
    }

    [Fact]
    public async Task A_device_known_to_another_account_gets_no_exemption()
    {
        _db.AddAccount();
        _db.AddAccount("sara@example.com");
        var shared = IdentityFakes.Device();
        await LoginAsync("sara@example.com", Password, shared);
        await FailTimesAsync("ali@example.com", 5, shared);

        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Password, shared));
    }

    [Fact]
    public async Task The_delay_on_an_unknown_email_is_not_lifted_by_any_device()
    {
        _db.AddAccount();
        var phone = IdentityFakes.Device();
        await LoginAsync("ali@example.com", Password, phone);
        await FailTimesAsync("nobody@example.com", 5, phone);

        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("nobody@example.com", Wrong, phone));
    }

    [Fact]
    public async Task A_deactivated_account_is_told_so_only_after_the_right_password()
    {
        _db.AddAccount(deactivatedAt: IdentityFakes.Start.AddDays(-1));

        (await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync("ali@example.com", Wrong)))
            .Code.ShouldBe(AuthCodes.InvalidCredentials);
        (await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync("ali@example.com", Password)))
            .Code.ShouldBe(AuthCodes.AccountDeactivated);
        _db.Sessions.Rows.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_hash_with_old_parameters_is_replaced_after_a_successful_sign_in()
    {
        var account = _db.AddAccount();
        _db.Accounts.Rows[account.Id] = account with { PasswordHash = "old:" + Password };

        await LoginAsync("ali@example.com", Password);

        _db.Accounts.Rows[account.Id].PasswordHash.ShouldBe(FakeHashing.HashOf(Password));
    }

    [Fact]
    public async Task The_password_is_compared_after_NFKC()
    {
        _db.AddAccount(password: "café crème 42");

        (await LoginAsync("ali@example.com", "café crème 42")).ShouldNotBeNull();
    }

    [Fact]
    public async Task A_full_hashing_limit_is_a_429_for_known_and_unknown_emails_alike()
    {
        _db.AddAccount();
        _db.Hashing.Busy = true;

        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("ali@example.com", Password));
        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("nobody@example.com", Password));
        _db.Throttle.Rows.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_malformed_email_is_a_validation_error()
    {
        (await Should.ThrowAsync<DomainRuleException>(() => LoginAsync(" ali@example.com", Password)))
            .ShouldSatisfyAllConditions(
                e => e.Code.ShouldBe(IdentityErrorCodes.EmailInvalid),
                e => e.Field.ShouldBe("email"));
    }
}
