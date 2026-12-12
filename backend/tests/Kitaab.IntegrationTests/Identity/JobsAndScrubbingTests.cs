using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Hangfire;
using Hangfire.Storage;
using Kitaab.Infrastructure.Observability;
using Kitaab.Infrastructure.Persistence;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.AspNetCore.Hosting;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Microsoft.Extensions.DependencyInjection;
using Npgsql;
using Sentry;
using Sentry.AspNetCore;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Hangfire on PostgreSQL storage (PLAN §19 Phase 2 item 0), the migration over Phase 1's schema, and no
/// email, password or token in logs, traces or Sentry across a whole flow (owner's 2A review). The flows end
/// in a real error event, so Sentry's check has something to check. In the Sentry collection: Sentry is one
/// SDK per process.
/// </summary>
[Collection(nameof(Api.SentrySdkUsers))]
public sealed class JobsAndScrubbingTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Hangfire_on_PostgreSQL_sends_the_outbox_right_after_the_commit_and_registers_the_recurring_jobs()
    {
        await using var host = await IdentityHost.StartAsync(
            postgres, mail, new Dictionary<string, string?> { ["Jobs:RunServer"] = "true" }, realOutboxTrigger: true);
        var email = $"hangfire.{Guid.CreateVersion7():N}@example.com";

        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);

        // No manual dispatch: the commit enqueued a job, and the in-process server ran it.
        var arrived = await mail.WaitForAsync(email, 1, Cancel, TimeSpan.FromSeconds(60));
        arrived.ShouldHaveSingleItem().Subject.ShouldBe("Confirm your email for Budget Tracker");

        using var connection = host.Services.GetRequiredService<JobStorage>().GetConnection();
        connection.GetRecurringJobs().Select(j => j.Id).Order(StringComparer.Ordinal)
            .ShouldBe(["account-purge", "login-throttle-purge", "outbox-sweep", "refresh-grace-erase", "retention"]);
        await using var db = host.Database();
        (await db.OutboxMessages.SingleAsync(Cancel)).ProcessedAt.ShouldNotBeNull();
        await using var npgsql = new NpgsqlConnection(host.ConnectionString);
        await npgsql.OpenAsync(Cancel);
        await using var schema = new NpgsqlCommand("select count(*) from information_schema.schemata where schema_name = 'hangfire'", npgsql);
        ((long)(await schema.ExecuteScalarAsync(Cancel))!).ShouldBe(1);
    }

    [Fact]
    public async Task A_failed_send_is_retried_later_and_given_up_after_eight_attempts()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail, new Dictionary<string, string?> { ["Email:Port"] = "1" });
        var email = $"retry.{Guid.CreateVersion7():N}@example.com";
        await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel);

        for (var attempt = 1; attempt <= 8; attempt++)
        {
            (await host.DispatchOutboxAsync()).ShouldBe(0);
            await using var db = host.Database();
            var row = await db.OutboxMessages.AsNoTracking().SingleAsync(Cancel);
            row.Attempts.ShouldBe(attempt);
            row.LastError.ShouldNotBeNull();
            row.LastError.ShouldNotContain("@");
            (row.ProcessedAt is not null).ShouldBe(attempt == 8);
            // The host's clock, not the wall clock: the dispatcher compares available_at with the host's time.
            var due = host.Time.GetUtcNow().AddMinutes(-1);
            await db.OutboxMessages.ExecuteUpdateAsync(set => set.SetProperty(m => m.AvailableAt, due), Cancel);
        }
    }

    [Fact]
    public async Task The_migration_applies_over_Phase_1s_schema_with_its_data()
    {
        var connectionString = await postgres.NewDatabaseAsync(Cancel);
        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.GetService<IMigrator>().MigrateAsync("20261202081725_InitialCreate", Cancel);
            // A parameter, not a literal: EF reads the braces of a raw JSON literal as format placeholders.
            const string Versions = """{"minSupportedVersion":"0.1.5","latestVersion":"0.2.0"}""";
            await db.Database.ExecuteSqlAsync(
                $"update admin.remote_config set value = cast({Versions} as jsonb) where key = 'platform.android'", Cancel);
        }

        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.Database.MigrateAsync(Cancel);
            (await db.Database.GetPendingMigrationsAsync(Cancel)).ShouldBeEmpty();
            (await db.RemoteConfig.SingleAsync(e => e.Key == "platform.android", Cancel)).Value.ShouldContain("0.1.5");
            (await db.Users.CountAsync(Cancel)).ShouldBe(0);
            (await db.Currencies.CountAsync(Cancel)).ShouldBeGreaterThan(100);
        }
    }

    [Fact]
    public async Task No_email_password_or_token_reaches_logs_traces_or_Sentry_across_a_whole_flow()
    {
        var spans = new List<Activity>();
        using var listener = new ActivityListener
        {
            ShouldListenTo = _ => true,
            Sample = (ref ActivityCreationOptions<ActivityContext> _) => ActivitySamplingResult.AllDataAndRecorded,
            ActivityStopped = activity =>
            {
                lock (spans)
                {
                    spans.Add(activity);
                }
            },
        };
        ActivitySource.AddActivityListener(listener);
        var sentry = new CapturingSentryTransport();
        await using var host = await IdentityHost.StartAsync(
            postgres, mail, services: ThrowingPasswordHashing.Decorate, webHost: webHost => webHost.UseSentry(options => SentryForScrubbing(options, sentry)));
        var email = $"secret.person.{Guid.CreateVersion7():N}@example.com";
        const string WrongPassword = "my wrong secret 4242";
        var phone = Guid.CreateVersion7();

        await host.CreateVerifiedAccountAsync(mail, email);
        await host.LoginResponseAsync(phone, email, WrongPassword);
        var pair = await host.LoginAsync(phone, email);
        var refresh = pair.GetProperty("refreshToken").GetString()!;
        var access = pair.GetProperty("accessToken").GetString()!;
        var next = await (await host.App(phone).PostAsJsonAsync("/v1/auth/refresh", new { refreshToken = refresh, deviceId = phone }, Cancel))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel);
        await host.Authorized(phone, next.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel);
        await host.App(phone).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel);
        await host.DispatchOutboxAsync();
        var (userId, resetToken, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = resetToken, newPassword = "the new secret pass 99" }, Cancel);
        await host.App(phone).PostAsJsonAsync("/v1/auth/refresh", new { refreshToken = refresh, deviceId = phone }, Cancel); // reuse, after the reset

        // Last, after the other requests (so their breadcrumbs exist): a reset with a fresh link's token and a new
        // password in its body that ends in an unhandled exception, so a real error event reaches Sentry and the
        // check below runs on it. Its message holds the password.
        const string ProbePassword = "the probe secret pass 9393";
        (await host.App(phone).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, probeResetToken, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        probeResetToken.ShouldNotBe(resetToken, "the newest reset link");
        ThrowingPasswordHashing.Of(host.Services).Armed = true;
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token = probeResetToken, newPassword = ProbePassword }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.InternalServerError);
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));

        string[] secrets =
        [
            email, IdentityHost.Password, WrongPassword, "the new secret pass 99", ProbePassword, refresh, access, resetToken, probeResetToken,
            next.GetProperty("refreshToken").GetString()!,
        ];
        var logs = host.Logs.Json();
        logs.ShouldNotBeEmpty();
        var traces = string.Join("\n", spans.SelectMany(s => s.TagObjects.Select(t => $"{t.Key}={t.Value}")
            .Append(s.DisplayName).Concat(s.Events.SelectMany(e => e.Tags.Select(t => $"{t.Key}={t.Value}")))));
        traces.ShouldNotBeEmpty();
        var envelopes = ErrorEventEnvelopes(sentry);
        foreach (var secret in secrets)
        {
            logs.ShouldNotContain(secret, customMessage: "a secret reached the logs");
            traces.ShouldNotContain(secret, customMessage: "a secret reached a trace");
            envelopes.ShouldNotContain(secret, customMessage: "a secret reached Sentry");
        }

        logs.ShouldNotContain("@example.com");
        traces.ShouldNotContain("@example.com");
        envelopes.ShouldNotContain("@example.com");
        logs.ShouldContain("/v1/auth/login", customMessage: "the request log names the route");
    }

    [Fact]
    public async Task No_Google_token_reauthToken_password_link_token_or_address_of_2B1s_flows_reaches_logs_traces_Sentry_audit_or_Hangfire()
    {
        var spans = new List<Activity>();
        using var listener = new ActivityListener
        {
            ShouldListenTo = _ => true,
            Sample = (ref ActivityCreationOptions<ActivityContext> _) => ActivitySamplingResult.AllDataAndRecorded,
            ActivityStopped = activity =>
            {
                lock (spans)
                {
                    spans.Add(activity);
                }
            },
        };
        ActivitySource.AddActivityListener(listener);
        var sentry = new CapturingSentryTransport();

        // The real outbox trigger enqueues Hangfire jobs; with no server they stay in storage, to be inspected below.
        await using var host = await IdentityHost.StartAsync(
            postgres, mail, new Dictionary<string, string?> { ["Jobs:RunServer"] = "false" }, realOutboxTrigger: true,
            services: ThrowingPasswordHashing.Decorate,
            webHost: webHost => webHost.UseSentry(options => SentryForScrubbing(options, sentry)));
        var device = new { deviceName = "Redmi Note 11", platform = "android", appVersion = IdentityHost.AppVersion };

        // A Google sign-up (its address becomes the link's display name).
        var signUpGmail = $"google.person.{Guid.CreateVersion7():N}@gmail.com";
        var signUpSub = Guid.CreateVersion7().ToString("N");
        var signUpToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), signUpSub, signUpGmail));
        var googlePhone = Guid.CreateVersion7();
        var googlePair = await (await host.App(googlePhone).PostAsJsonAsync(
            "/v1/auth/google", new { idToken = signUpToken, device = new { deviceId = googlePhone, device.deviceName, device.platform, device.appVersion } }, Cancel))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel);
        var googleClient = host.Authorized(googlePhone, googlePair.GetProperty("accessToken").GetString()!);
        await googleClient.GetAsync("/v1/me", Cancel);
        await googleClient.GetAsync("/v1/entitlements", Cancel);

        // A password account: a wrong re-auth password, a Google link, a Google re-auth, an email change, a
        // password change, a reused reauthToken, and the revert.
        var oldEmail = $"secret.person.{Guid.CreateVersion7():N}@example.com";
        var newEmail = $"secret.new.{Guid.CreateVersion7():N}@example.com";
        var linkedGmail = $"linked.person.{Guid.CreateVersion7():N}@gmail.com";
        var linkedSub = Guid.CreateVersion7().ToString("N");
        const string WrongReauthPassword = "a wrong reauth secret 7171";
        const string NewPassword = "the changed secret pass 8282";
        var phone = Guid.CreateVersion7();
        var client = host.Authorized(phone, (await host.CreateSignedInConfirmedAccountAsync(mail, oldEmail, phone)).GetProperty("accessToken").GetString()!);

        (await IdentityHost.ReauthResponseAsync(client, "link_google", WrongReauthPassword)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        var linkReauth = await IdentityHost.ReauthAsync(client, "link_google");
        var linkToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), linkedSub, linkedGmail));
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/google", linkReauth, new { idToken = linkToken }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        var googleReauthToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), linkedSub, linkedGmail));
        var emailReauth = (await (await IdentityHost.ReauthResponseAsync(client, "change_email", password: null, googleIdToken: googleReauthToken))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("reauthToken").GetString()!;
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/email", emailReauth, new { newEmail }), Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (userId, confirmToken, _) = await IdentityHost.LinkAsync(mail, newEmail, "confirm-email");
        (await host.Browser().PostAsJsonAsync("/v1/me/email/confirm", new { userId, token = confirmToken }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.DispatchOutboxAsync();
        var (_, revertToken, _) = await IdentityHost.LinkAsync(mail, oldEmail, "revert-email");

        var passwordReauth = await IdentityHost.ReauthAsync(client, "change_password");
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", passwordReauth, new { newPassword = NewPassword }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.OK);
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", passwordReauth, new { newPassword = NewPassword }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Forbidden);

        (await host.Browser().PostAsJsonAsync("/v1/me/email/revert", new { userId, token = revertToken }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        await host.DispatchOutboxAsync();
        var (_, resetToken, _) = await IdentityHost.LinkAsync(mail, oldEmail, "reset-password");

        // Last, after the other requests (so their breadcrumbs exist): a signed-in request with a valid
        // X-Reauth-Token and a password body that ends in an unhandled exception, so a real error event reaches
        // Sentry and the check below runs on it. Its message holds the password.
        const string ProbePassword = "the probe secret pass 9393";
        var probeGoogleToken = host.Google.Mint(TestGoogleIssuer.Claims(host.Time.GetUtcNow(), signUpSub, signUpGmail));
        var probeReauth = (await (await IdentityHost.ReauthResponseAsync(googleClient, "change_password", password: null, googleIdToken: probeGoogleToken))
            .Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("reauthToken").GetString()!;
        ThrowingPasswordHashing.Of(host.Services).Armed = true;
        (await googleClient.SendAsync(IdentityHost.WithReauth(HttpMethod.Post, "/v1/me/password", probeReauth, new { newPassword = ProbePassword }), Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.InternalServerError);
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));

        string[] secrets =
        [
            signUpToken, linkToken, googleReauthToken, probeGoogleToken, linkReauth, emailReauth, passwordReauth, probeReauth,
            IdentityHost.Password, WrongReauthPassword, NewPassword, ProbePassword, confirmToken, revertToken, resetToken,
            oldEmail, newEmail, signUpGmail, linkedGmail,
        ];
        var logs = host.Logs.Json();
        logs.ShouldContain("/v1/me/email/revert", customMessage: "the request log names the route");
        var traces = string.Join("\n", spans.SelectMany(s => s.TagObjects.Select(t => $"{t.Key}={t.Value}")
            .Append(s.DisplayName).Concat(s.Events.SelectMany(e => e.Tags.Select(t => $"{t.Key}={t.Value}")))));
        traces.ShouldNotBeEmpty();
        var envelopes = ErrorEventEnvelopes(sentry);

        await using var db = host.Database();
        var audit = string.Join("\n", (await db.AuditEvents.AsNoTracking().ToListAsync(Cancel))
            .Select(e => $"{e.EventType} {e.ActorType} {e.TargetType} {e.Details} {e.CorrelationId}"));
        audit.ShouldContain("email_reverted");
        await using var npgsql = new NpgsqlConnection(host.ConnectionString);
        await npgsql.OpenAsync(Cancel);
        await using (var count = new NpgsqlCommand("select count(*) from hangfire.job", npgsql))
        {
            ((long)(await count.ExecuteScalarAsync(Cancel))!).ShouldBeGreaterThan(0, "the outbox enqueued its jobs");
        }

        await using var jobs = new NpgsqlCommand(
            """
            select coalesce((select string_agg(j::text, E'\n') from hangfire.job j), '')
                || coalesce((select string_agg(p::text, E'\n') from hangfire.jobparameter p), '')
                || coalesce((select string_agg(s::text, E'\n') from hangfire.state s), '')
            """,
            npgsql);
        var hangfire = (string)(await jobs.ExecuteScalarAsync(Cancel))!;

        foreach (var secret in secrets)
        {
            logs.ShouldNotContain(secret, customMessage: "a secret reached the logs");
            traces.ShouldNotContain(secret, customMessage: "a secret reached a trace");
            envelopes.ShouldNotContain(secret, customMessage: "a secret reached Sentry");
            audit.ShouldNotContain(secret, customMessage: "a secret reached an audit event");
            hangfire.ShouldNotContain(secret, customMessage: "a secret reached a Hangfire job");
        }

        foreach (var text in new[] { logs, traces, envelopes, audit, hangfire })
        {
            text.ShouldNotContain("@example.com");
            text.ShouldNotContain("@gmail.com");
        }
    }

    /// <summary>
    /// 2B2's flows (item 8): a deletion, its email, "Keep my account", a second deletion and a resend through forgot, ending
    /// with the Sentry probe on a restore with a valid link, whose new password reaches the hash that throws. No
    /// password, reauthToken, restore token, access or refresh token, or address reaches the logs, traces, Sentry,
    /// the audit events or Hangfire's stored jobs. Every secret is letters, digits and spaces only (5d's lesson: a JSON
    /// encoder may escape other characters, which a plain search wouldn't match).
    /// </summary>
    [Fact]
    public async Task No_password_reauthToken_restore_token_or_address_of_2B2s_flows_reaches_logs_traces_Sentry_audit_or_Hangfire()
    {
        var spans = new List<Activity>();
        using var listener = new ActivityListener
        {
            ShouldListenTo = _ => true,
            Sample = (ref ActivityCreationOptions<ActivityContext> _) => ActivitySamplingResult.AllDataAndRecorded,
            ActivityStopped = activity =>
            {
                lock (spans)
                {
                    spans.Add(activity);
                }
            },
        };
        ActivitySource.AddActivityListener(listener);
        var sentry = new CapturingSentryTransport();

        // The real outbox trigger enqueues Hangfire jobs; with no server they stay in storage, to be inspected below.
        await using var host = await IdentityHost.StartAsync(
            postgres, mail, new Dictionary<string, string?> { ["Jobs:RunServer"] = "false" }, realOutboxTrigger: true,
            services: ThrowingPasswordHashing.Decorate,
            webHost: webHost => webHost.UseSentry(options => SentryForScrubbing(options, sentry)));
        var email = $"deleted.person.{Guid.CreateVersion7():N}@example.com";
        const string KeptPassword = "the kept secret pass 6161";
        const string ProbePassword = "the probe secret pass 7272";
        var phone = Guid.CreateVersion7();
        var first = await host.CreateSignedInConfirmedAccountAsync(mail, email, phone);
        var client = host.Authorized(phone, first.GetProperty("accessToken").GetString()!);

        // Deleted, kept with "Keep my account", deleted again, and the deletion email resent through forgot.
        var deleteReauth = await IdentityHost.ReauthAsync(client, "delete_account");
        (await client.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", deleteReauth), Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (userId, restoreToken, _) = await IdentityHost.LinkAsync(mail, email, "restore-account");
        (await host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId, token = restoreToken, newPassword = KeptPassword }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        var second = await host.LoginAsync(phone, email, KeptPassword);
        var again = host.Authorized(phone, second.GetProperty("accessToken").GetString()!);
        var secondReauth = await IdentityHost.ReauthAsync(again, "delete_account", KeptPassword);
        (await again.SendAsync(IdentityHost.WithReauth(HttpMethod.Delete, "/v1/me", secondReauth), Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var (_, probeRestoreToken, _) = await IdentityHost.LinkAsync(mail, email, "restore-account");
        probeRestoreToken.ShouldNotBe(restoreToken, "a link of the second deletion");

        // Last: a restore with a valid link whose new password reaches the hash, which throws with the password in its
        // message, so a real error event reaches Sentry and the check below runs on it.
        ThrowingPasswordHashing.Of(host.Services).Armed = true;
        (await host.Browser().PostAsJsonAsync("/v1/auth/account/restore", new { userId, token = probeRestoreToken, newPassword = ProbePassword }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.InternalServerError);
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));

        string[] secrets =
        [
            email, IdentityHost.Password, KeptPassword, ProbePassword, deleteReauth, secondReauth, restoreToken, probeRestoreToken,
            first.GetProperty("accessToken").GetString()!, first.GetProperty("refreshToken").GetString()!,
            second.GetProperty("accessToken").GetString()!, second.GetProperty("refreshToken").GetString()!,
        ];
        var logs = host.Logs.Json();
        logs.ShouldContain("/v1/auth/account/restore", customMessage: "the request log names the route");
        var traces = string.Join("\n", spans.SelectMany(s => s.TagObjects.Select(t => $"{t.Key}={t.Value}")
            .Append(s.DisplayName).Concat(s.Events.SelectMany(e => e.Tags.Select(t => $"{t.Key}={t.Value}")))));
        traces.ShouldNotBeEmpty();
        var envelopes = ErrorEventEnvelopes(sentry);

        await using var db = host.Database();
        var audit = string.Join("\n", (await db.AuditEvents.AsNoTracking().ToListAsync(Cancel))
            .Select(e => $"{e.EventType} {e.ActorType} {e.TargetType} {e.Details} {e.CorrelationId}"));
        audit.ShouldContain("account_restored");
        audit.ShouldContain("account_deletion_email_resent");
        await using var npgsql = new NpgsqlConnection(host.ConnectionString);
        await npgsql.OpenAsync(Cancel);
        await using (var count = new NpgsqlCommand("select count(*) from hangfire.job", npgsql))
        {
            ((long)(await count.ExecuteScalarAsync(Cancel))!).ShouldBeGreaterThan(0, "the outbox enqueued its jobs");
        }

        await using var jobs = new NpgsqlCommand(
            """
            select coalesce((select string_agg(j::text, E'\n') from hangfire.job j), '')
                || coalesce((select string_agg(p::text, E'\n') from hangfire.jobparameter p), '')
                || coalesce((select string_agg(s::text, E'\n') from hangfire.state s), '')
            """,
            npgsql);
        var hangfire = (string)(await jobs.ExecuteScalarAsync(Cancel))!;

        foreach (var secret in secrets)
        {
            logs.ShouldNotContain(secret, customMessage: "a secret reached the logs");
            traces.ShouldNotContain(secret, customMessage: "a secret reached a trace");
            envelopes.ShouldNotContain(secret, customMessage: "a secret reached Sentry");
            audit.ShouldNotContain(secret, customMessage: "a secret reached an audit event");
            hangfire.ShouldNotContain(secret, customMessage: "a secret reached a Hangfire job");
        }

        foreach (var text in new[] { logs, traces, envelopes, audit, hangfire })
        {
            text.ShouldNotContain("@example.com");
        }
    }

    /// <summary>
    /// The API's Sentry options, sending to <paramref name="transport"/>. Breadcrumbs are kept here (production
    /// keeps none, ADR-0003), so the earlier requests' breadcrumbs ride on the error event and get checked too.
    /// </summary>
    private static void SentryForScrubbing(SentryAspNetCoreOptions options, CapturingSentryTransport transport)
    {
        SentrySetup.Configure(options, "https://public@sentry.invalid/1", "test");
        options.Transport = transport;
        options.MaxBreadcrumbs = 100;
    }

    /// <summary>Every captured envelope, after checking that the probe's error event is among them.</summary>
    private static string ErrorEventEnvelopes(CapturingSentryTransport transport)
    {
        transport.Envelopes.ShouldNotBeEmpty("the probe's unhandled exception must reach Sentry, or the check below tests nothing");
        var envelopes = string.Join("\n", transport.Envelopes);
        envelopes.ShouldContain(nameof(ScrubbingProbeException), customMessage: "the error event of the thrown exception");
        envelopes.ShouldNotContain("Hashing failed for the password", customMessage: "the exception's message never leaves");
        return envelopes;
    }
}
