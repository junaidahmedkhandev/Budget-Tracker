using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>The owner's review of 2A (65e9373): one or more tests per item, at the application level.</summary>
public sealed class ReviewFixTests
{
    private const string Password = "correct horse 42";

    private readonly IdentityFakes _db = new();

    private Task<TokenPair> LoginAsync(string password = Password, DeviceInfo? device = null) =>
        _db.Login().HandleAsync(new LoginCommand("ali@example.com", password, device ?? IdentityFakes.Device()), CancellationToken.None);

    private Task<Done> VerifyAsync(Guid userId, string token, Caller? caller) =>
        new VerifyEmailHandler(_db, _db.Accounts, _db.LinkTokens, _db.Audit, _db.Time)
            .HandleAsync(new VerifyEmailCommand(userId, token, caller), CancellationToken.None);

    private Task<Done> ResetAsync(Guid userId, string token) =>
        new ResetPasswordHandler(_db, _db.Accounts, _db.Sessions, _db.LinkTokens, _db.Hashing, _db.Breached, _db.EmailHasher, _db.Throttle, _db.Outbox, _db.Audit, _db.Time)
            .HandleAsync(new ResetPasswordCommand(userId, token, "a new long passphrase"), CancellationToken.None);

    private async Task<string> LinkAsync(EmailLinkKind kind, Guid userId) =>
        (await new IdentityEmailContent(_db.Accounts, _db.Sessions, _db.LinkTokens, _db.Time).CreateLinkTokenAsync(kind, userId, CancellationToken.None))!;

    private Caller CallerOf(TokenPair pair) =>
        new(pair.User.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId);

    // Item 1 and 10: the password stays unconfirmed until the inbox owner proves themselves.

    [Fact]
    public async Task A_new_account_starts_with_its_password_unconfirmed()
    {
        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", Password, "en"), CancellationToken.None);

        _db.Accounts.Rows.Values.ShouldHaveSingleItem().PasswordUnconfirmed.ShouldBeTrue();
    }

    [Fact]
    public async Task A_verify_with_no_signed_in_caller_verifies_the_address_but_leaves_the_password_unconfirmed()
    {
        var account = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        var attacker = await LoginAsync();

        await VerifyAsync(account.Id, await LinkAsync(EmailLinkKind.VerifyEmail, account.Id), caller: null);

        var after = _db.Accounts.Rows[account.Id];
        after.EmailConfirmed.ShouldBeTrue();
        after.PasswordUnconfirmed.ShouldBeTrue("the state 2B must refuse to link Google to");
        _db.Sessions.Rows[CallerOf(attacker).SessionId].IsActive.ShouldBeTrue();
        _db.Accounts.Locks.ShouldBe(1, "the account row is locked while the link is used (item 6c)");
        _db.Audit.Events.Last().Details["password_confirmed"].ShouldBe("false");
    }

    [Fact]
    public async Task A_verify_signed_in_to_the_same_account_confirms_the_password()
    {
        var account = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        var owner = await LoginAsync();

        await VerifyAsync(account.Id, await LinkAsync(EmailLinkKind.VerifyEmail, account.Id), CallerOf(owner));

        _db.Accounts.Rows[account.Id].PasswordUnconfirmed.ShouldBeFalse();
        _db.Audit.Events.Last().Details["password_confirmed"].ShouldBe("true");
    }

    [Fact]
    public async Task A_verify_signed_in_as_another_account_leaves_the_password_unconfirmed()
    {
        var account = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        var sara = _db.AddAccount("sara@example.com");
        var saraPair = await _db.Login().HandleAsync(new LoginCommand("sara@example.com", Password, IdentityFakes.Device()), CancellationToken.None);

        await VerifyAsync(account.Id, await LinkAsync(EmailLinkKind.VerifyEmail, account.Id), CallerOf(saraPair));

        _db.Accounts.Rows[account.Id].PasswordUnconfirmed.ShouldBeTrue();
        sara.ShouldNotBeNull();
    }

    [Fact]
    public async Task Finish_sign_up_or_a_reset_confirms_the_password_and_ends_every_session()
    {
        var account = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        var attacker = await LoginAsync();
        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", "the owner's password 1", "en"), CancellationToken.None);
        _db.Outbox.Messages.Last().ShouldBe(new EmailMessage(EmailMessageType.FinishSignUp, account.Id));

        // finish_sign_up carries a reset link; using it goes through the reset handler.
        await ResetAsync(account.Id, await LinkAsync(EmailLinkKind.ResetPassword, account.Id));

        var after = _db.Accounts.Rows[account.Id];
        after.PasswordUnconfirmed.ShouldBeFalse();
        after.EmailConfirmed.ShouldBeTrue();
        _db.Sessions.Rows[CallerOf(attacker).SessionId].EndReason.ShouldBe(SessionEndReason.PasswordReset);
        _db.RefreshTokens.RowFor(attacker.RefreshToken).RevokedAt.ShouldNotBeNull();
    }

    // Item 2 and 3: the claim, and no transaction open while hashing.

    [Fact]
    public async Task Every_attempt_is_claimed_before_the_password_check_and_a_right_password_clears_it()
    {
        _db.AddAccount();

        await Should.ThrowAsync<AuthenticationFailedException>(() => LoginAsync("wrong horse 4242"));
        _db.Throttle.Claims.ShouldBe(1);
        _db.Throttle.For("ali@example.com")!.Failures.ShouldBe(1);

        await LoginAsync();
        _db.Throttle.Claims.ShouldBe(2);
        _db.Throttle.For("ali@example.com").ShouldBeNull();
    }

    [Fact]
    public async Task A_request_turned_away_by_the_hashing_limit_never_counts_as_an_attempt()
    {
        _db.AddAccount();
        _db.Hashing.Busy = true;

        await Should.ThrowAsync<RateLimitedException>(() => LoginAsync("wrong horse 4242"));

        _db.Throttle.Claims.ShouldBe(0);
        _db.Throttle.Rows.ShouldBeEmpty();
    }

    [Fact]
    public async Task Hashing_never_runs_inside_a_transaction_for_login_known_or_unknown_register_and_reset()
    {
        // The fake fails the test if a transaction is open while it hashes, checks or waits.
        var account = _db.AddAccount();
        _db.Accounts.Rows[account.Id] = account with { PasswordHash = "old:" + Password }; // a rehash too
        await LoginAsync();
        await Should.ThrowAsync<AuthenticationFailedException>(() =>
            _db.Login().HandleAsync(new LoginCommand("nobody@example.com", Password, IdentityFakes.Device()), CancellationToken.None));
        await _db.Register().HandleAsync(new RegisterCommand("new@example.com", Password, "en"), CancellationToken.None);
        await ResetAsync(account.Id, await LinkAsync(EmailLinkKind.ResetPassword, account.Id));

        _db.Hashing.Verifications.ShouldBe(2);
        _db.Hashing.Hashes.ShouldBe(3);
    }

    [Fact]
    public async Task The_reset_link_is_checked_again_under_the_row_lock()
    {
        var account = _db.AddAccount();
        var token = await LinkAsync(EmailLinkKind.ResetPassword, account.Id);

        await ResetAsync(account.Id, token);

        _db.Accounts.Locks.ShouldBe(1);
        (await Should.ThrowAsync<DomainRuleException>(() => ResetAsync(account.Id, token))).Code.ShouldBe(IdentityErrorCodes.TokenInvalid);
    }

    // Item 6: concurrency edges.

    [Fact]
    public async Task A_double_tap_that_loses_the_one_session_race_is_retried_once()
    {
        _db.AddAccount();
        _db.CommitFailures.Enqueue(Violation(IdentityConstraints.SessionsActiveDevice));

        var pair = await LoginAsync();

        pair.ShouldNotBeNull();
        _db.Sessions.Rows.Values.Count(s => s.IsActive).ShouldBe(1);
    }

    [Fact]
    public async Task Losing_the_race_twice_is_a_409_with_a_stable_code()
    {
        _db.AddAccount();
        _db.CommitFailures.Enqueue(Violation(IdentityConstraints.SessionsActiveDevice));
        _db.CommitFailures.Enqueue(Violation(IdentityConstraints.SessionsActiveDevice));

        (await Should.ThrowAsync<ConflictException>(() => LoginAsync())).Code.ShouldBe(AuthCodes.SignInConflict);
    }

    [Fact]
    public async Task Another_unique_violation_on_sign_in_is_not_swallowed()
    {
        _db.AddAccount();
        _db.CommitFailures.Enqueue(Violation("some_other_index"));

        await Should.ThrowAsync<UniqueViolationException>(() => LoginAsync());
    }

    [Fact]
    public async Task A_concurrent_registration_of_the_same_address_is_treated_as_already_having_an_account()
    {
        // The other request's account is committed just as this one tries to: this commit fails on the
        // unique index, and the winner is there when the handler looks again.
        var winner = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        _db.Accounts.Rows.Remove(winner.Id);
        _db.CommitFailures.Enqueue(Violation(IdentityConstraints.UsersNormalizedEmail));
        _db.AfterRollback = () => _db.Accounts.Rows[winner.Id] = winner;

        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", Password, "en"), CancellationToken.None);

        _db.Outbox.Messages.ShouldBe([new EmailMessage(EmailMessageType.FinishSignUp, winner.Id)]);
        _db.Accounts.Rows.Count.ShouldBe(1);
    }

    // Item 7 and 11: refresh expiry and the predecessor's copy.

    [Fact]
    public async Task A_refresh_token_never_outlives_the_sessions_365_days()
    {
        _db.AddAccount();
        var device = IdentityFakes.Device();
        var pair = await LoginAsync(device: device);
        pair.RefreshTokenExpiresAt.ShouldBe(IdentityFakes.Start.AddDays(90));

        // Refreshed every 80 days: 90 days ahead each time, until the session's day 365 caps it.
        var token = pair.RefreshToken;
        foreach (var day in new[] { 80, 160, 240, 274, 275, 276, 320 })
        {
            _db.Time.Advance(IdentityFakes.Start.AddDays(day) - _db.Time.GetUtcNow());
            var next = await _db.Refresh().HandleAsync(new RefreshCommand(token, device.DeviceId, device.DeviceId), CancellationToken.None);
            token = next.RefreshToken;
            var expected = day + 90 <= 365 ? IdentityFakes.Start.AddDays(day + 90) : IdentityFakes.Start.AddDays(365);
            next.RefreshTokenExpiresAt.ShouldBe(expected, $"day {day}");
            _db.RefreshTokens.RowFor(token).ExpiresAt.ShouldBe(expected, $"stored, day {day}");
        }
    }

    [Fact]
    public async Task Using_the_successor_erases_the_predecessors_kept_copy_at_once()
    {
        _db.AddAccount();
        var device = IdentityFakes.Device();
        var first = await LoginAsync(device: device);
        var second = await _db.Refresh().HandleAsync(new RefreshCommand(first.RefreshToken, device.DeviceId, device.DeviceId), CancellationToken.None);
        _db.RefreshTokens.RowFor(first.RefreshToken).SuccessorProtected.ShouldNotBeNull();

        await _db.Refresh().HandleAsync(new RefreshCommand(second.RefreshToken, device.DeviceId, device.DeviceId), CancellationToken.None);

        _db.RefreshTokens.RowFor(first.RefreshToken).SuccessorProtected.ShouldBeNull();
        _db.RefreshTokens.RowFor(second.RefreshToken).SuccessorProtected.ShouldNotBeNull();
    }

    private static UniqueViolationException Violation(string constraint) => new(constraint, new InvalidOperationException("23505"));
}
