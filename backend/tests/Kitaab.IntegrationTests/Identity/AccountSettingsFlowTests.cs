using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.Domain.Identity;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// 2B1 push 3 on PostgreSQL and Mailpit, through the HTTP API: re-authentication (ADR-0028), /v1/me, the
/// password change, and linking or unlinking Google while signed in, with the back doors from the owner's
/// review of push 2 tested end to end.
/// </summary>
public sealed class AccountSettingsFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static string NewGmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@gmail.com";

    private static string AccessOf(JsonElement pair) => pair.GetProperty("accessToken").GetString()!;

    private static Guid UserIdOf(JsonElement pair) => pair.GetProperty("user").GetProperty("id").GetGuid();

    private static async Task<JsonElement> JsonAsync(HttpResponseMessage response, HttpStatusCode status = HttpStatusCode.OK)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(status, text);
        return JsonDocument.Parse(text).RootElement.Clone();
    }

    private static Task<HttpResponseMessage> ChangePasswordAsync(HttpClient client, string? reauthToken, string newPassword = "a brand new passphrase 7") =>
        client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", reauthToken, new { newPassword }), Cancel);

    private static Task<HttpResponseMessage> LinkGoogleAsync(IdentityHost host, HttpClient client, string? reauthToken, string sub, string email) =>
        client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/google", reauthToken, new { idToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), sub, email)) }),
            Cancel);

    // Re-authentication.

    [Fact]
    public async Task A_reauth_token_and_an_access_token_are_never_accepted_as_each_other()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var reauth = await IdentityHost.ReauthAsync(client, "change_password");

        // A reauthToken as the bearer token.
        await IdentityFlowTests.ShouldBeProblemAsync(await host.Authorized(phone, reauth).GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_token_invalid");

        // An access token in X-Reauth-Token.
        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, AccessOf(pair)), HttpStatusCode.Forbidden, "auth_reauth_required");
    }

    [Fact]
    public async Task Every_bad_reauth_token_is_403_and_a_good_one_works_once()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var email = NewEmail();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var laptop = Guid.CreateVersion7();
        var laptopClient = host.Authorized(laptop, AccessOf(await host.LoginAsync(laptop, email)));
        var other = Guid.CreateVersion7();
        var otherClient = host.Authorized(other, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail("other"), other)));

        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, null), HttpStatusCode.Forbidden, "auth_reauth_required");
        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, "not-a-token"), HttpStatusCode.Forbidden, "auth_reauth_required");
        await IdentityFlowTests.ShouldBeProblemAsync(
            await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(client, "delete_account")), HttpStatusCode.Forbidden, "auth_reauth_required");
        await IdentityFlowTests.ShouldBeProblemAsync(
            await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(laptopClient, "change_password")), HttpStatusCode.Forbidden, "auth_reauth_required");
        await IdentityFlowTests.ShouldBeProblemAsync(
            await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(otherClient, "change_password")), HttpStatusCode.Forbidden, "auth_reauth_required");

        var expiring = await IdentityHost.ReauthAsync(client, "change_password");
        host.Time.Advance(TimeSpan.FromMinutes(5) + TimeSpan.FromSeconds(1));
        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, expiring), HttpStatusCode.Forbidden, "auth_reauth_required");

        // A fresh access token after the clock moved, then a good token: once only.
        client = host.Authorized(phone, AccessOf(await host.LoginAsync(phone, email)));
        var good = await IdentityHost.ReauthAsync(client, "change_password");
        await JsonAsync(await ChangePasswordAsync(client, good));
        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, good, "yet another passphrase 8"), HttpStatusCode.Forbidden, "auth_reauth_required");
    }

    [Fact]
    public async Task The_fifth_wrong_re_auth_password_ends_the_session()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone);
        var client = host.Authorized(phone, AccessOf(pair));

        for (var attempt = 1; attempt <= Reauth.MaxFailuresPerSession; attempt++)
        {
            // Past the free failures the address's delay applies; wait it out so each guess is checked.
            host.Time.Advance(LoginThrottle.MaxDelay);
            var response = await IdentityHost.ReauthResponseAsync(client, "change_password", "a wrong guess " + attempt);
            await IdentityFlowTests.ShouldBeProblemAsync(
                response, HttpStatusCode.Unauthorized, attempt < Reauth.MaxFailuresPerSession ? "auth_invalid_credentials" : "auth_session_revoked");
        }

        await IdentityFlowTests.ShouldBeProblemAsync(await client.GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await using var db = host.Database();
        var session = await db.Sessions.AsNoTracking().SingleAsync(s => s.UserId == UserIdOf(pair), Cancel);
        session.RevokeReason.ShouldBe("reauth_failed");
        session.ReauthFailures.ShouldBe(Reauth.MaxFailuresPerSession);
    }

    [Fact]
    public async Task During_the_addresss_delay_re_auth_is_429_even_from_a_signed_in_device()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var email = NewEmail();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);

        // Five wrong sign-ins from a stranger's device start the delay for the address.
        for (var attempt = 1; attempt <= LoginThrottle.FreeFailures + 1; attempt++)
        {
            await host.LoginResponseAsync(Guid.CreateVersion7(), email, "a stranger's guess " + attempt);
        }

        var response = await IdentityHost.ReauthResponseAsync(host.Authorized(phone, AccessOf(pair)), "change_password");
        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.TooManyRequests, "rate_limited");
        response.Headers.RetryAfter.ShouldNotBeNull();
    }

    // /v1/me.

    [Fact]
    public async Task Me_shows_the_account_and_patch_changes_the_language()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var email = NewEmail();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));

        var me = await JsonAsync(await client.GetAsync("/v1/me", Cancel));
        me.GetProperty("id").GetGuid().ShouldBe(UserIdOf(pair));
        me.GetProperty("email").GetString().ShouldBe(email);
        me.GetProperty("emailVerified").GetBoolean().ShouldBeTrue();
        me.GetProperty("hasPassword").GetBoolean().ShouldBeTrue();
        me.GetProperty("providers").EnumerateArray().Select(p => p.GetProperty("provider").GetString()).ShouldBe(["password"]);

        var patched = await JsonAsync(await client.PatchAsJsonAsync("/v1/me", new { locale = "ur" }, Cancel));
        patched.GetProperty("locale").GetString().ShouldBe("ur");
        await IdentityFlowTests.ShouldBeValidationAsync(await client.PatchAsJsonAsync("/v1/me", new { locale = "fr" }, Cancel), "locale", "locale_invalid");
    }

    [Fact]
    public async Task An_unverified_account_cant_change_its_password_but_can_re_auth()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var email = NewEmail();
        (await host.App(phone).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var client = host.Authorized(phone, AccessOf(await host.LoginAsync(phone, email)));

        var reauth = await IdentityHost.ReauthAsync(client, "change_password");
        await IdentityFlowTests.ShouldBeProblemAsync(await ChangePasswordAsync(client, reauth), HttpStatusCode.Forbidden, "auth_email_not_verified");
    }

    // The password change.

    [Fact]
    public async Task Changing_the_password_keeps_this_device_signs_out_the_others_and_sends_the_security_email()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var email = NewEmail();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var laptop = Guid.CreateVersion7();
        var laptopPair = await host.LoginAsync(laptop, email);

        var result = await JsonAsync(await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(client, "change_password")));

        result.GetProperty("removedSignInMethods").GetArrayLength().ShouldBe(0);
        (await client.GetAsync("/v1/me", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.Authorized(laptop, AccessOf(laptopPair)).GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await host.LoginAsync(Guid.CreateVersion7(), email, "a brand new passphrase 7");
        await host.DispatchOutboxAsync();
        (await mail.ToAsync(email, Cancel)).Select(m => m.Subject).ShouldContain("Your Budget Tracker password was changed");
    }

    // The back doors (owner's review of push 2), end to end.

    [Fact]
    public async Task Back_door_1_a_Google_account_linked_with_a_stolen_session_and_password_is_gone_after_the_owner_changes_the_password()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var ownerPhone = Guid.CreateVersion7();
        var owner = await host.CreateSignedInConfirmedAccountAsync(mail, email, ownerPhone);
        var userId = UserIdOf(owner);

        // The thief has the password and a session of their own, and links their own Google account.
        var thiefPhone = Guid.CreateVersion7();
        var thief = host.Authorized(thiefPhone, AccessOf(await host.LoginAsync(thiefPhone, email)));
        var thiefSub = Guid.CreateVersion7().ToString("N");
        var thiefGoogle = NewGmail("thief");
        (await LinkGoogleAsync(host, thief, await IdentityHost.ReauthAsync(thief, "link_google"), thiefSub, thiefGoogle)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), thiefSub, thiefGoogle))).ShouldBe(userId, "the back door works until the owner acts");

        // The owner changes the password.
        var ownerClient = host.Authorized(ownerPhone, AccessOf(owner));
        var result = await JsonAsync(await ChangePasswordAsync(ownerClient, await IdentityHost.ReauthAsync(ownerClient, "change_password")));

        var removed = result.GetProperty("removedSignInMethods").EnumerateArray().ShouldHaveSingleItem();
        removed.GetProperty("provider").GetString().ShouldBe("google");
        removed.GetProperty("displayName").GetString().ShouldBe(thiefGoogle);

        // The thief's Google account can no longer sign in to the account, and their session is gone.
        var after = await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), thiefSub, thiefGoogle));
        UserIdOf(after).ShouldNotBe(userId);
        after.GetProperty("isNewAccount").GetBoolean().ShouldBeTrue("at most an empty account of their own");
        await IdentityFlowTests.ShouldBeProblemAsync(await thief.GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await using var db = host.Database();
        (await db.UserLogins.AnyAsync(l => l.UserId == userId, Cancel)).ShouldBeFalse();
    }

    [Fact]
    public async Task Back_door_2_a_Google_account_linked_by_someone_who_knows_the_password_is_gone_after_Forgot_password()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var owner = await host.CreateSignedInConfirmedAccountAsync(mail, email, Guid.CreateVersion7());
        var userId = UserIdOf(owner);

        var intruderPhone = Guid.CreateVersion7();
        var intruder = host.Authorized(intruderPhone, AccessOf(await host.LoginAsync(intruderPhone, email)));
        var intruderSub = Guid.CreateVersion7().ToString("N");
        var intruderGoogle = NewGmail("intruder");
        (await LinkGoogleAsync(host, intruder, await IdentityHost.ReauthAsync(intruder, "link_google"), intruderSub, intruderGoogle)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        // The owner uses Forgot password.
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "the owner's own password 3" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await using (var db = host.Database())
        {
            (await db.UserLogins.AnyAsync(l => l.UserId == userId, Cancel)).ShouldBeFalse();
        }

        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), intruderSub, intruderGoogle))).ShouldNotBe(userId);
        await IdentityFlowTests.ShouldBeProblemAsync(await intruder.GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
    }

    // Linking and unlinking while signed in.

    [Fact]
    public async Task Linking_ones_own_Gmail_address_is_proven_and_survives_a_password_change()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewGmail();
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var sub = Guid.CreateVersion7().ToString("N");

        (await LinkGoogleAsync(host, client, await IdentityHost.ReauthAsync(client, "link_google"), sub, email)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        var result = await JsonAsync(await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(client, "change_password")));

        result.GetProperty("removedSignInMethods").GetArrayLength().ShouldBe(0);
        UserIdOf(await JsonAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email))).ShouldBe(UserIdOf(pair));
        var me = await JsonAsync(await client.GetAsync("/v1/me", Cancel));
        me.GetProperty("providers").EnumerateArray().Select(p => (p.GetProperty("provider").GetString(), p.GetProperty("inboxProven").GetBoolean()))
            .ShouldBe([("password", false), ("google", true)]);
    }

    [Fact]
    public async Task Me_says_a_Google_link_for_another_address_is_not_inbox_proven_so_the_app_can_warn_before_a_password_change()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var otherGmail = NewGmail("personal");
        (await LinkGoogleAsync(host, client, await IdentityHost.ReauthAsync(client, "link_google"), Guid.CreateVersion7().ToString("N"), otherGmail))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        var google = (await JsonAsync(await client.GetAsync("/v1/me", Cancel))).GetProperty("providers").EnumerateArray()
            .Single(p => p.GetProperty("provider").GetString() == "google");
        (google.GetProperty("displayName").GetString(), google.GetProperty("inboxProven").GetBoolean()).ShouldBe((otherGmail, false));

        var removed = (await JsonAsync(await ChangePasswordAsync(client, await IdentityHost.ReauthAsync(client, "change_password"))))
            .GetProperty("removedSignInMethods").EnumerateArray().ShouldHaveSingleItem();
        (removed.GetProperty("displayName").GetString(), removed.GetProperty("inboxProven").GetBoolean())
            .ShouldBe((otherGmail, false), "what the warning named is what went");
    }

    [Fact]
    public async Task Linking_needs_a_password_re_auth_not_a_Google_one()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone);
        var idToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), "some-sub", NewGmail()));

        await IdentityFlowTests.ShouldBeValidationAsync(
            await IdentityHost.ReauthResponseAsync(host.Authorized(phone, AccessOf(pair)), "link_google", password: null, googleIdToken: idToken),
            "googleIdToken", "reauth_password_required");
    }

    [Fact]
    public async Task Unlinking_signs_out_the_other_devices_and_the_only_way_in_cant_be_removed()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        var sub = Guid.CreateVersion7().ToString("N");
        var google = NewGmail("linked");
        (await LinkGoogleAsync(host, client, await IdentityHost.ReauthAsync(client, "link_google"), sub, google)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        var googleDevice = Guid.CreateVersion7();
        var googlePair = await JsonAsync(await host.GoogleSignInAsync(googleDevice, sub, google));

        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me/google", await IdentityHost.ReauthAsync(client, "unlink_google")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.Authorized(googleDevice, AccessOf(googlePair)).GetAsync("/v1/me", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await host.DispatchOutboxAsync();
        (await mail.ToAsync(email, Cancel)).Select(m => m.Subject).ShouldContain("Google sign-in was removed from your Budget Tracker account");

        // A Google-only account (Gmail, authoritative) can't remove its only way in; a Google re-auth is fine for unlinking.
        var gmail = NewGmail("only");
        var onlySub = Guid.CreateVersion7().ToString("N");
        var onlyPhone = Guid.CreateVersion7();
        var only = host.Authorized(onlyPhone, AccessOf(await JsonAsync(await host.GoogleSignInAsync(onlyPhone, onlySub, gmail))));
        var googleReauth = await JsonAsync(await IdentityHost.ReauthResponseAsync(
            only, "unlink_google", password: null, googleIdToken: host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), onlySub, gmail))));
        await IdentityFlowTests.ShouldBeProblemAsync(
            await only.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me/google", googleReauth.GetProperty("reauthToken").GetString()), Cancel),
            HttpStatusCode.Conflict, "auth_last_sign_in_method");
    }

    // Owner's review of push 2b, item 1: without authority, nothing about an existing account is revealed.

    [Fact]
    public async Task Without_authority_a_deactivated_account_or_one_linked_elsewhere_gets_auth_link_requires_sign_in()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);

        var deactivatedEmail = NewEmail("gone");
        var deactivatedId = await host.CreateVerifiedAccountAsync(mail, deactivatedEmail);
        await using (var db = host.Database())
        {
            var at = host.Time.GetUtcNow();
            await db.Users.Where(u => u.Id == deactivatedId).ExecuteUpdateAsync(set => set.SetProperty(u => u.DeactivatedAt, at), Cancel);
        }

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), Guid.CreateVersion7().ToString("N"), deactivatedEmail), HttpStatusCode.Conflict, "auth_link_requires_sign_in");

        // An account (example.com) linked, while signed in, to some Google account; another Google account with its address.
        var linkedEmail = NewEmail("linked");
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, linkedEmail, phone);
        var client = host.Authorized(phone, AccessOf(pair));
        (await LinkGoogleAsync(host, client, await IdentityHost.ReauthAsync(client, "link_google"), Guid.CreateVersion7().ToString("N"), NewGmail()))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), Guid.CreateVersion7().ToString("N"), linkedEmail), HttpStatusCode.Conflict, "auth_link_requires_sign_in");
    }
}
