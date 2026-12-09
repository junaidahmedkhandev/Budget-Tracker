using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Deleting an account and getting it back, on PostgreSQL and Mailpit through the HTTP API (F37, ADR-0029, the
/// 2B2 plan): "Keep my account", the email-change revert cancelling a deletion in both orders, the dispatcher's
/// rules for a deactivated account, and register and forgot resending the deletion email (item 7) with register's
/// own per-address budget.
/// </summary>
public sealed class DeletionFlowTests(PostgresServer postgres, MailServer mail)
{
    private const string DeletionSubject = "Your Budget Tracker account will be deleted";
    private const string RestoredSubject = "Your Budget Tracker account was restored";
    private const string CancelledSubject = "Your Budget Tracker email address is back, and your account won't be deleted";
    private const string ChangedSubject = "Your Budget Tracker email address was changed";
    private const string NewSignInSubject = "New sign-in to your Budget Tracker account";
    private const string KeptPassword = "the kept account pass 7";

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static string AccessOf(JsonElement pair) => pair.GetProperty("accessToken").GetString()!;

    private static async Task DeleteAsync(HttpClient client, string password = IdentityHost.Password)
    {
        var response = await client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(client, "delete_account", password)), Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.Accepted, await response.Content.ReadAsStringAsync(Cancel));
    }

    private static Task<HttpResponseMessage> RestoreAsync(IdentityHost host, Guid userId, string token, string newPassword = KeptPassword) =>
        host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId, token, newPassword }, Cancel);

    private static Task<HttpResponseMessage> RevertAsync(IdentityHost host, Guid userId, string token) =>
        host.Browser().PostAsJsonAsync("/v1/me/email/revert", new { userId, token }, Cancel);

    private async Task<int> CountAsync(string address, string subject) =>
        (await mail.ToAsync(address, Cancel)).Count(m => m.Subject == subject);

    private static async Task ShouldBeTokenInvalidAsync(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest, text);
        var root = JsonDocument.Parse(text).RootElement;
        root.GetProperty("code").GetString().ShouldBe("validation_failed");
        root.GetProperty("errors").GetProperty("token")[0].GetString().ShouldBe("token_invalid");
    }

    private static async Task<int> OutboxRowsAsync(IdentityHost host, Guid userId)
    {
        await using var db = host.Database();
        var id = userId.ToString("D");
        return await db.Database
            .SqlQuery<int>($"select count(*)::int as \"Value\" from notifications.outbox_messages where payload ->> 'userId' = {id}")
            .SingleAsync(Cancel);
    }

    [Fact]
    public async Task Deleting_signs_out_everywhere_and_Keep_my_account_brings_it_back_with_the_new_password()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, AccessOf(pair));

        await DeleteAsync(client);

        (await client.GetAsync("/v1/me", Cancel)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        await IdentityFlowTests.ShouldBeProblemAsync(await host.LoginResponseAsync(Guid.CreateVersion7(), email), HttpStatusCode.Unauthorized, "auth_account_deactivated");
        await using (var db = host.Database())
        {
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Email == email, Cancel);
            user.DeactivatedAt.ShouldBe(host.Time.GetUtcNow());
            user.PurgeAfter.ShouldBe(host.Time.GetUtcNow().AddDays(30));
        }

        await host.DispatchOutboxAsync();
        var (userId, token, message) = await IdentityHost.LinkAsync(mail, email, "restore-account");
        message.Subject.ShouldBe(DeletionSubject);
        message.Text.ShouldContain("Redmi Note 11", customMessage: "the device that deleted it");

        (await RestoreAsync(host, userId, token)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await IdentityFlowTests.ShouldBeProblemAsync(await host.LoginResponseAsync(Guid.CreateVersion7(), email), HttpStatusCode.Unauthorized, "auth_invalid_credentials");
        await host.LoginAsync(Guid.CreateVersion7(), email, KeptPassword);
        await host.DispatchOutboxAsync();
        (await CountAsync(email, RestoredSubject)).ShouldBe(1);
        await ShouldBeTokenInvalidAsync(await RestoreAsync(host, userId, token));
        await using (var db = host.Database())
        {
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
            (user.DeactivatedAt, user.PurgeAfter).ShouldBe((null, null));
        }
    }

    [Fact]
    public async Task Someone_who_registered_the_address_and_deleted_it_loses_it_when_the_owner_registers()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        const string TheirPassword = "someone elses pass 12";
        var theirPhone = Guid.CreateVersion7();
        (await host.App(theirPhone).PostAsJsonAsync("/v1/auth/register", new { email, password = TheirPassword, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var theirs = host.Authorized(theirPhone, AccessOf(await host.LoginAsync(theirPhone, email, TheirPassword)));
        await DeleteAsync(theirs, TheirPassword);
        await host.DispatchOutboxAsync();
        var deletionEmails = await CountAsync(email, DeletionSubject);

        // The owner, who never saw the first deletion email (spam), registers their own address.
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = "the owners own pass 34", locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();

        (await CountAsync(email, DeletionSubject)).ShouldBe(deletionEmails + 1);
        var (userId, token, message) = await IdentityHost.LinkAsync(mail, email, "restore-account");
        message.Text.ShouldNotContain("Redmi", customMessage: "a resend has no device line");
        (await RestoreAsync(host, userId, token)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await using (var db = host.Database())
        {
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
            user.EmailConfirmed.ShouldBeTrue();
            user.PasswordUnconfirmed.ShouldBeFalse();
        }

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.LoginResponseAsync(Guid.CreateVersion7(), email, TheirPassword), HttpStatusCode.Unauthorized, "auth_invalid_credentials");
        await host.LoginAsync(Guid.CreateVersion7(), email, KeptPassword);
    }

    [Fact]
    public async Task Forgot_on_a_deactivated_account_resends_the_deletion_email_and_a_reserved_address_gets_nothing()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        await DeleteAsync(host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone))));
        await host.DispatchOutboxAsync();
        var before = await CountAsync(email, DeletionSubject);

        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();

        (await CountAsync(email, DeletionSubject)).ShouldBe(before + 1);
        (await mail.ToAsync(email, Cancel)).Select(m => m.Subject).ShouldNotContain("Reset your Budget Tracker password");
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "restore-account");
        (await RestoreAsync(host, userId, token)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        var oldEmail = NewEmail("old");
        await EmailChangeFlowTests.ChangeAwayAsync(host, mail, oldEmail);
        var toOld = (await mail.ToAsync(oldEmail, Cancel)).Count;
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email = oldEmail }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        (await mail.ToAsync(oldEmail, Cancel)).Count.ShouldBe(toOld, "a reserved address has no account: forgot stays silent");
    }

    [Theory]
    [InlineData("new")]
    [InlineData("active")]
    [InlineData("deactivated")]
    [InlineData("reserved")]
    public async Task Registers_on_an_address_never_use_up_forgots_three(string state)
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail, new Dictionary<string, string?>
        {
            ["Identity:AccountEmailsPerAddressPerHour"] = "3",
            ["Identity:RegisterEmailsPerAddressPerHour"] = "3",
        });
        var email = NewEmail(state);
        switch (state)
        {
            case "active":
                await host.CreateVerifiedAccountAsync(mail, email);
                break;
            case "deactivated":
                var phone = Guid.CreateVersion7();
                await DeleteAsync(host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone))));
                break;
            case "reserved":
                await EmailChangeFlowTests.ChangeAwayAsync(host, mail, email);
                break;
        }

        var client = host.App(Guid.CreateVersion7());
        for (var i = 0; i < 4; i++)
        {
            (await client.PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
                .StatusCode.ShouldBe(HttpStatusCode.Accepted, $"{state}: register never answers 429");
        }

        for (var i = 0; i < 3; i++)
        {
            (await client.PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted, $"{state}: forgot {i + 1}");
        }

        await IdentityFlowTests.ShouldBeProblemAsync(
            await client.PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel), HttpStatusCode.TooManyRequests, "rate_limited");
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Past_its_budget_register_queues_nothing_and_still_answers_202(bool deactivated)
    {
        // A budget of one: the account's own registration uses it.
        await using var host = await IdentityHost.StartAsync(postgres, mail, new Dictionary<string, string?> { ["Identity:RegisterEmailsPerAddressPerHour"] = "1" });
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var userId = pair.GetProperty("user").GetProperty("id").GetGuid();
        if (deactivated)
        {
            await DeleteAsync(host.Authorized(phone, AccessOf(pair)));
        }

        await host.DispatchOutboxAsync();
        var rows = await OutboxRowsAsync(host, userId);

        for (var i = 0; i < 3; i++)
        {
            (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
                .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        }

        (await OutboxRowsAsync(host, userId)).ShouldBe(rows, "nothing queued past register's budget");
    }

    // The revert cancels a deletion (2B2 item 1), in both orders.

    [Fact]
    public async Task The_attacker_restores_first_and_the_owners_revert_still_wins()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("owner");
        var (userId, attacker, newEmail) = await EmailChangeFlowTests.ChangeAwayAsync(host, mail, oldEmail);
        var (_, revert, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");

        // The attacker deletes the account, keeps it with "Keep my account" (sent to their address), signs in and links Google.
        await DeleteAsync(attacker);
        await host.DispatchOutboxAsync();
        var (_, restore, _) = await IdentityHost.LinkAsync(mail, newEmail, "restore-account");
        (await RestoreAsync(host, userId, restore, "the attackers own pass 56")).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        var device = Guid.CreateVersion7();
        var signedIn = host.Authorized(device, AccessOf(await host.LoginAsync(device, newEmail, "the attackers own pass 56")));
        var sub = Guid.CreateVersion7().ToString("N");
        var gmail = $"attacker.{Guid.CreateVersion7():N}@gmail.com";
        (await signedIn.SendAsync(
            IdentityHost.WithReauth(
                HttpMethod.Post, "/v1/me/google", await IdentityHost.ReauthAsync(signedIn, "link_google", "the attackers own pass 56"),
                new { idToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), sub, gmail)) }),
            Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await RevertAsync(host, userId, revert)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await using (var db = host.Database())
        {
            var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
            (user.Email, user.PasswordHash, user.DeactivatedAt).ShouldBe((oldEmail, null, null));
            (await db.UserLogins.AsNoTracking().CountAsync(l => l.UserId == userId, Cancel)).ShouldBe(0);
            (await db.Sessions.AsNoTracking().Where(s => s.UserId == userId).ToListAsync(Cancel)).ShouldAllBe(s => s.RevokedAt != null);
            (await db.Sessions.AsNoTracking().SingleAsync(s => s.UserId == userId && s.DeviceId == device, Cancel)).RevokeReason.ShouldBe("email_reverted");
        }

        (await signedIn.GetAsync("/v1/me", Cancel)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        (await host.LoginResponseAsync(Guid.CreateVersion7(), oldEmail, "the attackers own pass 56")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        (await host.LoginResponseAsync(Guid.CreateVersion7(), newEmail, "the attackers own pass 56")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);

        // Their Google account is no longer linked: signing in with it never reaches the owner's account.
        var google = await host.GoogleSignInAsync(Guid.CreateVersion7(), sub, gmail);
        if (google.StatusCode == HttpStatusCode.OK)
        {
            (await google.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("user").GetProperty("id").GetGuid().ShouldNotBe(userId);
        }
    }

    [Fact]
    public async Task The_owner_reverts_first_the_deletion_is_cancelled_and_the_attackers_restore_link_no_longer_works()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("owner");
        var (userId, attacker, newEmail) = await EmailChangeFlowTests.ChangeAwayAsync(host, mail, oldEmail);
        var (_, revert, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        await DeleteAsync(attacker);
        await host.DispatchOutboxAsync();
        var (_, restore, _) = await IdentityHost.LinkAsync(mail, newEmail, "restore-account");

        (await RevertAsync(host, userId, revert)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await ShouldBeTokenInvalidAsync(await RestoreAsync(host, userId, restore, "the attackers own pass 56"));
        await host.DispatchOutboxAsync();
        var (_, reset, message) = await IdentityHost.LinkAsync(mail, oldEmail, "reset-password");
        message.Subject.ShouldBe(CancelledSubject);
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = reset, newPassword = KeptPassword }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.LoginAsync(Guid.CreateVersion7(), oldEmail, KeptPassword);
        await using var db = host.Database();
        var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
        (user.Email, user.DeactivatedAt, user.PurgeAfter).ShouldBe((oldEmail, null, null));
    }

    [Fact]
    public async Task A_deletion_right_after_the_confirm_doesnt_stop_the_revert_notice_and_the_revert_cancels_it()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var oldEmail = NewEmail("owner");
        var newEmail = NewEmail("attacker");
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, oldEmail, phone)));
        (await client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(client, "change_email"), new { newEmail }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (userId, confirm, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");

        // Confirmed and deleted before the dispatcher runs.
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token = confirm }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await DeleteAsync(client);
        await host.DispatchOutboxAsync();

        var (_, revert, message) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        message.Subject.ShouldBe(ChangedSubject);
        (await RevertAsync(host, userId, revert)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.DispatchOutboxAsync();
        (await CountAsync(oldEmail, CancelledSubject)).ShouldBe(1);
        await using var db = host.Database();
        var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel);
        (user.Email, user.DeactivatedAt).ShouldBe((oldEmail, null));
    }

    [Fact]
    public async Task A_new_sign_in_email_queued_just_before_the_deletion_is_not_sent()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone)));
        await host.DispatchOutboxAsync();
        var signIns = await CountAsync(email, NewSignInSubject);

        await host.LoginAsync(Guid.CreateVersion7(), email); // a new device: queues new_sign_in
        await DeleteAsync(client);
        await host.DispatchOutboxAsync();

        (await CountAsync(email, NewSignInSubject)).ShouldBe(signIns);
        (await CountAsync(email, DeletionSubject)).ShouldBe(1);
        await using var db = host.Database();
        (await db.OutboxMessages.AsNoTracking().CountAsync(m => m.ProcessedAt == null, Cancel)).ShouldBe(0, "skipped, not left pending");
    }

    [Fact]
    public async Task The_restore_works_one_second_before_purge_after_and_is_refused_from_it_before_any_purge()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var early = NewEmail("early");
        var late = NewEmail("late");
        foreach (var email in new[] { early, late })
        {
            var phone = Guid.CreateVersion7();
            await DeleteAsync(host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone))));
        }

        await host.DispatchOutboxAsync();
        var (earlyId, earlyToken, _) = await IdentityHost.LinkAsync(mail, early, "restore-account");
        var (lateId, lateToken, _) = await IdentityHost.LinkAsync(mail, late, "restore-account");

        host.Time.Advance(TimeSpan.FromDays(30) - TimeSpan.FromSeconds(1));
        (await RestoreAsync(host, earlyId, earlyToken)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        host.Time.Advance(TimeSpan.FromSeconds(1));
        await ShouldBeTokenInvalidAsync(await RestoreAsync(host, lateId, lateToken));
        await using var db = host.Database();
        (await db.Users.AsNoTracking().SingleAsync(u => u.Id == lateId, Cancel)).DeactivatedAt.ShouldNotBeNull("not purged yet, and not restored");
    }
}
