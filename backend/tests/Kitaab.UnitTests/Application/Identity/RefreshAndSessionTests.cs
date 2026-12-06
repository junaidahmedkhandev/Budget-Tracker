using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>Refresh (ADR-0012 and its clarifications), sessions, logout and the per-request session check.</summary>
public sealed class RefreshAndSessionTests
{
    private const string Password = "correct horse 42";

    private readonly IdentityFakes _db = new();
    private readonly DeviceInfo _phone = IdentityFakes.Device();

    private async Task<(Account Account, TokenPair Pair, Caller Caller)> SignedInAsync(DeviceInfo? device = null)
    {
        var account = _db.Accounts.Rows.Values.FirstOrDefault() ?? _db.AddAccount();
        var pair = await _db.Login().HandleAsync(new LoginCommand("ali@example.com", Password, device ?? _phone), CancellationToken.None);
        return (account, pair, new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId));
    }

    private Task<TokenPair> RefreshAsync(string token, Guid? body = null, Guid? header = null) =>
        _db.Refresh().HandleAsync(new RefreshCommand(token, body ?? _phone.DeviceId, header ?? _phone.DeviceId), CancellationToken.None);

    private static async Task ShouldFailAsync(Func<Task> act, string code) =>
        (await Should.ThrowAsync<AuthenticationFailedException>(act)).Code.ShouldBe(code);

    [Fact]
    public async Task A_refresh_rotates_and_keeps_the_successor_copy()
    {
        var (_, pair, caller) = await SignedInAsync();
        _db.Time.Advance(TimeSpan.FromMinutes(14));

        var next = await RefreshAsync(pair.RefreshToken);

        next.RefreshToken.ShouldNotBe(pair.RefreshToken);
        next.RefreshTokenExpiresAt.ShouldBe(_db.Time.GetUtcNow().AddDays(90));
        var old = _db.RefreshTokens.RowFor(pair.RefreshToken);
        old.ConsumedAt.ShouldBe(_db.Time.GetUtcNow());
        old.SuccessorId.ShouldBe(_db.RefreshTokens.RowFor(next.RefreshToken).Id);
        old.SuccessorProtected.ShouldBe("protected:" + next.RefreshToken);
        _db.Sessions.Rows[caller.SessionId].LastSeenAt.ShouldBe(_db.Time.GetUtcNow());
        _db.RefreshTokens.Locks.ShouldBe(1);
    }

    [Fact]
    public async Task The_previous_token_within_60_s_from_the_same_device_returns_the_same_successor()
    {
        var (_, pair, _) = await SignedInAsync();
        var next = await RefreshAsync(pair.RefreshToken);
        _db.Time.Advance(TimeSpan.FromSeconds(60));

        var again = await RefreshAsync(pair.RefreshToken);

        again.RefreshToken.ShouldBe(next.RefreshToken);
        again.RefreshTokenExpiresAt.ShouldBe(next.RefreshTokenExpiresAt);
        again.AccessToken.ShouldNotBe(next.AccessToken);
        _db.Sessions.Rows.Values.ShouldAllBe(s => s.IsActive);
    }

    [Fact]
    public async Task The_previous_token_after_60_s_revokes_the_session()
    {
        var (_, pair, caller) = await SignedInAsync();
        var next = await RefreshAsync(pair.RefreshToken);
        _db.Time.Advance(TimeSpan.FromSeconds(61));

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.RefreshReuseDetected);

        _db.Sessions.Rows[caller.SessionId].EndReason.ShouldBe(SessionEndReason.RefreshReuse);
        await ShouldFailAsync(() => RefreshAsync(next.RefreshToken), AuthCodes.SessionRevoked);
        var audit = _db.Audit.Events.Last();
        audit.EventType.ShouldBe(AuditEvents.RefreshReuseDetected);
        audit.TargetId.ShouldBe(caller.SessionId);
    }

    [Fact]
    public async Task The_previous_token_from_another_device_revokes_the_session_even_within_the_window()
    {
        var (_, pair, caller) = await SignedInAsync();
        await RefreshAsync(pair.RefreshToken);
        var thief = Guid.CreateVersion7();

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken, thief, thief), AuthCodes.RefreshReuseDetected);

        _db.Sessions.Rows[caller.SessionId].IsActive.ShouldBeFalse();
    }

    [Fact]
    public async Task A_body_device_that_differs_from_the_header_is_not_the_same_device()
    {
        var (_, pair, _) = await SignedInAsync();

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken, header: Guid.CreateVersion7()), AuthCodes.RefreshReuseDetected);
    }

    [Fact]
    public async Task The_previous_token_after_its_successor_was_used_is_reuse_even_within_the_window()
    {
        var (_, pair, _) = await SignedInAsync();
        var next = await RefreshAsync(pair.RefreshToken);
        await RefreshAsync(next.RefreshToken);

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.RefreshReuseDetected);
    }

    [Fact]
    public async Task An_unreadable_successor_copy_counts_as_no_copy()
    {
        var (_, pair, _) = await SignedInAsync();
        await RefreshAsync(pair.RefreshToken);
        _db.Protector.Broken = true;

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.RefreshReuseDetected);
    }

    [Fact]
    public async Task The_minutely_job_erases_copies_older_than_the_window_and_the_grace_then_ends()
    {
        var (_, pair, _) = await SignedInAsync();
        await RefreshAsync(pair.RefreshToken);
        var erase = new EraseRefreshGraceCopiesHandler(_db, _db.RefreshTokens, _db.Time);

        _db.Time.Advance(TimeSpan.FromSeconds(60));
        (await erase.HandleAsync(new EraseRefreshGraceCopiesCommand(), CancellationToken.None)).ShouldBe(0);
        _db.Time.Advance(TimeSpan.FromSeconds(1));
        (await erase.HandleAsync(new EraseRefreshGraceCopiesCommand(), CancellationToken.None)).ShouldBe(1);

        _db.RefreshTokens.RowFor(pair.RefreshToken).SuccessorProtected.ShouldBeNull();
    }

    [Fact]
    public async Task A_token_unused_for_90_days_is_refused_and_ends_the_session_as_expired()
    {
        var (_, pair, caller) = await SignedInAsync();
        _db.Time.Advance(TimeSpan.FromDays(90));

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.RefreshInvalid);

        _db.Sessions.Rows[caller.SessionId].EndReason.ShouldBe(SessionEndReason.Expired);
    }

    [Fact]
    public async Task A_session_ends_after_365_days_even_when_refreshed_daily()
    {
        var (_, pair, caller) = await SignedInAsync();
        var token = pair.RefreshToken;
        for (var day = 0; day < 364; day++)
        {
            _db.Time.Advance(TimeSpan.FromDays(1));
            token = (await RefreshAsync(token)).RefreshToken;
        }

        _db.Time.Advance(TimeSpan.FromDays(1));
        await ShouldFailAsync(() => RefreshAsync(token), AuthCodes.RefreshInvalid);
        _db.Sessions.Rows[caller.SessionId].EndReason.ShouldBe(SessionEndReason.Expired);
    }

    [Fact]
    public async Task An_unknown_or_empty_token_is_refresh_invalid()
    {
        await SignedInAsync();

        await ShouldFailAsync(() => RefreshAsync("not-a-token"), AuthCodes.RefreshInvalid);
        await ShouldFailAsync(() => RefreshAsync(string.Empty), AuthCodes.RefreshInvalid);
    }

    [Fact]
    public async Task A_deactivated_account_cannot_refresh()
    {
        var (account, pair, _) = await SignedInAsync();
        _db.Accounts.Rows[account.Id] = account with { DeactivatedAt = _db.Time.GetUtcNow() };

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.AccountDeactivated);
    }

    [Fact]
    public async Task A_session_ended_by_deactivation_answers_account_deactivated()
    {
        var (_, pair, caller) = await SignedInAsync();
        await _db.Sessions.EndAsync(caller.SessionId, SessionEndReason.AccountDeactivated, _db.Time.GetUtcNow(), CancellationToken.None);

        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.AccountDeactivated);
    }

    [Fact]
    public async Task Logout_ends_the_session_and_its_tokens()
    {
        var (_, pair, caller) = await SignedInAsync();

        await new LogoutHandler(_db, _db.Sessions, _db.Audit, _db.Time).HandleAsync(new LogoutCommand(caller), CancellationToken.None);

        _db.Sessions.Rows[caller.SessionId].EndReason.ShouldBe(SessionEndReason.SignedOut);
        await ShouldFailAsync(() => RefreshAsync(pair.RefreshToken), AuthCodes.SessionRevoked);
        _db.Audit.Events.Last().Details["reason"].ShouldBe("signed_out");
    }

    [Fact]
    public async Task Sessions_are_listed_newest_first_with_the_current_one_marked()
    {
        var (_, _, laptop) = await SignedInAsync(IdentityFakes.Device(Guid.CreateVersion7()));
        _db.Time.Advance(TimeSpan.FromMinutes(1));
        var (_, _, phone) = await SignedInAsync();

        var list = await new ListSessionsHandler(_db.Sessions).HandleAsync(new ListSessionsQuery(laptop), CancellationToken.None);

        list.Select(s => s.Id).ShouldBe([phone.SessionId, laptop.SessionId]);
        list.Select(s => s.Current).ShouldBe([false, true]);
    }

    [Fact]
    public async Task A_user_can_revoke_their_own_session_but_another_users_is_not_found()
    {
        var (_, _, ali) = await SignedInAsync();
        var (_, _, aliLaptop) = await SignedInAsync(IdentityFakes.Device(Guid.CreateVersion7()));
        var sara = _db.AddAccount("sara@example.com");
        var saraPair = await _db.Login().HandleAsync(new LoginCommand("sara@example.com", Password, IdentityFakes.Device(Guid.CreateVersion7())), CancellationToken.None);
        var saraSession = _db.RefreshTokens.RowFor(saraPair.RefreshToken).SessionId;
        var revoke = new RevokeSessionHandler(_db, _db.Sessions, _db.Audit, _db.Time);

        await revoke.HandleAsync(new RevokeSessionCommand(ali, aliLaptop.SessionId), CancellationToken.None);

        _db.Sessions.Rows[aliLaptop.SessionId].EndReason.ShouldBe(SessionEndReason.UserRevoked);
        (await Should.ThrowAsync<NotFoundException>(() => revoke.HandleAsync(new RevokeSessionCommand(ali, saraSession), CancellationToken.None)))
            .Code.ShouldBe(RevokeSessionHandler.NotFound);
        await Should.ThrowAsync<NotFoundException>(() => revoke.HandleAsync(new RevokeSessionCommand(ali, aliLaptop.SessionId), CancellationToken.None));
        await Should.ThrowAsync<NotFoundException>(() => revoke.HandleAsync(new RevokeSessionCommand(ali, Guid.CreateVersion7()), CancellationToken.None));
        _db.Sessions.Rows[saraSession].IsActive.ShouldBeTrue();
        sara.ShouldNotBeNull();
    }

    [Fact]
    public async Task Revoking_the_others_keeps_the_current_session()
    {
        var (_, _, current) = await SignedInAsync();
        await SignedInAsync(IdentityFakes.Device(Guid.CreateVersion7()));
        await SignedInAsync(IdentityFakes.Device(Guid.CreateVersion7()));
        var handler = new RevokeOtherSessionsHandler(_db, _db.Sessions, _db.Audit, _db.Time);

        (await handler.HandleAsync(new RevokeOtherSessionsCommand(current), CancellationToken.None)).ShouldBe(2);
        (await handler.HandleAsync(new RevokeOtherSessionsCommand(current), CancellationToken.None)).ShouldBe(0);

        _db.Sessions.Rows.Values.Where(s => s.IsActive).ShouldHaveSingleItem().Id.ShouldBe(current.SessionId);
        _db.Audit.Events.Count(e => e.EventType == AuditEvents.SessionRevoked).ShouldBe(1);
    }

    [Fact]
    public async Task The_session_check_names_why_a_token_no_longer_works()
    {
        var (account, _, caller) = await SignedInAsync();
        var check = new CheckSessionHandler(_db.Sessions, _db.Accounts);
        Task<string?> CheckAsync(Caller who) => check.HandleAsync(new CheckSessionQuery(who), CancellationToken.None);

        (await CheckAsync(caller)).ShouldBeNull();
        (await CheckAsync(caller with { UserId = Guid.CreateVersion7() })).ShouldBe(AuthCodes.TokenInvalid);
        (await CheckAsync(caller with { SessionId = Guid.CreateVersion7() })).ShouldBe(AuthCodes.TokenInvalid);

        _db.Accounts.Rows[account.Id] = account with { DeactivatedAt = _db.Time.GetUtcNow() };
        (await CheckAsync(caller)).ShouldBe(AuthCodes.AccountDeactivated);
        _db.Accounts.Rows[account.Id] = account;

        await _db.Sessions.EndAsync(caller.SessionId, SessionEndReason.UserRevoked, _db.Time.GetUtcNow(), CancellationToken.None);
        (await CheckAsync(caller)).ShouldBe(AuthCodes.SessionRevoked);
    }

    [Fact]
    public async Task The_session_check_reports_a_session_ended_by_deactivation()
    {
        var (_, _, caller) = await SignedInAsync();
        await _db.Sessions.EndAsync(caller.SessionId, SessionEndReason.AccountDeactivated, _db.Time.GetUtcNow(), CancellationToken.None);

        (await new CheckSessionHandler(_db.Sessions, _db.Accounts).HandleAsync(new CheckSessionQuery(caller), CancellationToken.None))
            .ShouldBe(AuthCodes.AccountDeactivated);
    }

    [Fact]
    public async Task The_daily_job_purges_throttle_rows_idle_for_24_hours()
    {
        await _db.Throttle.SaveAsync([1], new LoginThrottleState(3, _db.Time.GetUtcNow()), CancellationToken.None);
        _db.Time.Advance(TimeSpan.FromHours(1));
        await _db.Throttle.SaveAsync([2], new LoginThrottleState(3, _db.Time.GetUtcNow()), CancellationToken.None);
        _db.Time.Advance(TimeSpan.FromHours(23).Add(TimeSpan.FromSeconds(1)));

        (await new PurgeLoginThrottleHandler(_db, _db.Throttle, _db.Time).HandleAsync(new PurgeLoginThrottleCommand(), CancellationToken.None))
            .ShouldBe(1);

        _db.Throttle.Rows.ShouldHaveSingleItem();
    }

    [Fact]
    public void Refresh_tokens_are_256_random_bits_and_stored_only_as_SHA_256()
    {
        var token = RefreshTokens.Create();

        token.Length.ShouldBe(43);
        RefreshTokens.Create().ShouldNotBe(token);
        RefreshTokens.Hash(token).Length.ShouldBe(32);
        SecurityStamps.Create().Length.ShouldBe(32);
    }
}
