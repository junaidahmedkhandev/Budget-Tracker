using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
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
        var notice = (await mail.WaitForAsync(oldEmail, 3, Cancel)).Select(m => m.Subject).ToList();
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
        var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, myEmail, phone)));

        await RequestChangeAsync(client, await IdentityHost.ReauthAsync(client, "change_email"), takenEmail);
        await host.DispatchOutboxAsync();

        (await mail.WaitForAsync(takenEmail, 2, Cancel)).Select(m => m.Subject).ShouldContain("Someone tried to use your email for another Budget Tracker account");
        var notice = (await mail.WaitForAsync(myEmail, 3, Cancel)).Single(m => m.Subject == "A change of your Budget Tracker email was requested");
        (await mail.GetAsync(notice.ID, Cancel)).Text.ShouldContain(takenEmail, Case.Insensitive);
        await using var db = host.Database();
        (await db.EmailChangeRequests.AnyAsync(Cancel)).ShouldBeFalse();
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
        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, gmail))).ShouldBe(userId, "the link still works until the inbox is proven again");

        // (a) Forgot password on the new address.
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email = newEmail }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, resetToken, _) = await IdentityHost.LinkAsync(mail, newEmail, "reset-password");
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = resetToken, newPassword = "the new address owner 4" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await InboxProvenAsync(host, userId)).ShouldBeNull("the link is gone");
        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, gmail))).ShouldNotBe(userId);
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
