using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Hangfire;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Identity;
using Kitaab.Infrastructure.Jobs;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Npgsql;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The daily purge and retention on PostgreSQL (F37, ADR-0020, the 2B2 plan): the leftover scan over every table of
/// every schema, the purge's logs and traces, a failing account, a row held by a restore, the indexes the purge's
/// lookups use, and retention's cutoffs.
/// </summary>
public sealed class PurgeFlowTests(PostgresServer postgres, MailServer mail)
{
    private const string WrongPassword = "a wrong guess pass 4646";

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string AccessOf(JsonElement pair) => pair.GetProperty("accessToken").GetString()!;

    /// <summary>
    /// Counts, per table of every non-system schema (from information_schema, so later schemas are covered), the rows
    /// whose whole text contains <paramref name="needle"/>, ignoring case. One literal query: query_to_xml runs the
    /// per-table count. Returns "schema.table=count" for each table with a hit, and every table scanned.
    /// </summary>
    private static async Task<(List<string> Hits, List<string> Tables)> ScanAsync(NpgsqlConnection connection, string needle)
    {
        const string Sql = """
            select format('%I.%I', table_schema, table_name),
                   (xpath('/row/c/text()', query_to_xml(
                        format('select count(*) as c from %I.%I t where strpos(lower(t::text), lower(%L)) > 0', table_schema, table_name, @needle),
                        false, true, '')))[1]::text::bigint
            from information_schema.tables
            where table_type = 'BASE TABLE' and table_schema not in ('pg_catalog', 'information_schema')
            order by 1
            """;
        await using var command = new NpgsqlCommand(Sql, connection);
        command.Parameters.AddWithValue("needle", needle);
        var (hits, tables) = (new List<string>(), new List<string>());
        await using var reader = await command.ExecuteReaderAsync(Cancel);
        while (await reader.ReadAsync(Cancel))
        {
            tables.Add(reader.GetString(0));
            if (reader.GetInt64(1) > 0)
            {
                hits.Add($"{reader.GetString(0)}={reader.GetInt64(1)}");
            }
        }

        return (hits, tables);
    }

    private static async Task<long> ThrottleRowsAsync(NpgsqlConnection connection, byte[] emailHash)
    {
        await using var command = new NpgsqlCommand("select count(*) from identity.login_throttle where email_hash = @hash", connection);
        command.Parameters.AddWithValue("hash", emailHash);
        return (long)(await command.ExecuteScalarAsync(Cancel))!;
    }

    private static Task<HttpResponseMessage> LoginAsync(IdentityHost host, Guid deviceId, string deviceName, string email, string password) =>
        host.App(deviceId).PostAsJsonAsync(
            "/v1/auth/login",
            new { email, password, device = new { deviceId, deviceName, platform = "android", appVersion = IdentityHost.AppVersion } },
            Cancel);

    private static async Task<JsonElement> OkJsonAsync(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync(Cancel);
        response.StatusCode.ShouldBe(HttpStatusCode.OK, text);
        return JsonDocument.Parse(text).RootElement.Clone();
    }

    /// <summary>The newest email to <paramref name="address"/> linking to <paramref name="page"/>, waiting for Hangfire to send it.</summary>
    private async Task<(Guid UserId, string Token)> WaitForLinkAsync(string address, string page)
    {
        var until = DateTime.UtcNow.AddSeconds(90);
        while (true)
        {
            try
            {
                var (userId, token, _) = await IdentityHost.LinkAsync(mail, address, page);
                return (userId, token);
            }
            catch (InvalidOperationException) when (DateTime.UtcNow < until)
            {
                await Task.Delay(500, Cancel);
            }
        }
    }

    private static async Task WaitUntilAsync(Func<Task<bool>> done, string what)
    {
        var until = DateTime.UtcNow.AddSeconds(120);
        while (!await done())
        {
            DateTime.UtcNow.ShouldBeLessThan(until, $"timed out waiting for {what}");
            await Task.Delay(500, Cancel);
        }
    }

    private static async Task<long> CountAsync(NpgsqlConnection connection, string sql, params (string Name, object Value)[] parameters)
    {
        await using var command = new NpgsqlCommand(sql, connection);
        foreach (var (name, value) in parameters)
        {
            command.Parameters.AddWithValue(name, value);
        }

        return (long)(await command.ExecuteScalarAsync(Cancel))!;
    }

    /// <summary>
    /// The owner's leftover scan (2B2 items 2-4 and push 3's additions): the purged account makes its data through the
    /// real flows, every needle is unique to it, every needle (but one, named below) is found before the purge, and
    /// none after, in any table of any schema, Hangfire's included; nor in the purge's own logs and traces.
    /// </summary>
    [Fact]
    public async Task The_purge_leaves_no_ID_address_Google_account_or_device_of_the_account_in_any_table_log_or_trace()
    {
        var spans = new List<Activity>();
        var collecting = false;
        using var listener = new ActivityListener
        {
            ShouldListenTo = _ => true,
            Sample = (ref ActivityCreationOptions<ActivityContext> _) => ActivitySamplingResult.AllDataAndRecorded,
            ActivityStopped = activity =>
            {
                lock (spans)
                {
                    if (collecting)
                    {
                        spans.Add(activity);
                    }
                }
            },
        };
        ActivitySource.AddActivityListener(listener);

        // Hangfire for real: the outbox is dispatched by its jobs, and the purge is triggered through it.
        await using var host = await IdentityHost.StartAsync(postgres, mail, new Dictionary<string, string?> { ["Jobs:RunServer"] = "true" }, realOutboxTrigger: true);
        var unique = Guid.CreateVersion7().ToString("N");
        var oldEmail = $"purged.old.{unique}@example.com";
        var newEmail = $"purged.new.{unique}@example.com";
        var gmail = $"purged.google.{unique}@gmail.com";
        var sub = $"purgedsub{unique}";
        var deviceId = Guid.CreateVersion7();
        var deviceName = $"Purged phone {unique}";

        // Another account, on its own device, which must keep everything.
        var otherEmail = $"kept.{Guid.CreateVersion7():N}@example.com";
        var otherDevice = Guid.CreateVersion7();
        var otherId = (await host.CreateSignedInConfirmedAccountAsync(mail, otherEmail, otherDevice)).GetProperty("user").GetProperty("id").GetGuid();

        // Sign-up, and a sign-in on its own device; the verify link opened in the signed-in app.
        (await host.App(deviceId).PostAsJsonAsync("/v1/auth/register", new { email = oldEmail, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var first = await OkJsonAsync(await LoginAsync(host, deviceId, deviceName, oldEmail, IdentityHost.Password));
        var userId = first.GetProperty("user").GetProperty("id").GetGuid();
        var client = host.Authorized(deviceId, AccessOf(first));
        var (_, verify) = await WaitForLinkAsync(oldEmail, "verify-email");
        (await client.PostAsJsonAsync("/v1/auth/email/verify", new { userId, token = verify }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        // An email change, confirmed: the old address goes into email_changes (and is reserved).
        (await client.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", await IdentityHost.ReauthAsync(client, "change_email"), new { newEmail }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var (_, confirm) = await WaitForLinkAsync(newEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token = confirm }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await WaitForLinkAsync(oldEmail, "revert-email");

        // A Google link (its address is the link's display name).
        (await client.SendAsync(
            IdentityHost.WithReauth(
                HttpMethod.Post, "/v1/me/google", await IdentityHost.ReauthAsync(client, "link_google"),
                new { idToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), sub, gmail)) }),
            Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        // A refresh-token reuse after the 60 s grace: the real refresh_reuse_detected event, with details.user_id.
        await OkJsonAsync(await host.App(deviceId).PostAsJsonAsync(
            "/v1/auth/refresh", new { refreshToken = first.GetProperty("refreshToken").GetString(), deviceId }, Cancel));
        host.Time.Advance(TimeSpan.FromSeconds(61));
        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.App(deviceId).PostAsJsonAsync("/v1/auth/refresh", new { refreshToken = first.GetProperty("refreshToken").GetString(), deviceId }, Cancel),
            HttpStatusCode.Unauthorized, "auth_refresh_reuse_detected");

        // Signed in again on its device; a re-auth (used_reauth_tokens), and the deletion.
        var again = host.Authorized(deviceId, AccessOf(await OkJsonAsync(await LoginAsync(host, deviceId, deviceName, newEmail, IdentityHost.Password))));
        (await again.SendAsync(
            IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(again, "delete_account")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var (_, restore) = await WaitForLinkAsync(newEmail, "restore-account");

        // Failed logins on the current and the old address. After the deletion, so no later success clears them: a
        // sign-in or a re-auth clears the address's delay. Login claims the attempt before it checks anything else.
        (await LoginAsync(host, deviceId, deviceName, newEmail, WrongPassword)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        (await LoginAsync(host, deviceId, deviceName, oldEmail, WrongPassword)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);

        await using var npgsql = new NpgsqlConnection(host.ConnectionString);
        await npgsql.OpenAsync(Cancel);
        await WaitUntilAsync(async () => await CountAsync(npgsql, "select count(*) from notifications.outbox_messages where processed_at is null") == 0, "the outbox");

        // Before: the scan must be able to fail.
        var needles = new Dictionary<string, string>(StringComparer.Ordinal)
        {
            ["user ID (D)"] = userId.ToString("D"),
            ["user ID (N)"] = userId.ToString("N"),
            ["old address"] = oldEmail,
            ["current address"] = newEmail,
            ["Google address"] = gmail,
            ["Google sub"] = sub,
            ["device name"] = deviceName,
            ["device ID"] = deviceId.ToString("D"),
        };
        var hasher = host.Services.GetRequiredService<IEmailHasher>();
        var throttleHashes = new[] { oldEmail, newEmail }.ToDictionary(e => e, e => hasher.Hash(EmailAddresses.Normalize(e)), StringComparer.Ordinal);
        var report = new List<string> { "Before the purge:" };
        List<string> tables = [];
        foreach (var (name, needle) in needles)
        {
            var (hits, scanned) = await ScanAsync(npgsql, needle);
            tables = scanned;
            report.Add($"  {name}: {(hits.Count == 0 ? "stored nowhere" : string.Join(", ", hits))}");

            // The user ID's N form (no hyphens) isn't written anywhere: every ID is stored as a uuid or as "D" text.
            // It's still checked after the purge.
            if (name != "user ID (N)")
            {
                hits.ShouldNotBeEmpty($"{name} must be found before the purge, or the scan proves nothing");
            }
        }

        foreach (var (address, hash) in throttleHashes)
        {
            var rows = await ThrottleRowsAsync(npgsql, hash);
            report.Add($"  login_throttle row for {(address == oldEmail ? "the old" : "the current")} address (by its HMAC): {rows}");
            rows.ShouldBe(1, address == oldEmail ? "the old address's throttle row" : "the current address's throttle row");
        }

        tables.ShouldContain("hangfire.job");
        tables.ShouldContain("hangfire.state");
        tables.ShouldContain("identity.audit_events");
        tables.ShouldContain("notifications.outbox_messages");
        (await CountAsync(npgsql, "select count(*) from identity.audit_events where event_type = 'refresh_reuse_detected' and details ->> 'user_id' = @id", ("id", userId.ToString("D"))))
            .ShouldBe(1, "the real reuse event, with the ID in details");
        (await CountAsync(npgsql, "select count(*) from identity.used_reauth_tokens u join identity.sessions s on s.id = u.session_id where s.user_id = @id", ("id", userId)))
            .ShouldBeGreaterThan(0);

        // The purge, through Hangfire, past purge_after. Its logs and traces are collected from here.
        host.Time.Advance(AccountDeletion.PurgeDelay + TimeSpan.FromSeconds(1));
        host.Logs.Clear();
        lock (spans)
        {
            collecting = true;
        }

        host.Services.GetRequiredService<IRecurringJobManager>().Trigger(RecurringJobsRegistration.AccountPurge);
        await WaitUntilAsync(
            async () => await CountAsync(npgsql, "select count(*) from hangfire.job where invocationdata::text like '%PurgeAccountsAsync%' and statename = 'Succeeded'") > 0,
            "the purge job");
        lock (spans)
        {
            collecting = false;
        }

        // After: nothing, anywhere.
        report.Add("After the purge:");
        foreach (var (name, needle) in needles)
        {
            var (hits, _) = await ScanAsync(npgsql, needle);
            report.Add($"  {name}: {(hits.Count == 0 ? "found nowhere" : string.Join(", ", hits))}");
            hits.ShouldBeEmpty($"{name} was left behind");
        }

        foreach (var (address, hash) in throttleHashes)
        {
            var rows = await ThrottleRowsAsync(npgsql, hash);
            report.Add($"  login_throttle row for {(address == oldEmail ? "the old" : "the current")} address (by its HMAC): {rows}");
            rows.ShouldBe(0);
        }

        var logs = host.Logs.Json();
        logs.ShouldContain("Account purge: 1 purged", customMessage: "the purge's logs were collected, or checking them proves nothing");
        string[] traces;
        lock (spans)
        {
            traces = [.. spans.Select(s => string.Join(" ", s.TagObjects.Select(t => $"{t.Key}={t.Value}").Append(s.DisplayName)))];
        }

        traces.ShouldContain(t => t.Contains("db.", StringComparison.Ordinal), "the purge's database spans were collected");
        var traceText = string.Join("\n", traces);
        foreach (var (name, needle) in needles)
        {
            logs.ShouldNotContain(needle, Case.Insensitive, $"{name} reached the purge's logs");
            traceText.ShouldNotContain(needle, Case.Insensitive, $"{name} reached the purge's traces");
        }

        report.Add($"  the purge's logs ({host.Logs.Events.Count} events) and traces ({traces.Length} spans): none of the needles");

        // The pseudonym: one per account, in actor/target and in details; the other account untouched.
        Guid pseudonym;
        await using (var db = host.Database())
        {
            pseudonym = (await db.AuditEvents.AsNoTracking().SingleAsync(e => e.EventType == AuditEvents.AccountPurged, Cancel)).TargetId!.Value;
        }

        pseudonym.ShouldNotBe(userId);
        (await CountAsync(npgsql, "select count(*) from identity.audit_events where actor_id = @p or target_id = @p", ("p", pseudonym))).ShouldBeGreaterThan(1);
        (await CountAsync(npgsql, "select count(*) from identity.audit_events where event_type = 'refresh_reuse_detected' and details ->> 'user_id' = @p", ("p", pseudonym.ToString("D"))))
            .ShouldBe(1);
        (await CountAsync(npgsql, "select count(*) from identity.users where id = @id", ("id", otherId))).ShouldBe(1);
        (await CountAsync(npgsql, "select count(*) from identity.sessions where user_id = @id", ("id", otherId))).ShouldBeGreaterThan(0);
        (await ScanAsync(npgsql, otherEmail)).Hits.ShouldNotBeEmpty();

        // The restore link is dead, and the old address is free again (the reservation ended with the purge).
        var restoreAfter = await host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId, token = restore, newPassword = "a late restore pass 77" }, Cancel);
        restoreAfter.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        (await restoreAfter.Content.ReadAsStringAsync(Cancel)).ShouldContain("token_invalid");
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email = oldEmail, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        (await CountAsync(npgsql, "select count(*) from identity.users where normalized_email = @e", ("e", EmailAddresses.Normalize(oldEmail)))).ShouldBe(1);

        // For the owner's review: the scan's before and after, in CI's "emails" artifact.
        var previews = Environment.GetEnvironmentVariable("EMAIL_PREVIEW_DIR");
        if (!string.IsNullOrEmpty(previews))
        {
            Directory.CreateDirectory(previews);
            await File.WriteAllLinesAsync(Path.Combine(previews, "purge-leftover-scan.txt"), report.Select(Redact(needles)), Cancel);
        }

        TestContext.Current.TestOutputHelper?.WriteLine(string.Join("\n", report.Select(Redact(needles))));
    }

    /// <summary>The report names each needle, never its value.</summary>
    private static Func<string, string> Redact(Dictionary<string, string> needles) =>
        line => needles.Aggregate(line, (text, needle) => text.Replace(needle.Value, $"<{needle.Key}>", StringComparison.OrdinalIgnoreCase));

    [Fact]
    public async Task A_failing_account_is_skipped_logged_without_its_ID_and_the_others_are_purged()
    {
        var failing = new FailFor();
        await using var host = await IdentityHost.StartAsync(postgres, mail, services: s => s.AddSingleton<IAccountPurgeStep>(failing));
        var accounts = new List<(Guid Id, string Email)>();
        for (var i = 0; i < 3; i++)
        {
            accounts.Add(await DeletedAccountAsync(host));
        }

        failing.UserId = accounts[1].Id;
        host.Time.Advance(AccountDeletion.PurgeDelay);
        host.Logs.Clear();

        await using (var scope = host.Services.CreateAsyncScope())
        {
            await scope.ServiceProvider.GetRequiredService<AccountDataJobs>().PurgeAccountsAsync(Cancel);
        }

        await using var db = host.Database();
        (await db.Users.AsNoTracking().Select(u => u.Id).ToListAsync(Cancel)).ShouldContain(accounts[1].Id);
        (await db.Users.AsNoTracking().CountAsync(u => u.Id == accounts[0].Id || u.Id == accounts[2].Id, Cancel)).ShouldBe(0);
        (await db.AuditEvents.AsNoTracking().CountAsync(e => e.ActorId == accounts[1].Id, Cancel)).ShouldBeGreaterThan(0, "the failing account's events weren't pseudonymized: rolled back");
        var warning = host.Logs.Events.Where(e => e.Level == Serilog.Events.LogEventLevel.Warning && e.Properties.ContainsKey("SqlState")).ShouldHaveSingleItem();
        ((Serilog.Events.ScalarValue)warning.Properties["ExceptionType"]).Value.ShouldBe(nameof(InvalidOperationException));
        ((Serilog.Events.ScalarValue)warning.Properties["SqlState"]).Value.ShouldBe("none");
        var logs = host.Logs.Json();
        logs.ShouldContain("Account purge: 2 purged, 0 skipped, 1 failed");
        foreach (var (id, email) in accounts)
        {
            logs.ShouldNotContain(id.ToString("D"), Case.Insensitive);
            logs.ShouldNotContain(email, Case.Insensitive);
        }

        logs.ShouldNotContain(FailFor.Message);

        // The next day it's tried again, and still fails alone.
        host.Time.Advance(TimeSpan.FromDays(1));
        await using (var scope = host.Services.CreateAsyncScope())
        {
            var result = await scope.ServiceProvider.GetRequiredService<ICommandHandler<PurgeAccountsCommand, PurgeAccountsResult>>()
                .HandleAsync(new PurgeAccountsCommand(), Cancel);
            (result.Purged, result.Failures.Count).ShouldBe((0, 1));
        }

        failing.Attempts.ShouldBe(2);
    }

    [Fact]
    public async Task The_purge_skips_an_account_whose_row_another_transaction_holds_and_purges_it_once_released()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var (id, _) = await DeletedAccountAsync(host);
        host.Time.Advance(AccountDeletion.PurgeDelay);

        // A restore or a revert holding the row, as FOR UPDATE does.
        await using var holder = new NpgsqlConnection(host.ConnectionString);
        await holder.OpenAsync(Cancel);
        await using var transaction = await holder.BeginTransactionAsync(Cancel);
        await using (var lockRow = new NpgsqlCommand("select id from identity.users where id = @id for update", holder, transaction))
        {
            lockRow.Parameters.AddWithValue("id", id);
            await lockRow.ExecuteScalarAsync(Cancel);
        }

        (await PurgeAsync(host)).ShouldSatisfyAllConditions(r => r.Purged.ShouldBe(0), r => r.Skipped.ShouldBe(1), r => r.Failures.ShouldBeEmpty());

        await transaction.RollbackAsync(Cancel);
        (await PurgeAsync(host)).Purged.ShouldBe(1);
    }

    /// <summary>
    /// The purge's lookups by the ID inside JSON use the partial expression indexes (reviewer, 2026-12-09): the
    /// statements the store runs, EXPLAINed with sequential scans off (the tables are tiny here).
    /// </summary>
    [Fact]
    public async Task The_purges_lookups_inside_json_use_the_partial_expression_indexes()
    {
        await using var npgsql = new NpgsqlConnection(await postgres.NewMigratedDatabaseAsync(Cancel));
        await npgsql.OpenAsync(Cancel);
        await using (var off = new NpgsqlCommand("set enable_seqscan = off", npgsql))
        {
            await off.ExecuteNonQueryAsync(Cancel);
        }

        var userId = Guid.CreateVersion7();
        const string ExplainAudit = "explain " + EfAccountPurgeStore.PseudonymizeAuditSql;
        const string ExplainOutbox = "explain " + EfAccountPurgeStore.DeleteOutboxSql;
        var audit = await PlanAsync(npgsql, ExplainAudit, ("user", userId), ("pseudonym", Guid.NewGuid()), ("id", userId.ToString("D")), ("replacement", Guid.NewGuid().ToString("D")));
        var outbox = await PlanAsync(npgsql, ExplainOutbox, ("id", userId.ToString("D")));

        audit.ShouldContain("ix_audit_details_user_id");
        audit.ShouldContain("ix_audit_target");
        audit.ShouldContain("ix_audit_actor");
        outbox.ShouldContain("ix_outbox_user");
    }

    [Fact]
    public async Task Retention_deletes_only_what_is_past_its_period()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = $"kept.{Guid.CreateVersion7():N}@example.com";
        var userId = await host.CreateVerifiedAccountAsync(mail, email);
        var pair = await host.LoginAsync(Guid.CreateVersion7(), email);
        var sessionId = Guid.Parse(new Microsoft.IdentityModel.JsonWebTokens.JsonWebToken(AccessOf(pair)).GetClaim("sid").Value);
        var otherId = await host.CreateVerifiedAccountAsync(mail, $"other.{Guid.CreateVersion7():N}@example.com");
        var now = host.Time.GetUtcNow();
        await using (var db = host.Database())
        {
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.audit_events (occurred_at, actor_type, event_type, details)
                 values ({now.AddMonths(-12).AddMinutes(-1)}, 'system', 'old_event', {"{}"}::jsonb), ({now.AddMonths(-12).AddMinutes(1)}, 'system', 'recent_event', {"{}"}::jsonb)
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into notifications.outbox_messages (id, type, payload, created_at, available_at, attempts, processed_at)
                 values ({Guid.CreateVersion7()}, 'old_sent', {"{}"}::jsonb, {now.AddDays(-9)}, {now.AddDays(-9)}, 1, {now.AddDays(-7).AddMinutes(-1)}),
                        ({Guid.CreateVersion7()}, 'recent_sent', {"{}"}::jsonb, {now.AddDays(-9)}, {now.AddDays(-9)}, 1, {now.AddDays(-7).AddMinutes(1)}),
                        ({Guid.CreateVersion7()}, 'old_pending', {"{}"}::jsonb, {now.AddDays(-30)}, {now.AddDays(-30)}, 0, null)
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.refresh_tokens (id, session_id, token_hash, created_at, expires_at)
                 values ({Guid.CreateVersion7()}, {sessionId}, {Guid.NewGuid().ToByteArray()}, {now.AddDays(-120)}, {now.AddDays(-30).AddMinutes(-1)}),
                        ({Guid.CreateVersion7()}, {sessionId}, {Guid.NewGuid().ToByteArray()}, {now.AddDays(-120)}, {now.AddDays(-30).AddMinutes(1)})
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.email_change_requests (id, user_id, new_email, new_normalized_email, created_at, expires_at)
                 values ({Guid.CreateVersion7()}, {userId}, 'a@example.com', 'A@EXAMPLE.COM', {now.AddDays(-2)}, {now.AddMinutes(-1)}),
                        ({Guid.CreateVersion7()}, {otherId}, 'b@example.com', 'B@EXAMPLE.COM', {now.AddHours(-1)}, {now.AddMinutes(1)})
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.email_changes (id, user_id, old_email, old_normalized_email, revert_stamp, changed_at, expires_at)
                 values ({Guid.CreateVersion7()}, {userId}, 'c@example.com', 'C@EXAMPLE.COM', 's1', {now.AddDays(-8)}, {now.AddMinutes(-1)}),
                        ({Guid.CreateVersion7()}, {userId}, 'd@example.com', 'D@EXAMPLE.COM', 's2', {now.AddDays(-6)}, {now.AddMinutes(1)})
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.used_reauth_tokens (jti, session_id, used_at, expires_at)
                 values ({Guid.CreateVersion7()}, {sessionId}, {now.AddMinutes(-10)}, {now.AddMinutes(-1)}),
                        ({Guid.CreateVersion7()}, {sessionId}, {now.AddMinutes(-1)}, {now.AddMinutes(4)})
                 """,
                Cancel);
        }

        RetentionResult deleted;
        await using (var scope = host.Services.CreateAsyncScope())
        {
            deleted = await scope.ServiceProvider.GetRequiredService<ICommandHandler<RunRetentionCommand, RetentionResult>>().HandleAsync(new RunRetentionCommand(), Cancel);
        }

        deleted.ShouldBe(new RetentionResult(1, 1, 1, 1, 1, 1));
        await using var check = host.Database();
        (await check.AuditEvents.AsNoTracking().CountAsync(e => e.EventType == "old_event", Cancel)).ShouldBe(0);
        (await check.AuditEvents.AsNoTracking().CountAsync(e => e.EventType == "recent_event", Cancel)).ShouldBe(1);
        string[] seededOutbox = ["old_sent", "recent_sent", "old_pending"];
        (await check.OutboxMessages.AsNoTracking().Select(m => m.Type).Where(t => seededOutbox.Contains(t)).OrderBy(t => t).ToListAsync(Cancel))
            .ShouldBe(["old_pending", "recent_sent"]);
        (await check.EmailChanges.AsNoTracking().Select(c => c.OldEmail).ToListAsync(Cancel)).ShouldBe(["d@example.com"]);
        (await check.EmailChangeRequests.AsNoTracking().Select(r => r.UserId).ToListAsync(Cancel)).ShouldBe([otherId]);
        (await check.UsedReauthTokens.AsNoTracking().CountAsync(Cancel)).ShouldBe(1);
    }

    private static async Task<string> PlanAsync(NpgsqlConnection connection, string sql, params (string Name, object Value)[] parameters)
    {
        await using var command = new NpgsqlCommand(sql, connection);
        foreach (var (name, value) in parameters)
        {
            command.Parameters.AddWithValue(name, value);
        }

        var lines = new List<string>();
        await using var reader = await command.ExecuteReaderAsync(Cancel);
        while (await reader.ReadAsync(Cancel))
        {
            lines.Add(reader.GetString(0));
        }

        return string.Join("\n", lines);
    }

    private static async Task<PurgeAccountsResult> PurgeAsync(IdentityHost host)
    {
        await using var scope = host.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<ICommandHandler<PurgeAccountsCommand, PurgeAccountsResult>>()
            .HandleAsync(new PurgeAccountsCommand(), Cancel);
    }

    /// <summary>Registers, signs in, re-authenticates and deletes: a deleted account with a few audit events of its own.</summary>
    internal static async Task<(Guid Id, string Email)> DeletedAccountAsync(IdentityHost host)
    {
        var email = $"deleted.{Guid.CreateVersion7():N}@example.com";
        var device = Guid.CreateVersion7();
        (await host.App(device).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var pair = await host.LoginAsync(device, email);
        var client = host.Authorized(device, AccessOf(pair));
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", await IdentityHost.ReauthAsync(client, "delete_account")), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        return (pair.GetProperty("user").GetProperty("id").GetGuid(), email);
    }

    /// <summary>A later phase's purge step that always fails for one account.</summary>
    private sealed class FailFor : IAccountPurgeStep
    {
        public const string Message = "this step's message must never be logged";

        public Guid UserId { get; set; }

        public int Attempts { get; private set; }

        public Task PurgeAsync(Guid userId, CancellationToken cancellationToken)
        {
            if (userId != UserId)
            {
                return Task.CompletedTask;
            }

            Attempts++;
            throw new InvalidOperationException(Message);
        }
    }
}
