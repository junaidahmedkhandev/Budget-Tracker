using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.Domain.Identity;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Changing the address on PostgreSQL and Mailpit, through the HTTP API (PLAN §10.2, ADR-0029): the
/// request, the confirm link to the new address, the notices, the 7-day revert, and what happens to Google
/// links (owner's review of push 3).
/// </summary>
public sealed class EmailChangeFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static string NewGmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@gmail.com";

    private static string AccessOf(JsonElement pair) => pair.GetProperty("accessToken").GetString()!;

    private static Guid UserIdOf(JsonElement pair) => pair.GetProperty("user").GetProperty("id").GetGuid();

    private static async Task<JsonElement> JsonAsync(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.OK, text);
        return JsonDocument.Parse(text).RootElement.Clone();
    }

    private static async Task RequestChangeAsync(HttpClient client, string reauthToken, string newEmail) =>
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", reauthToken, new { newEmail }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);

    private static async Task<string> GoogleReauthAsync(IdentityHost host, HttpClient client, string purpose, string sub, string email)
    {
        var response = await IdentityHost.ReauthResponseAsync(
            client, purpose, password: null, googleIdToken: host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), sub, email)));
        return (await JsonAsync(response)).GetProperty("reauthToken").GetString()!;
    }

    /// <summary>A Google sign-up with a Gmail address: verified, its link inbox-proven, no password.</summary>
    private static async Task<(Guid UserId, HttpClient Client, string Sub, string Gmail)> GmailAccountAsync(IdentityHost host)
    {
        var gmail = NewGmail();
        var sub = Guid.CreateVersion7().ToString("N");
        var phone = Guid.CreateVersion7();
        var pair = await JsonAsync(await host.GoogleSignInAsync(phone, sub, gmail));
        return (UserIdOf(pair), host.Authorized(phone, AccessOf(pair)), sub, gmail);
    }

    /// <summary>
    /// A signed-in, confirmed account at <paramref name="oldEmail"/> that moves to a new address and confirms it,
    /// so <paramref name="oldEmail"/> is reserved for its revert. Returns the account, its client and new address.
    /// </summary>
    internal static async Task<(Guid UserId, HttpClient Client, string NewEmail)> ChangeAwayAsync(IdentityHost host, MailServer mail, string oldEmail)
    {
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, oldEmail, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var newEmail = NewEmail("moved");
        await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), newEmail);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.DispatchOutboxAsync();
        return (userId, client, newEmail);
    }

    // The old address is reserved for the revert (owner's review of push 4, finding 1).

    [Fact]
    public async Task Registering_the_old_address_in_the_window_creates_nothing_and_the_revert_still_works()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("old");
        var (userId, _, _) = await ChangeAwayAsync(host, mail, oldEmail);

        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = oldEmail, password = "the attacker's password 2", locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);

        var (_, revertToken, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/revert", new { userId, token = revertToken }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await using var db = host.Database();
        (await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel)).Email.ShouldBe(oldEmail);
    }

    [Fact]
    public async Task A_Google_sign_up_with_the_reserved_Gmail_address_is_refused()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldGmail = NewGmail("old");
        await ChangeAwayAsync(host, mail, oldGmail);

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), Guid.CreateVersion7().ToString("N"), oldGmail), HttpStatusCode.Conflict, "auth_link_requires_sign_in");
    }

    [Fact]
    public async Task Another_accounts_change_to_the_reserved_address_gets_no_link_and_its_account_isnt_told()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("old");
        await ChangeAwayAsync(host, mail, oldEmail);
        var oldMails = (await mail.WaitForAsync(oldEmail, 3, Cancel)).Count;
        var phone = Guid.CreateVersion7();
        var otherEmail = NewEmail("other");
        var other = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, otherEmail, phone)));

        await RequestChangeAsync(other, await IdentityHost.ReauthAsync(other, "change_email"), oldEmail);
        await host.DispatchOutboxAsync();

        (await mail.WaitForAsync(otherEmail, 2, Cancel)).Select(m => m.Subject).ShouldContain("A change of your Budget Tracker email was requested");
        (await mail.ToAsync(oldEmail, Cancel)).Count.ShouldBe(oldMails, "no confirm link and no notice to the reserving account");
    }

    // Free and taken addresses look the same to the caller (owner's review of push 4, finding 2).

    [Fact]
    public async Task For_a_free_and_a_taken_address_the_caller_sees_the_same_answer_the_same_notice_and_the_same_effect_on_an_older_link()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var takenEmail = NewEmail("taken");
        await host.CreateVerifiedAccountAsync(mail, takenEmail);
        var notices = new List<string>();

        foreach (var second in new[] { NewEmail("free"), takenEmail })
        {
            var phone = Guid.CreateVersion7();
            var myEmail = NewEmail("me");
            var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, myEmail, phone)));
            var first = NewEmail("first");
            await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), first);
            await host.DispatchOutboxAsync();
            var (userId, firstToken, _) = await IdentityHost.LinkAsync(mail, first, "confirm-email");

            var response = await client.SendAsync(
                IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(client, "change_email"), new { newEmail = second }), Cancel);
            response.StatusCode.ShouldBe(HttpStatusCode.Accepted);
            (await response.Content.ReadAsStringAsync(Cancel)).ShouldBeEmpty();
            await host.DispatchOutboxAsync();

            await IdentityFlowTests.ShouldBeValidationAsync(
                await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token = firstToken }, Cancel), "token", "token_invalid");
            var summaries = await mail.WaitForAsync(myEmail, 3, Cancel);
            var notice = summaries.Where(m => m.Subject == "A change of your Budget Tracker email was requested").ToList();
            notice.Count.ShouldBe(2);
            var latest = (await Task.WhenAll(notice.Select(n => mail.GetAsync(n.ID, Cancel)))).Single(m => m.Text.Contains(second, StringComparison.Ordinal));
            notices.Add(latest.Text.Replace(second, "<ADDRESS>", StringComparison.Ordinal).Split('\n').Where(l => !l.Contains("PKT", StringComparison.Ordinal)).Aggregate((a, b) => a + "\n" + b));
        }

        notices[1].ShouldBe(notices[0], "the same notice apart from the time");
    }

    private static async Task<bool?> InboxProvenAsync(IdentityHost host, Guid userId)
    {
        await using var db = host.Database();
        return (await db.UserLogins.AsNoTracking().SingleOrDefaultAsync(l => l.UserId == userId, Cancel))?.InboxProven;
    }

    [Fact]
    public async Task A_change_is_confirmed_from_the_new_address_and_reverted_from_the_old_one()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("old");
        var newEmail = NewEmail("new");
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, oldEmail, phone);
        var userId = UserIdOf(pair);
        var client = host.Authorized(phone, AccessOf(pair));

        await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), newEmail);
        await host.DispatchOutboxAsync();
        var notice = (await mail.WaitForAsync(oldEmail, 2, Cancel)).Select(m => m.Subject).ToList();
        notice.ShouldContain("A change of your Budget Tracker email was requested");
        var (linkUser, confirmToken, confirmMessage) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");
        linkUser.ShouldBe(userId);
        confirmMessage.Subject.ShouldBe("Confirm your new email for Budget Tracker");

        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token = confirmToken }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await JsonAsync(await client.GetAsync("/v1/me", Cancel))).GetProperty("email").GetString().ShouldBe(newEmail);
        await host.LoginAsync(Guid.CreateVersion7(), newEmail);
        await host.DispatchOutboxAsync();
        var (_, revertToken, changedMessage) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        changedMessage.Subject.ShouldBe("Your Budget Tracker email address was changed");
        changedMessage.Text.ShouldContain(newEmail);

        // The old address says it wasn't them: the account comes back to it, with only a reset link as a way in.
        (await host.Browser().PostAsJsonAsync("/v1/me/email/revert", new { userId, token = revertToken }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await IdentityFlowTests.ShouldBeProblemAsync(await client.GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.LoginResponseAsync(Guid.CreateVersion7(), oldEmail), HttpStatusCode.Unauthorized, "auth_invalid_credentials");
        await host.DispatchOutboxAsync();
        var (resetUser, resetToken, _) = await IdentityHost.LinkAsync(mail, oldEmail, "reset-password");
        resetUser.ShouldBe(userId);
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = resetToken, newPassword = "the real owner again 5" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        UserIdOf(await host.LoginAsync(Guid.CreateVersion7(), oldEmail, "the real owner again 5")).ShouldBe(userId);
    }

    [Fact]
    public async Task A_taken_address_gets_202_its_owner_is_told_and_nothing_can_be_confirmed()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var takenEmail = NewEmail("taken");
        await host.CreateVerifiedAccountAsync(mail, takenEmail);
        var phone = Guid.CreateVersion7();
        var myEmail = NewEmail("me");
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, myEmail, phone);
        var client = host.Authorized(phone, AccessOf(pair));

        await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), takenEmail);
        await host.DispatchOutboxAsync();

        (await mail.WaitForAsync(takenEmail, 2, Cancel)).Select(m => m.Subject).ShouldContain("Someone tried to use your email for another Budget Tracker account");
        var notice = (await mail.WaitForAsync(myEmail, 2, Cancel)).Single(m => m.Subject == "A change of your Budget Tracker email was requested");
        (await mail.GetAsync(notice.ID, Cancel)).Text.ShouldContain(takenEmail, Case.Insensitive);

        // The request is written as for a free address (owner's review of push 4, fix 2), but the taken address
        // never gets its confirm link, so it can't be confirmed.
        await using var db = host.Database();
        var userId = UserIdOf(pair);
        (await db.EmailChangeRequests.SingleAsync(r => r.UserId == userId, Cancel)).NewEmail.ShouldBe(takenEmail);
        (await mail.ToAsync(takenEmail, Cancel)).Select(m => m.Subject).ShouldNotContain("Confirm your new email for Budget Tracker");
    }

    [Fact]
    public async Task The_current_address_is_400_and_an_unverified_account_is_403()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone)));

        await IdentityFlowTests.ShouldBeValidationAsync(
            await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(client, "change_email"), new { newEmail = email.ToUpperInvariant() }), Cancel),
            "newEmail", "email_unchanged");

        var other = Guid.CreateVersion7();
        var unverifiedEmail = NewEmail("unverified");
        (await host.App(other).PostAsJsonAsync("/v1/auth/register", new { email = unverifiedEmail, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var unverified = host.Authorized(other, AccessOf(await host.LoginAsync(other, unverifiedEmail)));
        await IdentityFlowTests.ShouldBeProblemAsync(
            await unverified.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(unverified, "change_email"), new { newEmail = NewEmail() }), Cancel),
            HttpStatusCode.Forbidden, "auth_email_not_verified");
    }

    [Fact]
    public async Task An_address_taken_before_the_confirm_is_409()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var newEmail = NewEmail("contested");
        await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), newEmail);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");

        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = newEmail, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token }, Cancel), HttpStatusCode.Conflict, "email_address_taken");
    }

    // The owner's review of push 3: after a change, the Google link's proof is for the old address.

    [Fact]
    public async Task After_a_change_a_proven_Gmail_link_still_signs_in_but_Forgot_password_on_the_new_address_removes_it()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var (userId, client, sub, gmail) = await GmailAccountAsync(host);
        (await InboxProvenAsync(host, userId)).ShouldBe(true);
        var newEmail = NewEmail("moved");

        await RequestChangeAsync(client, await GoogleReauthAsync(host, client, "change_email", sub, gmail), newEmail);
        await host.DispatchOutboxAsync();
        var (_, token, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await InboxProvenAsync(host, userId)).ShouldBe(false);
        (await JsonAsync(await client.GetAsync("/v1/me", Cancel))).GetProperty("providers").EnumerateArray().ShouldHaveSingleItem()
            .GetProperty("inboxProven").GetBoolean().ShouldBeFalse("GET /v1/me says so, so the app warns before a password change (B1)");
        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, gmail))).ShouldBe(userId, "the link still works until the inbox is proven again");

        // (a) Forgot password on the new address.
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email = newEmail }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, resetToken, _) = await IdentityHost.LinkAsync(mail, newEmail, "reset-password");
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = resetToken, newPassword = "the new address owner 4" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await InboxProvenAsync(host, userId)).ShouldBeNull("the link is gone");

        // Without the link, this Google account would be a sign-up with the old Gmail address. That address is
        // reserved for this account's 7-day revert (ADR-0029, owner's review of push 4, fix 1), so nobody gets it.
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, gmail), HttpStatusCode.Conflict, "auth_link_requires_sign_in");
        await using var db = host.Database();
        var normalized = EmailAddresses.Normalize(gmail);
        (await db.Users.CountAsync(u => u.NormalizedEmail == normalized, Cancel)).ShouldBe(0, "no account was created with the reserved address");
    }

    [Fact]
    public async Task After_a_change_a_password_change_removes_the_Gmail_link_and_names_it()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var (userId, client, sub, gmail) = await GmailAccountAsync(host);
        var newEmail = NewEmail("moved");
        await RequestChangeAsync(client, await GoogleReauthAsync(host, client, "change_email", sub, gmail), newEmail);
        await host.DispatchOutboxAsync();
        var (_, token, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        // (b) The password is added from the signed-in session (a Google re-auth: the link is still there).
        var result = await JsonAsync(await client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", await GoogleReauthAsync(host, client, "change_password", sub, gmail), new { newPassword = "a first password 6" }),
            Cancel));

        var removed = result.GetProperty("removedSignInMethods").EnumerateArray().ShouldHaveSingleItem();
        (removed.GetProperty("provider").GetString(), removed.GetProperty("displayName").GetString()).ShouldBe(("google", gmail));
        (await InboxProvenAsync(host, userId)).ShouldBeNull();
    }

    [Fact]
    public async Task A_confirm_carrying_the_same_accounts_access_token_leaves_the_links_unproven()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var (userId, client, sub, gmail) = await GmailAccountAsync(host);
        var newEmail = NewEmail("moved");
        await RequestChangeAsync(client, await GoogleReauthAsync(host, client, "change_email", sub, gmail), newEmail);
        await host.DispatchOutboxAsync();
        var (_, token, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");

        (await client.PostAsJsonAsync("/v1/me/email/confirm", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await InboxProvenAsync(host, userId)).ShouldBe(false);
    }
}
