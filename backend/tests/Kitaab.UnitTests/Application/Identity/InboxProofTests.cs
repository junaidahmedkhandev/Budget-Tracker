using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// Google links and proof of the inbox (PLAN §10.2, owner's review of 2B1 push 2): proving the inbox through
/// an emailed link removes the links made without that proof; a signed-in verify proves them; a signed-out
/// verify can't verify an account made through Google without authority.
/// </summary>
public sealed class InboxProofTests
{
    private const string Address = "ali@example.com"; // Google isn't authoritative for example.com

    private readonly IdentityFakes _db = new();

    private Task<TokenPair> GoogleAsync(string sub = "old-owner-sub", string email = Address) =>
        _db.GoogleSignIn().HandleAsync(new GoogleSignInCommand(FakeGoogle.Token(sub, email), IdentityFakes.Device(), null), CancellationToken.None);

    private async Task<string> LinkAsync(EmailLinkKind kind, Guid userId) =>
        (await new IdentityEmailContent(_db.Accounts, _db.Sessions, _db.LinkTokens, _db.Time).CreateLinkTokenAsync(kind, userId, CancellationToken.None))!;

    private Caller CallerOf(TokenPair pair) => new(pair.User.Id, _db.RefreshTokens.RowFor(pair.RefreshToken).SessionId);

    private Task<Done> ResetAsync(Guid userId, string token) =>
        _db.ResetPassword().HandleAsync(new ResetPasswordCommand(userId, token, "the inbox owner's password 1"), CancellationToken.None);

    [Fact]
    public async Task A_reset_removes_the_unproven_Google_link_and_ends_its_sessions_the_reverse_takeover()
    {
        // The old owner of the address signs up with Google (no authority: unproven).
        var oldOwner = await GoogleAsync();
        var userId = oldOwner.User.Id;

        // The inbox's current owner uses Forgot password.
        await ResetAsync(userId, await LinkAsync(EmailLinkKind.ResetPassword, userId));

        _db.Logins.Rows.ShouldBeEmpty();
        _db.Sessions.Rows[CallerOf(oldOwner).SessionId].IsActive.ShouldBeFalse();
        _db.Audit.Events.Last().Details["google_links_removed"].ShouldBe("1");

        // The old owner's Google account now meets an existing account it has no authority for.
        (await Should.ThrowAsync<ConflictException>(() => GoogleAsync())).Code.ShouldBe(AuthCodes.LinkRequiresSignIn);
    }

    [Fact]
    public async Task A_reset_keeps_a_proven_link()
    {
        var pair = await GoogleAsync(email: "ali@gmail.com");
        var userId = pair.User.Id;

        await ResetAsync(userId, await LinkAsync(EmailLinkKind.ResetPassword, userId));

        _db.Logins.Rows.ShouldHaveSingleItem().InboxProven.ShouldBeTrue();
        _db.Audit.Events.Last().Details["google_links_removed"].ShouldBe("0");
    }

    [Fact]
    public async Task A_signed_out_verify_of_an_account_made_through_Google_without_authority_doesnt_verify_and_the_link_stays_usable()
    {
        var pair = await GoogleAsync();
        var userId = pair.User.Id;
        var stamp = _db.Accounts.Rows[userId].SecurityStamp;
        var token = await LinkAsync(EmailLinkKind.VerifyEmail, userId);

        // The inbox's current owner clicks an email they didn't ask for, on the website.
        var error = await Should.ThrowAsync<DomainRuleException>(() =>
            _db.VerifyEmail().HandleAsync(new VerifyEmailCommand(userId, token, SignedIn: null), CancellationToken.None));

        error.Code.ShouldBe(IdentityErrorCodes.VerifyRequiresSignIn);
        error.Field.ShouldBe("token");
        _db.Accounts.Rows[userId].EmailConfirmed.ShouldBeFalse();
        _db.Accounts.Rows[userId].SecurityStamp.ShouldBe(stamp, "the link isn't spent");
        _db.Logins.Rows.Single().InboxProven.ShouldBeFalse();

        // Signed in as someone else counts as signed out.
        var someoneElse = new Caller(Guid.CreateVersion7(), Guid.CreateVersion7());
        await Should.ThrowAsync<DomainRuleException>(() =>
            _db.VerifyEmail().HandleAsync(new VerifyEmailCommand(userId, token, someoneElse), CancellationToken.None));

        // The same link, opened in the app signed in to this account, verifies and proves the link.
        await _db.VerifyEmail().HandleAsync(new VerifyEmailCommand(userId, token, CallerOf(pair)), CancellationToken.None);

        _db.Accounts.Rows[userId].EmailConfirmed.ShouldBeTrue();
        _db.Logins.Rows.Single().InboxProven.ShouldBeTrue();
    }

    [Fact]
    public async Task Once_proven_by_a_signed_in_verify_the_link_survives_a_later_reset()
    {
        var pair = await GoogleAsync();
        var userId = pair.User.Id;
        await _db.VerifyEmail().HandleAsync(new VerifyEmailCommand(userId, await LinkAsync(EmailLinkKind.VerifyEmail, userId), CallerOf(pair)), CancellationToken.None);

        await ResetAsync(userId, await LinkAsync(EmailLinkKind.ResetPassword, userId));

        _db.Logins.Rows.ShouldHaveSingleItem();
    }

    [Fact]
    public async Task A_signed_out_verify_still_works_for_accounts_without_an_unproven_link()
    {
        // A registration (no Google link): 2A's rule, verified from the website, password still unconfirmed.
        var registered = _db.AddAccount(confirmed: false, passwordUnconfirmed: true);
        await _db.VerifyEmail().HandleAsync(
            new VerifyEmailCommand(registered.Id, await LinkAsync(EmailLinkKind.VerifyEmail, registered.Id), SignedIn: null), CancellationToken.None);
        _db.Accounts.Rows[registered.Id].EmailConfirmed.ShouldBeTrue();

        // An already-verified account with an unproven link (a later /v1/me/google): nothing is unlocked by
        // the click, so it's left alone.
        var verified = _db.AddAccount("bilal@example.com");
        _db.Logins.Add(verified.Id, GoogleLinking.Provider, "some-sub", inboxProven: false);
        await _db.VerifyEmail().HandleAsync(
            new VerifyEmailCommand(verified.Id, await LinkAsync(EmailLinkKind.VerifyEmail, verified.Id), SignedIn: null), CancellationToken.None);
        _db.Logins.Rows.Single(l => l.UserId == verified.Id).InboxProven.ShouldBeFalse("a signed-out verify proves nothing about the link");
    }

    [Fact]
    public async Task Resend_sends_the_in_app_variant_to_an_account_made_through_Google_without_authority()
    {
        var pair = await GoogleAsync();
        var registered = _db.AddAccount("bilal@example.com", confirmed: false);
        _db.Outbox.Messages.Clear();

        await _db.ResendVerification().HandleAsync(new ResendVerificationCommand(Address), CancellationToken.None);
        await _db.ResendVerification().HandleAsync(new ResendVerificationCommand("bilal@example.com"), CancellationToken.None);

        _db.Outbox.Messages.ShouldBe(
        [
            new EmailMessage(EmailMessageType.VerifyEmailInApp, pair.User.Id),
            new EmailMessage(EmailMessageType.VerifyEmail, registered.Id),
        ]);
    }
}
