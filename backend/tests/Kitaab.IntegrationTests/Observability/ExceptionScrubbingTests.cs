using System.Diagnostics;
using System.Text;
using Kitaab.Api.Hosting;
using Kitaab.Infrastructure.Observability;
using Microsoft.Extensions.Configuration;
using OpenTelemetry;
using OpenTelemetry.Trace;
using Sentry;
using Sentry.Extensibility;
using Sentry.Protocol.Envelopes;
using Serilog;
using Serilog.Core;
using Serilog.Events;
using Serilog.Formatting.Compact;

namespace Kitaab.IntegrationTests.Observability;

/// <summary>
/// Exception messages never leave the server: Dart and .NET build them from runtime values, which can be
/// emails, tokens, amounts, notes or payees. The type and the stack trace stay, for every inner and
/// aggregated exception (Phase 1 review, item 3).
/// </summary>
public sealed class ExceptionScrubbingTests
{
    private const string Email = "ayesha.khan@example.com";
    private const string Jwt = "eyJhbGciOiJFUzI1NiJ9.eyJzdWIiOiIxMjMifQ.c2lnbmF0dXJl";
    private const string Amount = "918273645";

    private static readonly string[] Secrets = [Email, Jwt, Amount, "chai with Ali"];

    private static readonly string[] Types =
    [
        "System.InvalidOperationException",
        "System.AggregateException",
        "System.IO.IOException",
        "System.FormatException",
    ];

    [Fact]
    public void The_description_keeps_types_and_stacks_and_drops_every_message()
    {
        var text = ExceptionText.Describe(Thrown());

        ShouldHaveTypesAndNoSecrets(text);
        text.ShouldContain(nameof(Thrown));
    }

    [Fact]
    public async Task Console_and_otlp_logs_keep_the_type_and_drop_the_message()
    {
        var console = new CollectingSink();
        using var otlp = new CapturingHandler();
        var options = new ObservabilityOptions { OtlpEndpoint = "http://otlp.test/", Environment = "test" };
        var configuration = new ConfigurationBuilder().Build();

        var logger = new LoggerConfiguration();
        ObservabilitySetup.ConfigureLogger(logger, configuration, options, [console], writeToConsole: false, otlpHandler: otlp);
        await using (var log = logger.CreateLogger())
        {
            log.Error(Thrown(), "Sync failed");
        }

        // The console sink formats with this formatter; the collecting sink sits in the same wrapper.
        var consoleJson = console.Json();
        ShouldHaveTypesAndNoSecrets(consoleJson);
        consoleJson.ShouldNotContain("\"@x\"");

        var otlpBytes = Encoding.UTF8.GetString(otlp.Bodies.ShouldHaveSingleItem());
        ShouldHaveTypesAndNoSecrets(otlpBytes);
        otlpBytes.ShouldContain("exception.type");
        otlpBytes.ShouldNotContain("exception.message");
    }

    [Fact]
    public async Task Sentry_events_keep_the_type_and_drop_messages_mechanism_text_and_data()
    {
        var transport = new CapturingTransport();
        var options = new SentryOptions();
        SentrySetup.Configure(options, "https://public@sentry.invalid/1", "test");
        options.Transport = transport;
        options.MaxBreadcrumbs = 10; // even when breadcrumbs are kept, their text is not
        using var client = new SentryClient(options);
        var scope = new Scope(options);
        scope.AddBreadcrumb($"paid {Amount} to {Email}", "sync", "default", new Dictionary<string, string> { ["note"] = "chai with Ali" });

        client.CaptureEvent(new SentryEvent(Thrown()), scope);
        await client.FlushAsync(TimeSpan.FromSeconds(5));

        var json = transport.Json();
        ShouldHaveTypesAndNoSecrets(json);
        json.ShouldContain("\"category\":\"sync\"");
    }

    [Fact]
    public void Traces_keep_the_exception_type_and_drop_the_message_and_status_text()
    {
        using var source = new ActivitySource("Kitaab.Tests.ExceptionScrubbing");
        var exported = new List<Activity>();
        using (Sdk.CreateTracerProviderBuilder()
                   .AddSource(source.Name)
                   .AddKitaabExceptionScrubbing()
                   .AddProcessor(new SimpleActivityExportProcessor(new CollectingExporter(exported)))
                   .Build())
        {
            // What Npgsql does when a command fails.
            using var activity = source.StartActivity("db.query")!;
            var exception = Thrown();
            activity.AddException(exception);
            activity.SetStatus(ActivityStatusCode.Error, exception.Message);
        }

        var exportedActivity = exported.ShouldHaveSingleItem();
        exportedActivity.StatusDescription.ShouldBeNull();
        var tags = exportedActivity.Events.ShouldHaveSingleItem().Tags.ToDictionary(t => t.Key, t => t.Value);
        tags["exception.type"].ShouldBe("System.InvalidOperationException");
        tags["exception.message"].ShouldBe(string.Empty);
        var all = string.Join('\n', tags.Select(t => $"{t.Key}={t.Value}"));
        ShouldHaveTypesAndNoSecrets(all);
    }

    private static void ShouldHaveTypesAndNoSecrets(string text)
    {
        foreach (var secret in Secrets)
        {
            text.ShouldNotContain(secret);
        }

        foreach (var type in Types)
        {
            text.ShouldContain(type);
        }
    }

    /// <summary>An exception with an inner aggregate of two more, every message holding personal data.</summary>
    private static InvalidOperationException Thrown()
    {
        try
        {
            try
            {
                throw new IOException($"read failed for {Email}");
            }
            catch (IOException io)
            {
                var aggregate = new AggregateException($"several for {Jwt}", io, new FormatException($"bad amount {Amount}"));
                var outer = new InvalidOperationException($"Sync failed for {Email} with {Jwt} paying {Amount}", aggregate);
                outer.Data["note"] = "chai with Ali";
                throw outer;
            }
        }
        catch (InvalidOperationException caught)
        {
            return caught;
        }
    }

    private sealed class CollectingSink : ILogEventSink
    {
        private readonly List<LogEvent> _events = [];

        public void Emit(LogEvent logEvent) => _events.Add(logEvent);

        public string Json()
        {
            using var writer = new StringWriter();
            var formatter = new RenderedCompactJsonFormatter();
            foreach (var logEvent in _events)
            {
                formatter.Format(logEvent, writer);
            }

            return writer.ToString();
        }
    }

    private sealed class CapturingHandler : HttpMessageHandler
    {
        public List<byte[]> Bodies { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Bodies.Add(await request.Content!.ReadAsByteArrayAsync(cancellationToken));
            return new HttpResponseMessage(System.Net.HttpStatusCode.OK) { Content = new ByteArrayContent([]) };
        }
    }

    private sealed class CapturingTransport : ITransport
    {
        private readonly List<string> _envelopes = [];

        public async Task SendEnvelopeAsync(Envelope envelope, CancellationToken cancellationToken = default)
        {
            using var stream = new MemoryStream();
            await envelope.SerializeAsync(stream, null, cancellationToken);
            lock (_envelopes)
            {
                _envelopes.Add(Encoding.UTF8.GetString(stream.ToArray()));
            }
        }

        public string Json()
        {
            lock (_envelopes)
            {
                _envelopes.ShouldNotBeEmpty();
                return string.Join('\n', _envelopes);
            }
        }
    }

    private sealed class CollectingExporter(List<Activity> exported) : BaseExporter<Activity>
    {
        public override ExportResult Export(in Batch<Activity> batch)
        {
            foreach (var activity in batch)
            {
                exported.Add(activity);
            }

            return ExportResult.Success;
        }
    }
}
