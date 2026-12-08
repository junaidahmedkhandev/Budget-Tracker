using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>GET /v1/entitlements on PostgreSQL (F36, owner's 2B plan Q5): the free plan, with no feature or quota keys in v1.</summary>
public sealed class EntitlementFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_new_account_from_a_registration_or_Google_has_the_free_plan_and_no_cache_keeps_it()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var registered = host.Authorized(phone, (await host.CreateSignedInConfirmedAccountAsync(mail, $"ali.{Guid.CreateVersion7():N}@example.com", phone))
            .GetProperty("accessToken").GetString()!);
        var googlePhone = Guid.CreateVersion7();
        var google = await (await host.GoogleSignInAsync(googlePhone, Guid.CreateVersion7().ToString("N"), $"sara.{Guid.CreateVersion7():N}@gmail.com"))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel);
        var signedUp = host.Authorized(googlePhone, google.GetProperty("accessToken").GetString()!);

        foreach (var client in new[] { registered, signedUp })
        {
            var response = await client.GetAsync("/v1/entitlements", Cancel);
            response.StatusCode.ShouldBe(HttpStatusCode.OK);
            (await response.Content.ReadAsStringAsync(Cancel)).ShouldBe("""{"plan":"free","features":{},"quotas":{}}""");
            (response.Headers.CacheControl!.Private, response.Headers.CacheControl.NoCache).ShouldBe((true, true));
        }
    }

    [Fact]
    public async Task A_user_without_a_plan_row_gets_the_default_plan_and_no_row_is_created()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, $"ali.{Guid.CreateVersion7():N}@example.com", phone);
        var userId = pair.GetProperty("user").GetProperty("id").GetGuid();
        await using (var db = host.Database())
        {
            await db.UserPlans.Where(p => p.UserId == userId).ExecuteDeleteAsync(Cancel);
        }

        var body = await (await host.Authorized(phone, pair.GetProperty("accessToken").GetString()!).GetAsync("/v1/entitlements", Cancel))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel);

        body.GetProperty("plan").GetString().ShouldBe("free");
        await using var after = host.Database();
        (await after.UserPlans.AnyAsync(p => p.UserId == userId, Cancel)).ShouldBeFalse();
    }
}
