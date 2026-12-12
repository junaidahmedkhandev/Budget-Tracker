using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Who may call every endpoint (PLAN §15.1, CLAUDE.md "authorization tests for every endpoint"). The
/// matrix must list every mapped /v1 endpoint: a new endpoint without a row fails the first test.
/// </summary>
public sealed class AuthorizationMatrixTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    public enum Access
    {
        /// <summary>Anyone; the endpoint never asks for a token.</summary>
        Anonymous,

        /// <summary>A valid access token for an active session.</summary>
        SignedIn,

        /// <summary>Signed in, plus an unused reauthToken for the endpoint's purpose (ADR-0028).</summary>
        SignedInReauth,

        /// <summary>Signed in with a verified address, plus a reauthToken for the endpoint's purpose.</summary>
        SignedInVerifiedReauth,
    }

    /// <summary>Every /v1 endpoint, by method and route template.</summary>
    public static readonly IReadOnlyDictionary<string, Access> Matrix = new Dictionary<string, Access>(StringComparer.Ordinal)
    {
        ["GET /v1/config"] = Access.Anonymous,
        ["POST /v1/auth/register"] = Access.Anonymous,
        ["POST /v1/auth/email/verify"] = Access.Anonymous,
        ["POST /v1/auth/email/resend"] = Access.Anonymous,
        ["POST /v1/auth/login"] = Access.Anonymous,
        ["POST /v1/auth/google"] = Access.Anonymous,
        ["POST /v1/auth/refresh"] = Access.Anonymous,
        ["POST /v1/auth/password/forgot"] = Access.Anonymous,
        ["POST /v1/auth/password/reset"] = Access.Anonymous,
        ["POST /v1/auth/logout"] = Access.SignedIn,
        ["GET /v1/sessions/"] = Access.SignedIn,
        ["DELETE /v1/sessions/{sessionId:guid}"] = Access.SignedIn,
        ["DELETE /v1/sessions/"] = Access.SignedIn,
        ["POST /v1/auth/reauth"] = Access.SignedIn,
        ["GET /v1/me/"] = Access.SignedIn,
        ["PATCH /v1/me/"] = Access.SignedIn,
        ["POST /v1/me/password"] = Access.SignedInVerifiedReauth,
        ["POST /v1/me/google"] = Access.SignedInVerifiedReauth,
        ["DELETE /v1/me/google"] = Access.SignedInReauth,
        ["POST /v1/me/email"] = Access.SignedInVerifiedReauth,
        ["POST /v1/me/email/confirm"] = Access.Anonymous,
        ["POST /v1/me/email/revert"] = Access.Anonymous,
        ["DELETE /v1/me/"] = Access.SignedInReauth,
        ["POST /v1/auth/account/restore"] = Access.Anonymous,
        ["GET /v1/entitlements"] = Access.SignedIn,
    };

    [Fact]
    public void Every_mapped_endpoint_is_in_the_matrix_with_the_access_it_declares()
    {
        using var factory = new Api.ApiFactory();
        var endpoints = factory.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>()
            .Where(e => e.RoutePattern.RawText!.StartsWith("/v1", StringComparison.Ordinal))
            .SelectMany(e => (e.Metadata.GetMetadata<HttpMethodMetadata>()?.HttpMethods ?? ["ANY"])
                .Select(method => (Key: $"{method} {e.RoutePattern.RawText}", Endpoint: e)))
            .ToList();

        endpoints.Select(e => e.Key).Order(StringComparer.Ordinal).ShouldBe(Matrix.Keys.Order(StringComparer.Ordinal));
        foreach (var (key, endpoint) in endpoints)
        {
            var access = Matrix[key];
            endpoint.Metadata.GetOrderedMetadata<IAuthorizeData>().Any().ShouldBe(access != Access.Anonymous, key);
            (endpoint.Metadata.GetMetadata<Kitaab.Api.Hosting.RequiresVerifiedEmailMetadata>() is not null)
                .ShouldBe(access == Access.SignedInVerifiedReauth, key);
            (endpoint.Metadata.GetMetadata<Kitaab.Api.Hosting.RequiresReauthMetadata>() is not null)
                .ShouldBe(access is Access.SignedInReauth or Access.SignedInVerifiedReauth, key);
        }
    }

    [Fact]
    public void No_endpoint_takes_a_token_in_its_route_or_query()
    {
        using var factory = new Api.ApiFactory();
        var endpoints = factory.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>();
        foreach (var endpoint in endpoints)
        {
            endpoint.RoutePattern.Parameters.Select(p => p.Name)
                .ShouldNotContain(name => name.Contains("token", StringComparison.OrdinalIgnoreCase), endpoint.RoutePattern.RawText);
            var parameters = endpoint.Metadata.OfType<System.Reflection.MethodInfo>().SelectMany(m => m.GetParameters());
            parameters.Where(p => p.ParameterType != typeof(CancellationToken)).Select(p => p.Name!)
                .ShouldNotContain(name => name.Contains("token", StringComparison.OrdinalIgnoreCase), endpoint.RoutePattern.RawText);
        }
    }

    [Fact]
    public async Task Every_signed_in_endpoint_refuses_no_bad_expired_foreign_and_revoked_tokens_with_its_code()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = $"ali.{Guid.CreateVersion7():N}@example.com";
        var userId = await host.CreateVerifiedAccountAsync(mail, email);
        var device = Guid.CreateVersion7();
        var valid = (await host.LoginAsync(device, email)).GetProperty("accessToken").GetString()!;
        var sessionId = new JsonWebToken(valid).GetClaim("sid").Value;

        var unknownKey = Token(ECDsa.Create(ECCurve.NamedCurves.nistP256), "other-key", userId, sessionId, host.Time.GetUtcNow());
        var expired = TokenWithTestKey(userId, sessionId, host.Time.GetUtcNow().AddMinutes(-16));
        var otherIssuer = TokenWithTestKey(userId, sessionId, host.Time.GetUtcNow(), issuer: "https://evil.example");
        var noSession = TokenWithTestKey(userId, Guid.CreateVersion7().ToString("D"), host.Time.GetUtcNow());

        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(device), method, path, null, "auth_token_missing");
            await ExpectAsync(host.App(device), method, path, "not-a-jwt", "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, unknownKey, "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, otherIssuer, "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, expired, "auth_token_expired");
            await ExpectAsync(host.App(device), method, path, noSession, "auth_token_invalid");
        }

        // Signed out: the token is still unexpired, but its session has ended.
        (await host.Authorized(device, valid).PostAsync("/v1/auth/logout", null, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(device), method, path, valid, "auth_session_revoked");
        }
    }

    [Fact]
    public async Task Anonymous_endpoints_never_answer_401_without_a_token()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var client = host.App(Guid.CreateVersion7());

        foreach (var path in new[] { "/v1/auth/register", "/v1/auth/email/verify", "/v1/auth/email/resend", "/v1/auth/password/forgot", "/v1/auth/password/reset", "/v1/auth/google", "/v1/me/email/confirm", "/v1/me/email/revert", "/v1/auth/account/restore" })
        {
            var response = await client.PostAsJsonAsync(path, new { }, Cancel);
            response.StatusCode.ShouldBe(HttpStatusCode.BadRequest, path);
        }

        (await client.GetAsync("/v1/config?platform=android", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Another_users_session_is_not_found_rather_than_forbidden()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var ali = $"ali.{Guid.CreateVersion7():N}@example.com";
        var sara = $"sara.{Guid.CreateVersion7():N}@example.com";
        await host.CreateVerifiedAccountAsync(mail, ali);
        await host.CreateVerifiedAccountAsync(mail, sara);
        var aliDevice = Guid.CreateVersion7();
        var saraDevice = Guid.CreateVersion7();
        var aliToken = (await host.LoginAsync(aliDevice, ali)).GetProperty("accessToken").GetString()!;
        var saraToken = (await host.LoginAsync(saraDevice, sara)).GetProperty("accessToken").GetString()!;
        var saraSession = new JsonWebToken(saraToken).GetClaim("sid").Value;

        var response = await host.Authorized(aliDevice, aliToken).DeleteAsync($"/v1/sessions/{saraSession}", Cancel);

        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.NotFound, "not_found");
    }

    // 2B1's endpoints (owner's push 5 list): every signed-in endpoint for a revoked session, a deactivated
    // account and a reauthToken as the bearer; every reauth endpoint for every bad reauthToken; the verified-only
    // endpoints for an unverified address; another user's token; and the anonymous email-change links.

    [Fact]
    public void The_lists_below_cover_every_signed_in_and_every_reauth_row_of_the_matrix()
    {
        var someSession = Guid.CreateVersion7();
        string Key(HttpMethod method, string path) => $"{method} {path.Replace(someSession.ToString("D"), "{sessionId:guid}", StringComparison.Ordinal)}";
        static string Normal(string key) => key.TrimEnd('/');

        SignedInRequests(someSession).Select(r => Key(r.Method, r.Path)).Order(StringComparer.Ordinal)
            .ShouldBe(Matrix.Where(row => row.Value != Access.Anonymous).Select(row => Normal(row.Key)).Order(StringComparer.Ordinal));
        ReauthEndpoints.Select(e => Key(e.Method, e.Path)).Order(StringComparer.Ordinal)
            .ShouldBe(Matrix.Where(row => row.Value is Access.SignedInReauth or Access.SignedInVerifiedReauth).Select(row => Normal(row.Key)).Order(StringComparer.Ordinal));
    }

    [Fact]
    public async Task Every_signed_in_endpoint_refuses_a_session_revoked_from_another_device_and_a_deactivated_account()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var userId = await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var tablet = Guid.CreateVersion7();
        var phoneToken = AccessOf(await host.LoginAsync(phone, email));
        var tabletToken = AccessOf(await host.LoginAsync(tablet, email));

        (await host.Authorized(tablet, tabletToken).DeleteAsync($"/v1/sessions/{SessionOf(phoneToken)}", Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(phone), method, path, phoneToken, "auth_session_revoked");
        }

        await using (var db = host.Database())
        {
            var at = host.Time.GetUtcNow();
            await db.Users.Where(u => u.Id == userId).ExecuteUpdateAsync(set => set.SetProperty(u => u.DeactivatedAt, at), Cancel);
        }

        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(tablet), method, path, tabletToken, "auth_account_deactivated");
        }
    }

    [Fact]
    public async Task A_reauthToken_is_never_a_bearer_token()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail(), phone)));
        var reauthToken = await IdentityHost.ReauthAsync(client, "change_password");

        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(phone), method, path, reauthToken, "auth_token_invalid");
        }
    }

    [Fact]
    public async Task Every_reauth_endpoint_refuses_every_bad_reauthToken_with_403_before_the_body_or_the_work()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);

        foreach (var endpoint in ReauthEndpoints)
        {
            // Fresh accounts and sessions for each endpoint: the clock moves 5 minutes for each "expired" case.
            var key = $"{endpoint.Method} {endpoint.Path}";
            var otherPhone = Guid.CreateVersion7();
            var otherUser = host.Authorized(otherPhone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, NewEmail("other"), otherPhone)));
            var email = NewEmail();
            var phone = Guid.CreateVersion7();
            var phoneToken = AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, email, phone));
            var client = host.Authorized(phone, phoneToken);
            var tablet = Guid.CreateVersion7();
            var tabletClient = host.Authorized(tablet, AccessOf(await host.LoginAsync(tablet, email)));
            if (endpoint.Purpose == "unlink_google")
            {
                (await SendAsync(client, LinkGoogle, await IdentityHost.ReauthAsync(client, "link_google"), host)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
            }

            async Task RefusedAsync(string? reauthToken, string because)
            {
                var response = await SendAsync(client, endpoint, reauthToken, host);
                var text = await response.Content.ReadAsStringAsync(Cancel);
                response.StatusCode.ShouldBe(HttpStatusCode.Forbidden, $"{key}, {because}: {text}");
                JsonDocument.Parse(text).RootElement.GetProperty("code").GetString().ShouldBe("auth_reauth_required", $"{key}, {because}");
            }

            await RefusedAsync(null, "missing");
            await RefusedAsync(await IdentityHost.ReauthAsync(tabletClient, endpoint.Purpose), "another session's");
            await RefusedAsync(await IdentityHost.ReauthAsync(otherUser, endpoint.Purpose), "another user's");
            await RefusedAsync(await IdentityHost.ReauthAsync(client, endpoint.Purpose == "change_email" ? "change_password" : "change_email"), "wrong purpose");
            await RefusedAsync(Tampered(await IdentityHost.ReauthAsync(client, endpoint.Purpose)), "tampered");
            await RefusedAsync(phoneToken, "an access token");

            var expiring = await IdentityHost.ReauthAsync(client, endpoint.Purpose);
            host.Time.Advance(TimeSpan.FromMinutes(5) + TimeSpan.FromSeconds(1));
            await RefusedAsync(expiring, "expired");

            // Used: spent once by a request that succeeds, then refused, whatever the second request's body or the
            // account's state (a used token used to reach the handler: 204 for an unlink with nothing linked, 409 for
            // a link when one exists, 400 for a body the handler refuses). A body that doesn't bind at all (not JSON,
            // or a field the endpoint doesn't have) is ASP.NET Core's 400 before any filter, whatever the token.
            var once = await IdentityHost.ReauthAsync(client, endpoint.Purpose);
            if (endpoint.Purpose == "delete_account")
            {
                // A successful deletion ends every session (later requests are 401), so "used" is the token a parallel
                // request spent: its jti recorded as the handler would. The filter refuses it, and nothing is deleted.
                await SpendAsync(host, once);
                await RefusedAsync(once, "used");
                await using var db = host.Database();
                (await db.Users.AsNoTracking().SingleAsync(u => u.Email == email, Cancel)).DeactivatedAt.ShouldBeNull(key);
                continue;
            }

            var first = await SendAsync(client, endpoint, once, host);
            first.IsSuccessStatusCode.ShouldBeTrue($"{key}, first use: {await first.Content.ReadAsStringAsync(Cancel)}");
            await RefusedAsync(once, "used");
            if (endpoint.InvalidBody is { } invalid)
            {
                var badBody = await client.SendAsync(IdentityHost.WithReauth(endpoint.Method, endpoint.Path, once, invalid), Cancel);
                badBody.StatusCode.ShouldBe(HttpStatusCode.Forbidden, $"{key}, used, with a body the handler would refuse: {await badBody.Content.ReadAsStringAsync(Cancel)}");
            }
        }
    }

    [Fact]
    public async Task The_verified_only_endpoints_refuse_an_unverified_address_before_the_reauthToken()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("unverified");
        var phone = Guid.CreateVersion7();
        (await host.App(phone).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var client = host.Authorized(phone, AccessOf(await host.LoginAsync(phone, email)));

        foreach (var endpoint in ReauthEndpoints)
        {
            var key = $"{endpoint.Method} {endpoint.Path}";
            var withoutToken = await SendAsync(client, endpoint, null, host);
            var withToken = await SendAsync(client, endpoint, await IdentityHost.ReauthAsync(client, endpoint.Purpose), host);
            if (AccessFor(key) == Access.SignedInVerifiedReauth)
            {
                await IdentityFlowTests.ShouldBeProblemAsync(withToken, HttpStatusCode.Forbidden, "auth_email_not_verified");
                await IdentityFlowTests.ShouldBeProblemAsync(withoutToken, HttpStatusCode.Forbidden, "auth_email_not_verified");
            }
            else
            {
                // Unlinking (nothing is linked here, so it changes nothing) and deleting (the last row) don't need a
                // verified address.
                withToken.StatusCode.ShouldBe(endpoint.Purpose == "delete_account" ? HttpStatusCode.Accepted : HttpStatusCode.NoContent, key);
                await IdentityFlowTests.ShouldBeProblemAsync(withoutToken, HttpStatusCode.Forbidden, "auth_reauth_required");
            }
        }
    }

    [Fact]
    public async Task Another_users_token_only_ever_reads_or_changes_its_own_account()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var aliEmail = NewEmail("ali");
        var saraEmail = NewEmail("sara");
        var aliPhone = Guid.CreateVersion7();
        var saraPhone = Guid.CreateVersion7();
        var aliPair = await host.CreateSignedInConfirmedAccountAsync(mail, aliEmail, aliPhone);
        var saraPair = await host.CreateSignedInConfirmedAccountAsync(mail, saraEmail, saraPhone);
        var ali = host.Authorized(aliPhone, AccessOf(aliPair));
        var sara = host.Authorized(saraPhone, AccessOf(saraPair));
        var aliId = aliPair.GetProperty("user").GetProperty("id").GetGuid();
        var saraId = saraPair.GetProperty("user").GetProperty("id").GetGuid();

        var me = await (await sara.GetAsync("/v1/me", Cancel)).Content.ReadFromJsonAsync<JsonElement>(Cancel);
        (me.GetProperty("id").GetGuid(), me.GetProperty("email").GetString()).ShouldBe((saraId, saraEmail));
        (await sara.PatchAsJsonAsync("/v1/me", new { locale = "ur" }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
        (await sara.GetAsync("/v1/entitlements", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
        const string SarasNewPassword = "sara's own new password 5";
        (await sara.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", await IdentityHost.ReauthAsync(sara, "change_password"), new { newPassword = SarasNewPassword }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.OK);
        (await sara.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(sara, "change_email", SarasNewPassword), new { newEmail = NewEmail("sara.new") }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);

        var aliMe = await (await ali.GetAsync("/v1/me", Cancel)).Content.ReadFromJsonAsync<JsonElement>(Cancel);
        (aliMe.GetProperty("email").GetString(), aliMe.GetProperty("locale").GetString()).ShouldBe((aliEmail, "en"));
        await host.LoginAsync(Guid.CreateVersion7(), aliEmail); // Ali's password is unchanged
        await using var db = host.Database();
        (await db.EmailChangeRequests.Select(r => r.UserId).ToListAsync(Cancel)).ShouldBe([saraId]);
        (await db.Users.AsNoTracking().SingleAsync(u => u.Id == aliId, Cancel)).Email.ShouldBe(aliEmail);
    }

    [Fact]
    public async Task The_email_change_links_refuse_every_wrong_token_with_the_same_token_invalid()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);

        // Ali: one confirmed change (its revert link went to the old address), then a second change, pending.
        var oldEmail = NewEmail("old");
        var midEmail = NewEmail("mid");
        var newEmail = NewEmail("new");
        var phone = Guid.CreateVersion7();
        var pair = await host.CreateSignedInConfirmedAccountAsync(mail, oldEmail, phone);
        var ali = pair.GetProperty("user").GetProperty("id").GetGuid();
        var client = host.Authorized(phone, AccessOf(pair));
        await RequestEmailChangeAsync(host, client, midEmail);
        var (_, usedConfirm, _) = await IdentityHost.LinkAsync(mail, midEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId = ali, token = usedConfirm }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.DispatchOutboxAsync();
        var (_, revert, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        await RequestEmailChangeAsync(host, client, newEmail);
        var (_, confirm, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");

        // Ali's reset link, and a verify link of another account (Bilal, unverified).
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email = midEmail }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var bilalEmail = NewEmail("bilal");
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = bilalEmail, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, reset, _) = await IdentityHost.LinkAsync(mail, midEmail, "reset-password");
        var (bilal, verify, _) = await IdentityHost.LinkAsync(mail, bilalEmail, "verify-email");

        // Sara: a confirmed change whose revert link expires below.
        var (sara, _, _) = await EmailChangeFlowTests.ChangeAwayAsync(host, mail, NewEmail("sara.old"));
        var saraRevert = await RevertTokenOfAsync(host, sara);

        var answers = new List<string>();
        async Task RefusedAsync(string path, Guid userId, string token, string because) =>
            answers.Add(await TokenInvalidAsync(await host.Browser().PostAsJsonAsync(path, new { userId, token }, Cancel), $"{path}, {because}"));

        await RefusedAsync("/v1/me/email/confirm", ali, revert, "the revert link's token");
        await RefusedAsync("/v1/me/email/confirm", ali, reset, "a reset token");
        await RefusedAsync("/v1/me/email/confirm", bilal, verify, "a verify token");
        await RefusedAsync("/v1/me/email/confirm", bilal, confirm, "a valid token with another user's ID");
        await RefusedAsync("/v1/me/email/confirm", ali, usedConfirm, "used");
        await RefusedAsync("/v1/me/email/revert", ali, confirm, "the confirm link's token");
        await RefusedAsync("/v1/me/email/revert", ali, reset, "a reset token");
        await RefusedAsync("/v1/me/email/revert", bilal, verify, "a verify token");
        await RefusedAsync("/v1/me/email/revert", bilal, revert, "a valid token with another user's ID");
        await using (var db = host.Database())
        {
            (await db.Users.AsNoTracking().SingleAsync(u => u.Id == ali, Cancel)).Email.ShouldBe(midEmail, "no refused link changed anything");
            (await db.EmailChangeRequests.AsNoTracking().SingleAsync(r => r.UserId == ali, Cancel)).NewEmail.ShouldBe(newEmail);
        }

        host.Time.Advance(TimeSpan.FromHours(24) + TimeSpan.FromSeconds(1));
        await RefusedAsync("/v1/me/email/confirm", ali, confirm, "expired");

        (await host.Browser().PostAsJsonAsync("/v1/me/email/revert", new { userId = ali, token = revert }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await RefusedAsync("/v1/me/email/revert", ali, revert, "used");

        host.Time.Advance(TimeSpan.FromDays(7));
        await RefusedAsync("/v1/me/email/revert", sara, saraRevert, "expired");

        answers.Distinct(StringComparer.Ordinal).ShouldHaveSingleItem("every refusal looks the same");
    }

    /// <summary>
    /// "Keep my account" (2B2 item 7): every wrong token gets the same token_invalid as the email-change links, whatever
    /// the password (the token is checked first): malformed, tampered, another kind (the account's own revert token),
    /// another user's, another user's ID, used, an active account, an older deletion's, at purge_after, purged.
    /// </summary>
    [Fact]
    public async Task The_restore_link_refuses_every_wrong_token_with_the_same_token_invalid()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);

        // Ali: an email change (its revert link went to the old address), then deleted: two deletion emails.
        var oldEmail = NewEmail("old");
        var (ali, client, aliEmail) = await EmailChangeFlowTests.ChangeAwayAsync(host, mail, oldEmail);
        var (_, revert, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(client, "delete_account")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, restore, _) = await IdentityHost.LinkAsync(mail, aliEmail, "restore-account");
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email = aliEmail }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, sameDeletion, _) = await IdentityHost.LinkAsync(mail, aliEmail, "restore-account");

        // Sara: deleted too.
        var saraEmail = NewEmail("sara");
        var saraPhone = Guid.CreateVersion7();
        var sara = host.Authorized(saraPhone, AccessOf(await host.CreateSignedInConfirmedAccountAsync(mail, saraEmail, saraPhone)));
        (await sara.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(sara, "delete_account")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (saraId, saraRestore, _) = await IdentityHost.LinkAsync(mail, saraEmail, "restore-account");

        var answers = new List<string>();
        async Task RefusedAsync(Guid userId, string token, string because, string newPassword = "a long new passphrase 31") =>
            answers.Add(await TokenInvalidAsync(
                await host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId, token, newPassword }, Cancel), because));

        await RefusedAsync(ali, "not-a-token", "malformed");
        await RefusedAsync(ali, Tampered(restore), "tampered");
        await RefusedAsync(ali, revert, "another kind: the account's own revert token");
        await RefusedAsync(ali, saraRestore, "another user's token");
        await RefusedAsync(saraId, restore, "a valid token with another user's ID");
        await RefusedAsync(ali, "not-a-token", "malformed, with a weak password: the token comes first", "short");

        (await host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId = ali, token = restore, newPassword = "the kept account pass 41" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await RefusedAsync(ali, restore, "used");
        await RefusedAsync(ali, sameDeletion, "an active account (the same deletion's other email)");

        var device = Guid.CreateVersion7();
        var signedIn = host.Authorized(device, AccessOf(await host.LoginAsync(device, aliEmail, "the kept account pass 41")));
        (await signedIn.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(signedIn, "delete_account", "the kept account pass 41")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await RefusedAsync(ali, sameDeletion, "an older deletion's link");

        host.Time.Advance(TimeSpan.FromDays(30));
        await RefusedAsync(saraId, saraRestore, "at purge_after, before any purge");
        await using (var scope = host.Services.CreateAsyncScope())
        {
            (await scope.ServiceProvider.GetRequiredService<Kitaab.Application.Abstractions.ICommandHandler<Kitaab.Application.Identity.PurgeAccountsCommand, Kitaab.Application.Identity.PurgeAccountsResult>>()
                .HandleAsync(new Kitaab.Application.Identity.PurgeAccountsCommand(), Cancel)).Purged.ShouldBeGreaterThan(0);
        }

        await RefusedAsync(saraId, saraRestore, "purged");

        // The same answer as every email-change link refusal.
        answers.Add(await TokenInvalidAsync(await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId = ali, token = "not-a-token" }, Cancel), "a confirm refusal"));
        answers.Distinct(StringComparer.Ordinal).ShouldHaveSingleItem("every refusal looks the same");
    }

    /// <summary>
    /// The endpoints that need a reauthToken, each with a body that succeeds for a verified account with a password,
    /// and a well-formed body its handler would refuse with a 400 (none for the unlink, which has no body).
    /// </summary>
    private static readonly ReauthEndpoint[] ReauthEndpoints =
    [
        new(HttpMethod.Post, "/v1/me/password", "change_password", _ => new { newPassword = $"a brand new passphrase {Guid.CreateVersion7():N}" }, new { newPassword = "short" }),
        new(HttpMethod.Post, "/v1/me/email", "change_email", _ => new { newEmail = NewEmail("new") }, new { newEmail = "not an address" }),
        LinkGoogle,
        new(HttpMethod.Delete, "/v1/me/google", "unlink_google", _ => null, null),

        // Last: a successful deletion ends the account's sessions.
        new(HttpMethod.Delete, "/v1/me", "delete_account", _ => null, null),
    ];

    private static ReauthEndpoint LinkGoogle =>
        new(
            HttpMethod.Post,
            "/v1/me/google",
            "link_google",
            host => new
            {
                idToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), Guid.CreateVersion7().ToString("N"), $"ali.{Guid.CreateVersion7():N}@gmail.com")),
            },
            new { idToken = string.Empty });

    private sealed record ReauthEndpoint(HttpMethod Method, string Path, string Purpose, Func<IdentityHost, object?> Body, object? InvalidBody);

    private static Task<HttpResponseMessage> SendAsync(HttpClient client, ReauthEndpoint endpoint, string? reauthToken, IdentityHost host) =>
        client.SendAsync(IdentityHost.WithReauth(endpoint.Method, endpoint.Path, reauthToken, endpoint.Body(host)), Cancel);

    private static async Task RequestEmailChangeAsync(IdentityHost host, HttpClient client, string newEmail)
    {
        (await client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(client, "change_email"), new { newEmail }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
    }

    private async Task<string> RevertTokenOfAsync(IdentityHost host, Guid userId)
    {
        await using var db = host.Database();
        var oldEmail = (await db.EmailChanges.AsNoTracking().SingleAsync(c => c.UserId == userId, Cancel)).OldEmail;
        return (await IdentityHost.LinkAsync(mail, oldEmail, "revert-email")).Token;
    }

    /// <summary>Checks a 400 with <c>token: ["token_invalid"]</c>; returns the body without its per-request IDs.</summary>
    private static async Task<string> TokenInvalidAsync(HttpResponseMessage response, string because)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest, $"{because}: {text}");
        var root = JsonDocument.Parse(text).RootElement;
        root.GetProperty("code").GetString().ShouldBe("validation_failed", because);
        root.GetProperty("errors").GetProperty("token")[0].GetString().ShouldBe("token_invalid", because);
        return string.Join("|", root.EnumerateObject().Where(p => p.Name is not ("correlationId" or "instance" or "traceId")).Select(p => $"{p.Name}={p.Value.GetRawText()}"));
    }

    /// <summary>The token with one character of its signature changed (a middle one, so the decoded bytes change).</summary>
    private static string Tampered(string token)
    {
        var at = token.LastIndexOf('.') + ((token.Length - token.LastIndexOf('.')) / 2);
        return string.Concat(token.AsSpan(0, at), token[at] == 'A' ? "B" : "A", token.AsSpan(at + 1));
    }

    /// <summary>The matrix row of a request's method and path (route groups with an empty pattern end in a slash: "/v1/me/").</summary>
    private static Access AccessFor(string key) => Matrix.TryGetValue(key, out var access) ? access : Matrix[key + "/"];

    /// <summary>Records a reauthToken as used, as the handler of a parallel request that won would have.</summary>
    private static async Task SpendAsync(IdentityHost host, string reauthToken)
    {
        var jwt = new JsonWebToken(reauthToken);
        await using var db = host.Database();
        db.UsedReauthTokens.Add(new Kitaab.Infrastructure.Persistence.Identity.UsedReauthTokenEntity
        {
            Jti = Guid.Parse(jwt.Id),
            SessionId = Guid.Parse(jwt.GetClaim("sid").Value),
            UsedAt = host.Time.GetUtcNow(),
            ExpiresAt = jwt.ValidTo,
        });
        await db.SaveChangesAsync(Cancel);
    }

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static string AccessOf(JsonElement pair) => pair.GetProperty("accessToken").GetString()!;

    private static string SessionOf(string accessToken) => new JsonWebToken(accessToken).GetClaim("sid").Value;

    private static IEnumerable<(HttpMethod Method, string Path)> SignedInRequests(Guid someSession) =>
    [
        (HttpMethod.Post, "/v1/auth/logout"),
        (HttpMethod.Get, "/v1/sessions"),
        (HttpMethod.Delete, $"/v1/sessions/{someSession}"),
        (HttpMethod.Delete, "/v1/sessions"),
        (HttpMethod.Post, "/v1/auth/reauth"),
        (HttpMethod.Get, "/v1/me"),
        (HttpMethod.Patch, "/v1/me"),
        (HttpMethod.Post, "/v1/me/password"),
        (HttpMethod.Post, "/v1/me/google"),
        (HttpMethod.Delete, "/v1/me/google"),
        (HttpMethod.Post, "/v1/me/email"),
        (HttpMethod.Get, "/v1/entitlements"),
        (HttpMethod.Delete, "/v1/me"),
    ];

    private static async Task ExpectAsync(HttpClient client, HttpMethod method, string path, string? token, string code)
    {
        using var request = new HttpRequestMessage(method, path);
        if (token is not null)
        {
            request.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", token);
        }

        var response = await client.SendAsync(request, Cancel);
        response.Headers.WwwAuthenticate.ToString().ShouldStartWith("Bearer", customMessage: $"{method} {path}");
        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.Unauthorized, code);
    }

    private static string TokenWithTestKey(Guid userId, string sessionId, DateTimeOffset issuedAt, string issuer = Api.ApiFactory.BaseUrl)
    {
        var key = ECDsa.Create();
        key.ImportFromPem(Api.TestSecrets.SigningKeyPem);
        return Token(key, Api.TestSecrets.Kid, userId, sessionId, issuedAt, issuer);
    }

    private static string Token(ECDsa key, string kid, Guid userId, string sessionId, DateTimeOffset issuedAt, string issuer = Api.ApiFactory.BaseUrl) =>
        new JsonWebTokenHandler { SetDefaultTimesOnTokenCreation = false }.CreateToken(new SecurityTokenDescriptor
        {
            Issuer = issuer,
            Audience = "kitaab-app",
            IssuedAt = issuedAt.UtcDateTime,
            NotBefore = issuedAt.UtcDateTime,
            Expires = issuedAt.AddMinutes(15).UtcDateTime,
            TokenType = "at+jwt",
            SigningCredentials = new SigningCredentials(new ECDsaSecurityKey(key) { KeyId = kid }, SecurityAlgorithms.EcdsaSha256),
            Claims = new Dictionary<string, object>
            {
                [JwtRegisteredClaimNames.Sub] = userId.ToString("D"),
                ["sid"] = sessionId,
                [JwtRegisteredClaimNames.Jti] = Guid.CreateVersion7().ToString("D"),
            },
        });
}
