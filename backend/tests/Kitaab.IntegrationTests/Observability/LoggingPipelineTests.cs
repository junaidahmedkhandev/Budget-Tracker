using System.Text;
using Kitaab.Api.Hosting;
using Kitaab.Infrastructure.Observability;
using Kitaab.IntegrationTests.Api;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Sentry;
using Serilog;
using Serilog.Configuration;
using Serilog.Core;
using Serilog.Events;

namespace Kitaab.IntegrationTests.Observability;

/// <summary>
/// The whole logging path, Microsoft.Extensions.Logging into Serilog into the sinks (second review of
/// the Phase 1 fixes). Sentry is one SDK per process, hence the collection.
/// </summary>
[Collection(nameof(SentrySdkUsers))]
public sealed class LoggingPipelineTests
{
    private const string Email = "ayesha.khan@example.com";
    private const string Amount = "918273645";

    private static readonly IConfiguration NoSettings = new ConfigurationBuilder().Build();

    [Fact]
    public async Task An_exception_passed_as_a_template_argument_reaches_neither_console_nor_otlp()
    {
        var console = new CollectingLogSink();
        using var otlp = new CapturingHandler();
        var options = new ObservabilityOptions { OtlpEndpoint = "http://otlp.test/", Environment = "test" };

        await using (var provider = LoggingServices(NoSettings, options, console, otlp))
        {
            var log = provider.GetRequiredService<ILoggerFactory>().CreateLogger("Microsoft.EntityFrameworkCore.Update");
            var exception = new InvalidOperationException(
                $"23505: duplicate key value violates unique constraint, Key (email)=({Email}) amount {Amount}");
            TestLogs.SaveChangesFailed(log, "Kitaab.Infrastructure.Persistence.KitaabDbContext", Environment.NewLine, exception);
        }

        var consoleJson = console.Json();
        consoleJson.ShouldContain("System.InvalidOperationException");
        consoleJson.ShouldContain("KitaabDbContext");
        consoleJson.ShouldNotContain(Email);
        consoleJson.ShouldNotContain(Amount);

        var otlpText = Encoding.UTF8.GetString(otlp.Bodies.ShouldHaveSingleItem());
        otlpText.ShouldContain("System.InvalidOperationException");
        otlpText.ShouldNotContain(Email);
        otlpText.ShouldNotContain(Amount);
    }

    [Fact]
    public async Task A_sink_configured_in_settings_cannot_bypass_the_scrubbing_and_levels_still_apply()
    {
        var settings = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Serilog:Using:0"] = typeof(ProbeSinkExtensions).Assembly.GetName().Name,
            ["Serilog:WriteTo:0:Name"] = nameof(ProbeSinkExtensions.KitaabTestProbe),
            ["Serilog:MinimumLevel:Default"] = "Information",
            ["Serilog:MinimumLevel:Override:Noisy"] = "Error",
        }).Build();
        var console = new CollectingLogSink();
        ProbeSinkExtensions.Probe.Clear();

        await using (var provider = LoggingServices(settings, new ObservabilityOptions(), console, null))
        {
            var factory = provider.GetRequiredService<ILoggerFactory>();
            var sync = factory.CreateLogger("Kitaab.Sync");
            var noisy = factory.CreateLogger("Noisy.Library");
            TestLogs.SyncFailed(sync, new InvalidOperationException($"for {Email}"));
            TestLogs.BelowDefault(sync);
            TestLogs.BelowOverride(noisy);
        }

        ProbeSinkExtensions.Probe.Events.ShouldBeEmpty("a sink from settings must not be added at all");
        console.Events.Select(e => e.MessageTemplate.Text).ShouldBe(["Sync failed"]);
        console.Json().ShouldNotContain(Email);
    }

    [Fact]
    public async Task Sentry_receives_no_log_events_only_captured_exceptions()
    {
        var transport = new CapturingSentryTransport();
        using var factory = ApiFactory.WithServices(
            _ => { },
            webHost => webHost.UseSentry(sentry =>
            {
                SentrySetup.Configure(sentry, "https://public@sentry.invalid/1", "test");
                sentry.Transport = transport;
            }));
        _ = factory.CreateClient(); // starts the host, and Sentry with it
        factory.Services.GetRequiredService<ILoggerFactory>().ShouldBeOfType<ExceptionArgumentScrubbingLoggerFactory>();

        var saving = factory.Services.GetRequiredService<ILoggerFactory>().CreateLogger("Microsoft.EntityFrameworkCore.Update");
        TestLogs.SyncFailed(saving, new InvalidOperationException($"for {Email}"));
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));
        transport.Envelopes.ShouldBeEmpty("Serilog owns the logger factory, so Sentry's logger provider gets nothing");

        // The transport works: a capture does arrive.
        SentrySdk.CaptureException(new InvalidOperationException("probe"));
        await SentrySdk.FlushAsync(TimeSpan.FromSeconds(5));
        transport.Envelopes.ShouldHaveSingleItem();
    }

    private static ServiceProvider LoggingServices(
        IConfiguration settings,
        ObservabilityOptions options,
        CollectingLogSink console,
        HttpMessageHandler? otlp)
    {
        var services = new ServiceCollection();
        services.AddSingleton<ILogEventSink>(console);
        ObservabilitySetup.AddKitaabLogging(services, settings, options, writeToConsole: false, otlpHandler: otlp);
        return services.BuildServiceProvider();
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
}

/// <summary>
/// Log events for the tests. SaveChangesFailed is defined the way EF Core defines it
/// (LoggerMessage.Define, EF's template with PascalCase placeholders): the exception is both the
/// event's exception and a template argument, which the source generator wouldn't allow.
/// </summary>
internal static partial class TestLogs
{
    private static readonly Action<Microsoft.Extensions.Logging.ILogger, string, string, Exception, Exception?> SaveChangesFailedEvent =
        LoggerMessage.Define<string, string, Exception>(
            LogLevel.Error,
            new EventId(10000, "SaveChangesFailed"),
            "An exception occurred in the database while saving changes for context type '{ContextType}'.{NewLine}{Error}");

    public static void SaveChangesFailed(Microsoft.Extensions.Logging.ILogger logger, string contextType, string newLine, Exception error) =>
        SaveChangesFailedEvent(logger, contextType, newLine, error, error);

    [LoggerMessage(Level = LogLevel.Error, Message = "Sync failed")]
    public static partial void SyncFailed(Microsoft.Extensions.Logging.ILogger logger, Exception exception);

    [LoggerMessage(Level = LogLevel.Debug, Message = "below the default level")]
    public static partial void BelowDefault(Microsoft.Extensions.Logging.ILogger logger);

    [LoggerMessage(Level = LogLevel.Warning, Message = "below the override")]
    public static partial void BelowOverride(Microsoft.Extensions.Logging.ILogger logger);
}

/// <summary>A sink that Serilog's settings reader could add by name ("Serilog:WriteTo").</summary>
public static class ProbeSinkExtensions
{
    internal static CollectingLogSink Probe { get; } = new();

    public static LoggerConfiguration KitaabTestProbe(this LoggerSinkConfiguration writeTo)
    {
        ArgumentNullException.ThrowIfNull(writeTo);
        return writeTo.Sink(new ForwardingSink());
    }

    private sealed class ForwardingSink : ILogEventSink
    {
        public void Emit(LogEvent logEvent) => Probe.Emit(logEvent);
    }
}
