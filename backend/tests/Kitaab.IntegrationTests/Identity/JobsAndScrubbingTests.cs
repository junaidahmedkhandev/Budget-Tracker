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

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Hangfire on PostgreSQL storage (PLAN §19 Phase 2 item 0), the migration over Phase 1's schema, and no
/// email, password or token in logs, traces or Sentry across a whole flow (owner's 2A review).
/// </summary>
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
            .ShouldBe(["login-throttle-purge", "outbox-sweep", "refresh-grace-erase"]);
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
        await using var host = await IdentityHost.StartAsync(postgres, mail, webHost: webHost => webHost.UseSentry(options =>
        {
            SentrySetup.Configure(options, "https://public@sentry.invalid/1", "test");
            options.Transport = sentry;
        }));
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
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));

        string[] secrets = [email, IdentityHost.Password, WrongPassword, "the new secret pass 99", refresh, access, resetToken, next.GetProperty("refreshToken").GetString()!];
        var logs = host.Logs.Json();
        logs.ShouldNotBeEmpty();
        var traces = string.Join("\n", spans.SelectMany(s => s.TagObjects.Select(t => $"{t.Key}={t.Value}")
            .Append(s.DisplayName).Concat(s.Events.SelectMany(e => e.Tags.Select(t => $"{t.Key}={t.Value}")))));
        traces.ShouldNotBeEmpty();
        var envelopes = string.Join("\n", sentry.Envelopes);
        foreach (var secret in secrets)
        {
            logs.ShouldNotContain(secret, customMessage: "a secret reached the logs");
            traces.ShouldNotContain(secret, customMessage: "a secret reached a trace");
            envelopes.ShouldNotContain(secret, customMessage: "a secret reached Sentry");
        }

        logs.ShouldNotContain("@example.com");
        traces.ShouldNotContain("@example.com");
        logs.ShouldContain("/v1/auth/login", customMessage: "the request log names the route");
    }
}
