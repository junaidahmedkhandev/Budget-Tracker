using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>Re-authentication (PLAN §10.2, ADR-0028) against the in-memory stores.</summary>
public sealed class ReauthHandlerTests
{
    private const string Password = "correct horse 42";

    private readonly IdentityFakes _db = new();

    private async Task<(Account Account, Caller Caller)> SignedInAsync(string email = "ali@example.com", string? password = Password)
    {
        var account = _db.AddAccount(email, password: password);
        var pair = await SignIn.StartSessionAsync(
            account, IdentityFakes.Device(), _db.Sessions, _db.RefreshTokens, _db.AccessTokens, _db.Outbox, _db.Audit, _db.Time.GetUtcNow(), CancellationToken.None);
        return (account, new Caller(account.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId));
    }

    private Task<ReauthResult> ReauthAsync(Caller caller, string purpose = "change_password", string? password = Password, string? googleIdToken = null) =>
        _db.Reauth().HandleAsync(new ReauthCommand(caller, purpose, password, googleIdToken), CancellationToken.None);

    [Fact]
    public async Task The_right_password_gives_a_five_minute_token_for_this_user_session_and_purpose()
    {
        var (account, caller) = await SignedInAsync();

        var result = await ReauthAsync(caller, "delete_account");

        var grant = _db.ReauthTokens.Issued[result.ReauthToken];
        grant.ShouldBe(grant with { UserId = account.Id, SessionId = caller.SessionId, Purpose = ReauthPurpose.DeleteAccount });
        result.ExpiresAt.ShouldBe(_db.Time.GetUtcNow() + TimeSpan.FromMinutes(5));
        _db.Audit.Events.Last().EventType.ShouldBe(AuditEvents.ReauthSucceeded);
        _db.Audit.Events.Last().Details["purpose"].ShouldBe("delete_account");
        _db.Hashing.Acquired.ShouldBe(1, "one PBKDF2 slot, as for sign-in");
    }

    [Fact]
    public async Task A_wrong_password_counts_toward_the_addresss_delay_without_the_known_device_exemption()
    {
        var (account, caller) = await SignedInAsync();

        // The device has an active session for this account, which would skip the delay at sign-in. The
        // session's own count is cleared each time so only the address's delay is tested here.
        for (var attempt = 1; attempt <= LoginThrottle.FreeFailures + 1; attempt++)
        {
            (await Should.ThrowAsync<AuthenticationFailedException>(() => ReauthAsync(caller, password: "a wrong guess " + attempt)))
                .Code.ShouldBe(AuthCodes.InvalidCredentials);
            _db.Sessions.ReauthFailures.Clear();
        }

        _db.Throttle.For(account.Email)!.Failures.ShouldBe(LoginThrottle.FreeFailures + 1);

        // The delay now applies to this caller too: 429, and the password isn't checked.
        var verifications = _db.Hashing.Verifications;
        await Should.ThrowAsync<RateLimitedException>(() => ReauthAsync(caller));
        _db.Hashing.Verifications.ShouldBe(verifications);
    }

    [Fact]
    public async Task The_fifth_wrong_password_on_a_session_ends_it()
    {
        var (_, caller) = await SignedInAsync();

        for (var attempt = 1; attempt < Reauth.MaxFailuresPerSession; attempt++)
        {
            _db.Throttle.Rows.Clear(); // only the session's count matters here, not the address's delay
            (await Should.ThrowAsync<AuthenticationFailedException>(() => ReauthAsync(caller, password: "wrong " + attempt))).Code.ShouldBe(AuthCodes.InvalidCredentials);
            _db.Sessions.Rows[caller.SessionId].IsActive.ShouldBeTrue();
        }

        _db.Throttle.Rows.Clear();
        (await Should.ThrowAsync<AuthenticationFailedException>(() => ReauthAsync(caller, password: "wrong 5"))).Code.ShouldBe(AuthCodes.SessionRevoked);

        var session = _db.Sessions.Rows[caller.SessionId];
        session.IsActive.ShouldBeFalse();
        session.EndReason.ShouldBe(SessionEndReason.ReauthFailed);
        Sessions.EndedNormally(SessionEndReason.ReauthFailed).ShouldBeFalse("that device now gets the login delay too");
        _db.Audit.Events.Last().Details["session_ended"].ShouldBe("true");
    }

    [Fact]
    public async Task A_success_clears_the_sessions_count_and_the_addresss_delay()
    {
        var (account, caller) = await SignedInAsync();
        await Should.ThrowAsync<AuthenticationFailedException>(() => ReauthAsync(caller, password: "wrong"));
        _db.Sessions.ReauthFailures[caller.SessionId].ShouldBe(1);

        await ReauthAsync(caller);

        _db.Sessions.ReauthFailures.ShouldNotContainKey(caller.SessionId);
        _db.Throttle.For(account.Email).ShouldBeNull();
    }

    [Fact]
    public async Task An_account_without_a_password_runs_the_dummy_check_and_fails_like_a_wrong_password()
    {
        var (_, caller) = await SignedInAsync(password: null);

        (await Should.ThrowAsync<AuthenticationFailedException>(() => ReauthAsync(caller, password: "anything at all"))).Code.ShouldBe(AuthCodes.InvalidCredentials);

        _db.Hashing.Verifications.ShouldBe(1);
        _db.Sessions.ReauthFailures[caller.SessionId].ShouldBe(1);
    }

    [Fact]
    public async Task Google_re_auth_needs_the_sub_linked_to_this_account_and_counts_nothing()
    {
        var (account, caller) = await SignedInAsync();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "linked-sub", inboxProven: true);

        var result = await ReauthAsync(caller, "unlink_google", password: null, googleIdToken: FakeGoogle.Token("linked-sub", "anything@gmail.com"));
        _db.ReauthTokens.Issued[result.ReauthToken].Purpose.ShouldBe(ReauthPurpose.UnlinkGoogle);

        (await Should.ThrowAsync<AuthenticationFailedException>(() =>
                ReauthAsync(caller, "change_password", password: null, googleIdToken: FakeGoogle.Token("someone-else", account.Email))))
            .Code.ShouldBe(AuthCodes.InvalidCredentials);
        _db.Sessions.ReauthFailures.ShouldNotContainKey(caller.SessionId);
        _db.Throttle.Claims.ShouldBe(0);
    }

    [Fact]
    public async Task Linking_Google_needs_the_password()
    {
        var (account, caller) = await SignedInAsync();
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "linked-sub", inboxProven: true);

        var error = await Should.ThrowAsync<DomainRuleException>(() =>
            ReauthAsync(caller, "link_google", password: null, googleIdToken: FakeGoogle.Token("linked-sub", "a@gmail.com")));

        error.Code.ShouldBe(IdentityErrorCodes.ReauthPasswordRequired);
        error.Field.ShouldBe("googleIdToken");
        _db.Google.Validations.ShouldBe(0);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("delete_book")]
    [InlineData("CHANGE_PASSWORD")]
    public async Task An_unknown_purpose_is_400(string? purpose)
    {
        var (_, caller) = await SignedInAsync();

        (await Should.ThrowAsync<DomainRuleException>(() => ReauthAsync(caller, purpose!))).Code.ShouldBe(IdentityErrorCodes.PurposeInvalid);
        _db.Hashing.Acquired.ShouldBe(0);
    }

    [Fact]
    public async Task Exactly_one_credential_is_required()
    {
        var (_, caller) = await SignedInAsync();

        (await Should.ThrowAsync<DomainRuleException>(() => ReauthAsync(caller, password: null))).Code.ShouldBe(IdentityErrorCodes.ReauthOneCredential);
        (await Should.ThrowAsync<DomainRuleException>(() => ReauthAsync(caller, googleIdToken: FakeGoogle.Token("s", "a@gmail.com"))))
            .Code.ShouldBe(IdentityErrorCodes.ReauthOneCredential);
    }

    [Fact]
    public async Task A_reauth_token_is_spent_once_only_by_its_own_user_session_and_purpose_and_never_after_it_expires()
    {
        var (_, caller) = await SignedInAsync();
        var grant = _db.ReauthTokens.Issued[(await ReauthAsync(caller)).ReauthToken];
        var now = _db.Time.GetUtcNow();

        async Task<bool> SpendAsync(ReauthGrant? g, Caller c, ReauthPurpose purpose, DateTimeOffset at)
        {
            await using var transaction = await _db.BeginAsync(CancellationToken.None);
            try
            {
                await ReauthUse.ConsumeAsync(_db.UsedReauth, g, c, purpose, at, CancellationToken.None);
                await transaction.CommitAsync(CancellationToken.None);
                return true;
            }
            catch (ForbiddenException forbidden) when (forbidden.Code == AuthCodes.ReauthRequired)
            {
                return false;
            }
        }

        (await SpendAsync(null, caller, ReauthPurpose.ChangePassword, now)).ShouldBeFalse("missing");
        (await SpendAsync(grant, caller, ReauthPurpose.DeleteAccount, now)).ShouldBeFalse("another purpose");
        (await SpendAsync(grant, caller with { SessionId = Guid.CreateVersion7() }, ReauthPurpose.ChangePassword, now)).ShouldBeFalse("another session");
        (await SpendAsync(grant, caller with { UserId = Guid.CreateVersion7() }, ReauthPurpose.ChangePassword, now)).ShouldBeFalse("another user");
        (await SpendAsync(grant, caller, ReauthPurpose.ChangePassword, grant.ExpiresAt.AddSeconds(1))).ShouldBeFalse("expired");
        (await SpendAsync(grant, caller, ReauthPurpose.ChangePassword, now)).ShouldBeTrue();
        (await SpendAsync(grant, caller, ReauthPurpose.ChangePassword, now)).ShouldBeFalse("already used");
    }
}
