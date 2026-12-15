using System.Buffers.Binary;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Kitaab.Domain.Identity;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The 2A endpoints end to end on PostgreSQL and Mailpit (PLAN §19 Phase 2 items 1, 3, 4; §10.2). Each
/// test has its own database and host.
/// </summary>
public sealed class IdentityFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "ali") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    [Fact]
    public async Task Sign_up_verify_and_sign_in_with_the_verification_email_in_English()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        var device = Guid.CreateVersion7();

        var register = await host.App(device).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel);
        register.StatusCode.ShouldBe(HttpStatusCode.Accepted);
        (await register.Content.ReadAsStringAsync(Cancel)).ShouldBeEmpty();
        (await host.DispatchOutboxAsync()).ShouldBe(1);

        var (userId, token, message) = await IdentityHost.LinkAsync(mail, email, "verify-email");
        message.Subject.ShouldBe("Confirm your email for Budget Tracker");
        message.HTML.ShouldContain("<html lang=\"en\" dir=\"ltr\">");
        message.HTML.ShouldContain("data-pm-no-track");
        message.Text.ShouldContain($"https://site.example.test/verify-email#u={userId:D}&t=", Case.Sensitive, "the token is in the fragment");
        var headers = await mail.HeadersAsync(message.ID, Cancel);
        headers["X-Pm-Message-Stream"].ShouldBe(["outbound"]);
        headers["X-Pm-Tracklinks"].ShouldBe(["None"]);
        headers["Content-Language"].ShouldBe(["en"]);

        // The website posts the fragment's token in a body, with no app headers.
        (await host.Browser().PostAsJsonAsync("/v1/auth/email/verify", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        var reused = await host.Browser().PostAsJsonAsync("/v1/auth/email/verify", new { userId, token }, Cancel);
        await ShouldBeValidationAsync(reused, "token", "token_invalid");

        var pair = await host.LoginAsync(device, email);
        pair.GetProperty("user").GetProperty("emailVerified").GetBoolean().ShouldBeTrue();
        pair.GetProperty("user").GetProperty("id").GetGuid().ShouldBe(userId);
        var sessions = await host.Authorized(device, pair.GetProperty("accessToken").GetString()!).GetFromJsonAsync<JsonElement>("/v1/sessions", Cancel);
        sessions.GetArrayLength().ShouldBe(1);
        sessions[0].GetProperty("current").GetBoolean().ShouldBeTrue();
    }

    [Fact]
    public async Task The_verification_email_in_Urdu_is_right_to_left_with_the_link_and_time_isolated()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ayesha");

        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "ur" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();

        var (_, _, message) = await IdentityHost.LinkAsync(mail, email, "verify-email");
        message.Subject.ShouldBe("بجٹ ٹریکر کے لیے اپنی ای میل کی تصدیق کریں");
        message.HTML.ShouldContain("<html lang=\"ur\" dir=\"rtl\">");
        message.HTML.ShouldContain("dir=\"ltr\">https://site.example.test/verify-email#u=");
        (await mail.HeadersAsync(message.ID, Cancel))["Content-Language"].ShouldBe(["ur"]);
    }

    [Fact]
    public async Task Existing_and_unknown_addresses_get_the_same_answers()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var existing = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, existing);
        var client = host.App(Guid.CreateVersion7());

        // A fresh address for each step: registering one creates its account, so it can't stand in for
        // "unknown" afterwards. The resend and forgot addresses are never registered.
        var neverRegistered = new List<string>();
        foreach (var (path, makeBody) in new (string, Func<string, object>)[]
                 {
                     ("/v1/auth/register", e => new { email = e, password = IdentityHost.Password, locale = "en" }),
                     ("/v1/auth/email/resend", e => new { email = e }),
                     ("/v1/auth/password/forgot", e => new { email = e }),
                 })
        {
            var unknown = NewEmail("nobody");
            if (path != "/v1/auth/register")
            {
                neverRegistered.Add(unknown);
            }

            var known = await client.PostAsJsonAsync(path, makeBody(existing), Cancel);
            var notKnown = await client.PostAsJsonAsync(path, makeBody(unknown), Cancel);
            notKnown.StatusCode.ShouldBe(known.StatusCode, path);
            known.StatusCode.ShouldBe(HttpStatusCode.Accepted, path);
            (await notKnown.Content.ReadAsStringAsync(Cancel)).ShouldBe(await known.Content.ReadAsStringAsync(Cancel), path);
            HeaderNames(notKnown).ShouldBe(HeaderNames(known), path);
        }

        // An address reserved for another account's revert (ADR-0029; owner's review of push 4) answers the same,
        // and nothing is created or sent.
        var reserved = NewEmail("reserved");
        await EmailChangeFlowTests.ChangeAwayAsync(host, mail, reserved);
        var reservedBefore = (await mail.WaitForAsync(reserved, 3, Cancel)).Count;
        var registerReserved = await client.PostAsJsonAsync("/v1/auth/register", new { email = reserved, password = IdentityHost.Password, locale = "en" }, Cancel);
        var registerFree = await client.PostAsJsonAsync("/v1/auth/register", new { email = NewEmail("free"), password = IdentityHost.Password, locale = "en" }, Cancel);
        registerReserved.StatusCode.ShouldBe(HttpStatusCode.Accepted);
        registerFree.StatusCode.ShouldBe(registerReserved.StatusCode);
        (await registerReserved.Content.ReadAsStringAsync(Cancel)).ShouldBe(await registerFree.Content.ReadAsStringAsync(Cancel));
        HeaderNames(registerReserved).ShouldBe(HeaderNames(registerFree));
        await host.DispatchOutboxAsync();
        (await mail.ToAsync(reserved, Cancel)).Count.ShouldBe(reservedBefore, "no email to a reserved address");
        await using (var db = host.Database())
        {
            var normalized = EmailAddresses.Normalize(reserved);
            (await db.Users.CountAsync(u => u.NormalizedEmail == normalized, Cancel)).ShouldBe(0);
        }

        var neverSignedUp = NewEmail("nobody");
        neverRegistered.Add(neverSignedUp);
        var wrongPassword = await host.LoginResponseAsync(Guid.CreateVersion7(), existing, "not the password 42");
        var unknownEmail = await host.LoginResponseAsync(Guid.CreateVersion7(), neverSignedUp, "not the password 42");
        wrongPassword.StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        unknownEmail.StatusCode.ShouldBe(wrongPassword.StatusCode);
        (await ProblemWithoutIdsAsync(unknownEmail)).ShouldBe(await ProblemWithoutIdsAsync(wrongPassword));

        // The owner of the existing address heard about the registration attempt and the reset request.
        await host.DispatchOutboxAsync();
        var subjects = (await mail.WaitForAsync(existing, 3, Cancel)).Select(m => m.Subject).ToList();
        subjects.ShouldContain("You already have a Budget Tracker account");
        subjects.ShouldContain("Reset your Budget Tracker password");
        foreach (var address in neverRegistered)
        {
            (await mail.ToAsync(address, Cancel)).ShouldBeEmpty(address);
        }
    }

    [Fact]
    public async Task A_second_device_gets_the_new_sign_in_email_once_and_the_first_sign_in_ever_gets_none()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var phone = Guid.CreateVersion7();
        var tablet = Guid.CreateVersion7();

        // The app signs in right after registering.
        await host.LoginAsync(phone, email);
        await host.LoginAsync(phone, email);
        await host.DispatchOutboxAsync();
        (await mail.WaitForAsync(email, 1, Cancel)).Select(m => m.Subject).ShouldBe(["Confirm your email for Budget Tracker"]);

        await host.LoginAsync(tablet, email);
        await host.LoginAsync(tablet, email);
        await host.LoginAsync(phone, email);
        await host.DispatchOutboxAsync();

        var newSignIns = (await mail.WaitForAsync(email, 2, Cancel)).Where(m => m.Subject.StartsWith("New sign-in", StringComparison.Ordinal)).ToList();
        var message = await mail.GetAsync(newSignIns.ShouldHaveSingleItem().ID, Cancel);
        message.Text.ShouldContain("Device name: “Redmi Note 11” (Android)");
        message.Text.ShouldContain("PKT");
    }

    [Fact]
    public async Task A_password_reset_sets_the_password_ends_every_session_and_sends_the_security_email()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var pair = await host.LoginAsync(phone, email);

        await host.App(phone).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");

        var weak = await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "short" }, Cancel);
        await ShouldBeValidationAsync(weak, "newPassword", "password_too_short");
        const string NewPassword = "a brand new passphrase 7";
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = NewPassword }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await ShouldBeValidationAsync(
            await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = NewPassword }, Cancel), "token", "token_invalid");

        var revoked = await host.Authorized(phone, pair.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel);
        await ShouldBeProblemAsync(revoked, HttpStatusCode.Unauthorized, "auth_session_revoked");
        (await host.LoginResponseAsync(phone, email)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        await host.LoginAsync(phone, email, NewPassword);

        await host.DispatchOutboxAsync();
        (await mail.WaitForAsync(email, 3, Cancel)).Select(m => m.Subject).ShouldContain("Your Budget Tracker password was reset");
    }

    [Fact]
    public async Task Refresh_rotates_returns_the_same_successor_within_60_s_and_revokes_on_reuse_after()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var first = (await host.LoginAsync(phone, email)).GetProperty("refreshToken").GetString()!;

        var second = await RefreshAsync(host, phone, first);
        second.StatusCode.ShouldBe(HttpStatusCode.OK);
        second.Headers.CacheControl!.NoStore.ShouldBeTrue();
        var successor = (await second.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("refreshToken").GetString()!;

        host.Time.Advance(TimeSpan.FromSeconds(60));
        var again = await (await RefreshAsync(host, phone, first)).Content.ReadFromJsonAsync<JsonElement>(Cancel);
        again.GetProperty("refreshToken").GetString().ShouldBe(successor);

        host.Time.Advance(TimeSpan.FromSeconds(1));
        await ShouldBeProblemAsync(await RefreshAsync(host, phone, first), HttpStatusCode.Unauthorized, "auth_refresh_reuse_detected");
        await ShouldBeProblemAsync(await RefreshAsync(host, phone, successor), HttpStatusCode.Unauthorized, "auth_session_revoked");

        await using var db = host.Database();
        (await db.AuditEvents.CountAsync(e => e.EventType == "refresh_reuse_detected", Cancel)).ShouldBe(1);
    }

    [Fact]
    public async Task Refresh_tokens_are_stored_only_as_their_SHA_256()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var refresh = (await host.LoginAsync(Guid.CreateVersion7(), email)).GetProperty("refreshToken").GetString()!;

        await using var db = host.Database();
        var row = await db.RefreshTokens.SingleAsync(Cancel);
        row.TokenHash.ShouldBe(SHA256.HashData(Encoding.UTF8.GetBytes(refresh)));
        row.SuccessorProtected.ShouldBeNull();
    }

    [Fact]
    public async Task Passwords_are_hashed_with_Identity_V3_HMAC_SHA512_at_210000_iterations()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);

        await using var db = host.Database();
        var hash = Convert.FromBase64String((await db.Users.SingleAsync(Cancel)).PasswordHash!);
        hash[0].ShouldBe((byte)0x01, "V3 format marker");
        BinaryPrimitives.ReadUInt32BigEndian(hash.AsSpan(1, 4)).ShouldBe(2u, "KeyDerivationPrf.HMACSHA512");
        BinaryPrimitives.ReadUInt32BigEndian(hash.AsSpan(5, 4)).ShouldBe(210_000u);
        BinaryPrimitives.ReadUInt32BigEndian(hash.AsSpan(9, 4)).ShouldBe(16u, "128-bit salt");
    }

    [Fact]
    public async Task The_Data_Protection_keys_are_in_the_database_encrypted_with_the_certificate()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);

        await using var db = host.Database();
        var key = await db.DataProtectionKeys.FirstAsync(Cancel);
        key.Xml.ShouldNotBeNull();
        DataProtectionTests.ShouldBeEncryptedWithTheTestCertificate(key.Xml);
    }

    [Fact]
    public async Task One_email_normalization_for_the_lookup_the_delay_and_the_per_address_limit()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail, new Dictionary<string, string?> { ["Identity:AccountEmailsPerAddressPerHour"] = "2" });
        var id = Guid.CreateVersion7().ToString("N");
        var stored = $"Ali.Khan.{id}@Example.com";
        await host.CreateVerifiedAccountAsync(mail, stored);

        // The lookup: any case signs in.
        await host.LoginAsync(Guid.CreateVersion7(), $"ali.khan.{id}@example.COM");

        // The delay: failures in one case delay another.
        var stranger = Guid.CreateVersion7();
        for (var i = 0; i < 5; i++)
        {
            var variant = i % 2 == 0 ? $"ALI.KHAN.{id.ToUpperInvariant()}@EXAMPLE.COM" : $"ali.khan.{id}@example.com";
            (await host.LoginResponseAsync(stranger, variant, "wrong password 1234")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        }

        await ShouldBeProblemAsync(await host.LoginResponseAsync(stranger, stored), HttpStatusCode.TooManyRequests, "rate_limited");

        // The per-address limit (2 an hour here; the account's own registration used 1): case variants share it.
        var client = host.App(Guid.CreateVersion7());
        (await client.PostAsJsonAsync("/v1/auth/password/forgot", new { email = $"ALI.khan.{id}@example.com" }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await ShouldBeProblemAsync(
            await client.PostAsJsonAsync("/v1/auth/password/forgot", new { email = $"ali.KHAN.{id}@EXAMPLE.com" }, Cancel), HttpStatusCode.TooManyRequests, "rate_limited");
    }

    [Fact]
    public async Task The_delay_answers_429_with_Retry_After_and_the_users_own_phone_skips_it()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        await host.LoginAsync(phone, email);
        var attacker = Guid.CreateVersion7();
        for (var i = 0; i < 5; i++)
        {
            (await host.LoginResponseAsync(attacker, email, "wrong password 1234")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        }

        var limited = await host.LoginResponseAsync(attacker, email);
        await ShouldBeProblemAsync(limited, HttpStatusCode.TooManyRequests, "rate_limited");
        limited.Headers.RetryAfter!.Delta.ShouldBe(TimeSpan.FromSeconds(2));

        await host.LoginAsync(phone, email);
    }

    [Fact]
    public async Task A_breached_password_is_refused_and_only_a_padded_5_character_prefix_leaves()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        const string Breached = "a breached passphrase 9";
        host.Hibp.Breached.Add(Breached);

        var response = await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = NewEmail(), password = Breached, locale = "en" }, Cancel);

        await ShouldBeValidationAsync(response, "password", "password_breached");
        var path = host.Hibp.RequestedPaths.ShouldHaveSingleItem();
        path.ShouldMatch("^/range/[0-9A-F]{5}$");
        host.Hibp.PaddingHeaders.ShouldBe(["true"]);
    }

    [Fact]
    public async Task When_HIBP_is_down_the_check_fails_open_and_logs_nothing_about_the_password()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        host.Hibp.Down = true;
        const string Password = "nobody would guess this 77";

        var response = await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = NewEmail(), password = Password, locale = "en" }, Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.Accepted);
        host.Hibp.RequestedPaths.Count.ShouldBe(2, "two attempts");
        var warning = host.Logs.Events.Where(e => e.MessageTemplate.Text.Contains("HIBP", StringComparison.Ordinal)).ShouldHaveSingleItem();
        warning.Level.ShouldBe(Serilog.Events.LogEventLevel.Warning);
        var json = host.Logs.Json();
        json.ShouldNotContain(Password);
        json.ShouldNotContain("/range/");
    }

    [Fact]
    public async Task Sessions_list_revoke_one_and_revoke_the_others_and_another_users_session_is_not_found()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var ali = NewEmail();
        var sara = NewEmail("sara");
        await host.CreateVerifiedAccountAsync(mail, ali);
        await host.CreateVerifiedAccountAsync(mail, sara);
        var phone = Guid.CreateVersion7();
        var laptop = Guid.CreateVersion7();
        var tablet = Guid.CreateVersion7();
        var aliPhone = host.Authorized(phone, (await host.LoginAsync(phone, ali)).GetProperty("accessToken").GetString()!);
        var aliLaptopToken = (await host.LoginAsync(laptop, ali)).GetProperty("accessToken").GetString()!;
        await host.LoginAsync(tablet, ali);
        var saraDevice = Guid.CreateVersion7();
        var saraClient = host.Authorized(saraDevice, (await host.LoginAsync(saraDevice, sara)).GetProperty("accessToken").GetString()!);
        var saraSession = (await saraClient.GetFromJsonAsync<JsonElement>("/v1/sessions", Cancel))[0].GetProperty("id").GetGuid();

        var list = await aliPhone.GetFromJsonAsync<JsonElement>("/v1/sessions", Cancel);
        list.GetArrayLength().ShouldBe(3);
        // The laptop's session, from its own token's sid claim: the list is ordered by last_seen_at, which
        // the frozen clock makes equal for all three.
        var laptopSession = Guid.Parse(new Microsoft.IdentityModel.JsonWebTokens.JsonWebToken(aliLaptopToken).GetClaim("sid").Value);
        list.EnumerateArray().Select(s => s.GetProperty("id").GetGuid()).ShouldContain(laptopSession);

        await ShouldBeProblemAsync(await aliPhone.DeleteAsync($"/v1/sessions/{saraSession}", Cancel), HttpStatusCode.NotFound, "not_found");
        (await aliPhone.DeleteAsync($"/v1/sessions/{laptopSession}", Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        (await aliPhone.DeleteAsync("/v1/sessions", Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await aliPhone.GetFromJsonAsync<JsonElement>("/v1/sessions", Cancel)).GetArrayLength().ShouldBe(1);
        (await saraClient.GetFromJsonAsync<JsonElement>("/v1/sessions", Cancel)).GetArrayLength().ShouldBe(1);
    }

    [Fact]
    public async Task Logout_ends_the_session_so_its_access_token_stops_working()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, (await host.LoginAsync(phone, email)).GetProperty("accessToken").GetString()!);

        (await client.PostAsync("/v1/auth/logout", null, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await ShouldBeProblemAsync(await client.GetAsync("/v1/sessions", Cancel), HttpStatusCode.Unauthorized, "auth_session_revoked");
        await using var db = host.Database();
        (await db.Sessions.SingleAsync(Cancel)).RevokeReason.ShouldBe("signed_out");
    }

    [Fact]
    public async Task Audit_events_hold_no_email_password_or_token()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        await host.LoginResponseAsync(phone, email, "wrong password 1234");
        var refresh = (await host.LoginAsync(phone, email)).GetProperty("refreshToken").GetString()!;

        await using var db = host.Database();
        var events = await db.AuditEvents.AsNoTracking().OrderBy(e => e.Id).ToListAsync(Cancel); // identity column: insertion order
        events.Select(e => e.EventType).ShouldBe(["account_registered", "email_verified", "sign_in_failed", "sign_in_succeeded"]);
        foreach (var audit in events)
        {
            audit.Details.ShouldNotContain("@");
            audit.Details.ShouldNotContain(IdentityHost.Password);
            audit.Details.ShouldNotContain(refresh);
            audit.CorrelationId.ShouldNotBeNullOrEmpty();
        }
    }

    [Fact]
    public async Task The_ADR_0012_reasons_and_the_one_active_session_per_device_rule_hold_in_the_database()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        await host.LoginAsync(phone, email);
        await host.LoginAsync(phone, email);

        await using var db = host.Database();
        // No ordering: the frozen clock gives both sessions the same created_at.
        var sessions = await db.Sessions.AsNoTracking().ToListAsync(Cancel);
        sessions.Select(s => s.RevokeReason).ShouldBe([Sessions.ToStored(SessionEndReason.Replaced), null], ignoreOrder: true);
    }

    private static async Task<HttpResponseMessage> RefreshAsync(IdentityHost host, Guid device, string refreshToken) =>
        await host.App(device).PostAsJsonAsync("/v1/auth/refresh", new { refreshToken, deviceId = device }, Cancel);

    private static string[] HeaderNames(HttpResponseMessage response) =>
        [.. response.Headers.Concat(response.Content.Headers).Select(h => h.Key)
            .Where(name => name is not ("Date" or "X-Correlation-Id")).Order(StringComparer.Ordinal)];

    private static async Task<string> ProblemWithoutIdsAsync(HttpResponseMessage response)
    {
        var problem = (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).EnumerateObject()
            .Where(p => p.Name is not ("correlationId" or "instance"))
            .Select(p => $"{p.Name}={p.Value.GetRawText()}");
        return string.Join("|", problem);
    }

    internal static async Task ShouldBeProblemAsync(HttpResponseMessage response, HttpStatusCode status, string code)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(status, text);
        JsonDocument.Parse(text).RootElement.GetProperty("code").GetString().ShouldBe(code, text);
    }

    internal static async Task ShouldBeValidationAsync(HttpResponseMessage response, string field, string code)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest, text);
        var root = JsonDocument.Parse(text).RootElement;
        root.GetProperty("code").GetString().ShouldBe("validation_failed", text);
        root.GetProperty("errors").GetProperty(field)[0].GetString().ShouldBe(code, text);
    }
}
