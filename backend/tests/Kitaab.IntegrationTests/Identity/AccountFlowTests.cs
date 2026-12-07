using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.Domain.Identity;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// 2B's account flows on PostgreSQL and Mailpit, through the HTTP API: Google sign-in (PLAN §10.2 linking
/// rules) with a test issuer, never Google itself.
/// </summary>
public sealed class AccountFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static string NewSub() => Guid.CreateVersion7().ToString("N");

    private static async Task<JsonElement> OkAsync(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.OK, text);
        return JsonDocument.Parse(text).RootElement.Clone();
    }

    [Fact]
    public async Task Google_sign_up_creates_a_verified_account_with_the_free_plan_and_its_token_works()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var sub = NewSub();
        var phone = Guid.CreateVersion7();

        var pair = await OkAsync(await host.GoogleSignInAsync(phone, sub, email, locale: "ur"));

        pair.GetProperty("isNewAccount").GetBoolean().ShouldBeTrue();
        pair.GetProperty("user").GetProperty("emailVerified").GetBoolean().ShouldBeTrue();
        var userId = pair.GetProperty("user").GetProperty("id").GetGuid();
        (await host.Authorized(phone, pair.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);

        await using var db = host.Database();
        var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
        user.EmailConfirmed.ShouldBeTrue();
        user.PasswordHash.ShouldBeNull();
        user.PasswordUnconfirmed.ShouldBeFalse();
        user.Locale.ShouldBe("ur");
        var login = await db.UserLogins.AsNoTracking().SingleAsync(l => l.UserId == userId, Cancel);
        (login.LoginProvider, login.ProviderKey).ShouldBe((GoogleLinking.Provider, sub));
        (await db.UserPlans.AsNoTracking().SingleAsync(p => p.UserId == userId, Cancel)).PlanCode.ShouldBe("free");

        (await host.DispatchOutboxAsync()).ShouldBe(0, "no email for an account's very first session");

        // The second sign-in with the same Google account, from another phone, uses the link.
        var again = await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email));
        again.GetProperty("isNewAccount").GetBoolean().ShouldBeFalse();
        again.GetProperty("user").GetProperty("id").GetGuid().ShouldBe(userId);
        (await db.UserLogins.CountAsync(l => l.UserId == userId, Cancel)).ShouldBe(1);
    }

    [Fact]
    public async Task An_unconfirmed_password_blocks_linking_until_the_emailed_reset_then_Google_links()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var sub = NewSub();

        // Verified from the website (no signed-in app): the address is verified, the password still unconfirmed.
        var userId = await host.CreateVerifiedAccountAsync(mail, email);
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email), HttpStatusCode.Conflict, "auth_link_requires_verification");
        await host.DispatchOutboxAsync();
        (await mail.WaitForAsync(email, 2, Cancel)).Select(m => m.Subject).ShouldContain("Set your Budget Tracker password to use Google sign-in");

        await using (var db = host.Database())
        {
            (await db.UserLogins.AnyAsync(l => l.UserId == userId, Cancel)).ShouldBeFalse();
        }

        var (linkUser, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        linkUser.ShouldBe(userId);
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "the owner's new password 7" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        var pair = await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email));
        pair.GetProperty("isNewAccount").GetBoolean().ShouldBeFalse();
        pair.GetProperty("user").GetProperty("id").GetGuid().ShouldBe(userId);
        await host.DispatchOutboxAsync();
        (await mail.WaitForAsync(email, 5, Cancel)).Select(m => m.Subject).ShouldContain("Google sign-in was added to your Budget Tracker account");

        // The password still works after linking.
        await host.LoginAsync(Guid.CreateVersion7(), email, "the owner's new password 7");
    }

    [Fact]
    public async Task A_different_Google_account_with_the_same_address_is_a_conflict()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), NewSub(), email));

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), NewSub(), email), HttpStatusCode.Conflict, "auth_provider_conflict");
    }

    [Fact]
    public async Task The_sub_wins_when_Googles_address_now_belongs_to_another_account()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var sub = NewSub();
        var first = await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, NewEmail("first")));
        var otherEmail = NewEmail("other");
        var otherId = await host.CreateVerifiedAccountAsync(mail, otherEmail);

        // The same Google account now reports the other account's address.
        var pair = await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, otherEmail));

        pair.GetProperty("user").GetProperty("id").GetGuid().ShouldBe(first.GetProperty("user").GetProperty("id").GetGuid());
        await using var db = host.Database();
        (await db.UserLogins.AnyAsync(l => l.UserId == otherId, Cancel)).ShouldBeFalse();
    }

    [Fact]
    public async Task A_deactivated_account_is_refused()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var sub = NewSub();
        var userId = (await OkAsync(await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email))).GetProperty("user").GetProperty("id").GetGuid();
        await using (var db = host.Database())
        {
            var at = host.Time.GetUtcNow();
            await db.Users.Where(u => u.Id == userId).ExecuteUpdateAsync(set => set.SetProperty(u => u.DeactivatedAt, at), Cancel);
        }

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email), HttpStatusCode.Unauthorized, "auth_account_deactivated");
    }

    [Fact]
    public async Task An_invalid_token_is_401_and_Google_being_down_since_start_is_503_with_Retry_After()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var claims = TestGoogleIssuer.Claims(host.Time.GetUtcNow());
        claims["aud"] = "someone-elses.apps.googleusercontent.com";
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.GoogleSignInAsync(Guid.CreateVersion7(), NewSub(), NewEmail(), claims: claims), HttpStatusCode.Unauthorized, "auth_social_token_invalid");

        await using var down = await IdentityHost.StartAsync(postgres, mail);
        down.Google.Down = true;
        var response = await down.GoogleSignInAsync(Guid.CreateVersion7(), NewSub(), NewEmail());
        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.ServiceUnavailable, "auth_provider_unavailable");
        response.Headers.RetryAfter!.Delta.ShouldBe(TimeSpan.FromSeconds(30));
    }

    [Fact]
    public async Task Two_parallel_first_sign_ins_with_one_Google_account_make_one_account()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var sub = NewSub();

        var responses = await Task.WhenAll(
            host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email),
            host.GoogleSignInAsync(Guid.CreateVersion7(), sub, email));

        var ids = new List<Guid>();
        foreach (var response in responses)
        {
            ids.Add((await OkAsync(response)).GetProperty("user").GetProperty("id").GetGuid());
        }

        ids.Distinct().ShouldHaveSingleItem();
        await using var db = host.Database();
        (await db.Users.CountAsync(Cancel)).ShouldBe(1);
        (await db.UserLogins.CountAsync(Cancel)).ShouldBe(1);
        (await db.UserPlans.CountAsync(Cancel)).ShouldBe(1);
    }
}
