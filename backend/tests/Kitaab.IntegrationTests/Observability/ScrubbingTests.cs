using Kitaab.Infrastructure.Observability;
using Sentry;
using Serilog;
using Serilog.Core;
using Serilog.Events;
using Serilog.Formatting.Compact;

namespace Kitaab.IntegrationTests.Observability;

/// <summary>No tokens, passwords, amounts, notes, payees, names or emails in logs or crash reports (CLAUDE.md).</summary>
public sealed class ScrubbingTests
{
    private const string Email = "ayesha.khan@example.com";
    private const string Jwt = "eyJhbGciOiJFUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJl";

    [Fact]
    public void Denylisted_log_properties_are_dropped_and_secrets_in_text_are_redacted()
    {
        var sink = new CollectingSink();
        using (var logger = new LoggerConfiguration().Enrich.With<SensitiveDataEnricher>().WriteTo.Sink(sink).CreateLogger())
        {
            logger.Information(
                "Sync for {Email} with {Password} paying {AmountMinor} note {Note} to {Payee} via {@Change} saying {Detail}",
                Email,
                "hunter2",
                918273645,
                "chai with Ali",
                "Imtiaz",
                new { Token = "refresh-123", Name = "Salary account", Entity = "transaction", Amounts = new { AmountMinor = 564738291 } },
                $"user {Email} sent Bearer {Jwt}");
        }

        var json = sink.Json();
        string[] secrets = [Email, "hunter2", "918273645", "chai with Ali", "Imtiaz", "refresh-123", "Salary account", Jwt, "564738291"];
        foreach (var secret in secrets)
        {
            json.ShouldNotContain(secret);
        }

        json.ShouldContain("transaction");
        json.ShouldContain(SensitiveData.Redacted);
    }

    [Theory]
    [InlineData("password")]
    [InlineData("access_token")]
    [InlineData("Refresh-Token")]
    [InlineData("AMOUNTMINOR")]
    [InlineData("payee")]
    public void Denied_names_match_whatever_the_case_and_separators(string name) =>
        SensitiveData.IsDeniedName(name).ShouldBeTrue();

    [Theory]
    [InlineData("entity")]
    [InlineData("RequestPath")]
    [InlineData("StatusCode")]
    [InlineData("CorrelationId")]
    public void Diagnostic_names_are_kept(string name) =>
        SensitiveData.IsDeniedName(name).ShouldBeFalse();

    [Fact]
    public void Sentry_events_keep_only_the_request_method_and_path()
    {
        var sentryEvent = new SentryEvent(new InvalidOperationException("boom"))
        {
            Message = new SentryMessage { Formatted = $"failed for {Email}" },
        };
        sentryEvent.User.Email = Email;
        sentryEvent.User.Id = "0193a1b2-c3d4-7cde-a012-fedcba987654";
        sentryEvent.User.IpAddress = "203.0.113.7";
        sentryEvent.Request.Method = "POST";
        sentryEvent.Request.Url = "https://api.example.com/v1/sync/push?email=" + Email;
        sentryEvent.Request.QueryString = "email=" + Email;
        sentryEvent.Request.Cookies = "session=abc";
        sentryEvent.Request.Data = new { note = "chai with Ali" };
        sentryEvent.Request.Headers["Authorization"] = "Bearer " + Jwt;
        sentryEvent.SetExtra("password", "hunter2");
        sentryEvent.SetExtra("changeCount", 3);
        sentryEvent.SetTag("email", Email);
        sentryEvent.SetTag("endpoint", "sync.push");

        var scrubbed = SentryEventScrubber.Scrub(sentryEvent);

        scrubbed.User.Email.ShouldBeNull();
        scrubbed.User.Id.ShouldBeNull();
        scrubbed.User.IpAddress.ShouldBeNull();
        scrubbed.Request.Method.ShouldBe("POST");
        scrubbed.Request.Url.ShouldBe("https://api.example.com/v1/sync/push");
        scrubbed.Request.QueryString.ShouldBeNull();
        scrubbed.Request.Cookies.ShouldBeNull();
        scrubbed.Request.Data.ShouldBeNull();
        scrubbed.Request.Headers.ShouldBeEmpty();
        scrubbed.Extra["password"].ShouldBe(SensitiveData.Redacted);
        scrubbed.Extra["changeCount"].ShouldBe(3);
        scrubbed.Tags.ContainsKey("email").ShouldBeFalse();
        scrubbed.Tags["endpoint"].ShouldBe("sync.push");
        scrubbed.Message!.Formatted!.ShouldNotContain(Email);
    }

    private sealed class CollectingSink : ILogEventSink
    {
        private readonly List<LogEvent> _events = [];

        public void Emit(LogEvent logEvent) => _events.Add(logEvent);

        /// <summary>The events as compact JSON, without the timestamp (its digits could match a number by chance).</summary>
        public string Json()
        {
            using var writer = new StringWriter();
            var formatter = new RenderedCompactJsonFormatter();
            foreach (var logEvent in _events)
            {
                formatter.Format(logEvent, writer);
            }

            var lines = writer.ToString().Split('\n', StringSplitOptions.RemoveEmptyEntries)
                .Select(line => System.Text.Json.Nodes.JsonNode.Parse(line)!.AsObject())
                .Select(json =>
                {
                    json.Remove("@t");
                    return json.ToJsonString();
                });
            return string.Join('\n', lines);
        }
    }
}
