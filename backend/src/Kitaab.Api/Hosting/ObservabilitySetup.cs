using Kitaab.Infrastructure.Observability;
using Npgsql;
using OpenTelemetry.Exporter;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;
using Sentry.Extensibility;
using Serilog;
using Serilog.Core;
using Serilog.Formatting.Compact;
using Serilog.Sinks.OpenTelemetry;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Logs (Serilog, compact JSON to stdout), traces and metrics (OpenTelemetry) and errors (Sentry),
/// PLAN §3.3. Exporters are off unless configured. Nothing sensitive is logged (SensitiveDataEnricher),
/// and no exception message reaches any sink, trace or Sentry event: only types and stack traces
/// (ExceptionScrubbingSink, TraceExceptionScrubbing, SentryEventScrubber).
/// </summary>
public static class ObservabilitySetup
{
    public static WebApplicationBuilder AddKitaabObservability(this WebApplicationBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);

        var options = builder.Configuration.GetSection(ObservabilityOptions.Section).Get<ObservabilityOptions>()
            ?? new ObservabilityOptions();
        var otlpEndpoint = OtlpEndpoint(options);

        // Sinks registered in DI join the scrubbed ones; only tests register any.
        builder.Services.AddSerilog((services, logger) =>
            ConfigureLogger(logger, builder.Configuration, options, services.GetServices<ILogEventSink>()));

        var telemetry = builder.Services.AddOpenTelemetry()
            .ConfigureResource(resource => resource
                .AddService(options.ServiceName)
                .AddAttributes([new KeyValuePair<string, object>("deployment.environment", options.Environment)]))
            .WithTracing(tracing =>
            {
                tracing
                    .AddAspNetCoreInstrumentation(aspNet =>
                    {
                        aspNet.Filter = context => !context.Request.Path.StartsWithSegments("/health", StringComparison.Ordinal);
                        aspNet.RecordException = false;
                    })
                    .AddHttpClientInstrumentation(http => http.RecordException = false)
                    .AddNpgsql()
                    .AddKitaabExceptionScrubbing(); // before the exporter, so it runs first
                if (otlpEndpoint is not null)
                {
                    tracing.AddOtlpExporter(otlp => UseEndpoint(otlp, otlpEndpoint, "v1/traces"));
                }
            })
            .WithMetrics(metrics =>
            {
                metrics
                    .AddAspNetCoreInstrumentation()
                    .AddHttpClientInstrumentation();
                if (otlpEndpoint is not null)
                {
                    metrics.AddOtlpExporter(otlp => UseEndpoint(otlp, otlpEndpoint, "v1/metrics"));
                }
            });
        _ = telemetry;

        if (!string.IsNullOrWhiteSpace(options.SentryDsn))
        {
            builder.WebHost.UseSentry(sentry =>
            {
                SentrySetup.Configure(sentry, options.SentryDsn, options.Environment);
                sentry.MaxRequestBodySize = RequestSize.None;
            });
        }

        return builder;
    }

    /// <summary>
    /// The Serilog pipeline: settings from configuration, the sensitive-data enricher, then the console,
    /// the OTLP sink when configured, and <paramref name="extraSinks"/>, all behind
    /// <see cref="ExceptionScrubbingSink"/>.
    /// </summary>
    internal static void ConfigureLogger(
        LoggerConfiguration logger,
        IConfiguration configuration,
        ObservabilityOptions options,
        IEnumerable<ILogEventSink> extraSinks,
        bool writeToConsole = true,
        HttpMessageHandler? otlpHandler = null)
    {
        var otlpEndpoint = OtlpEndpoint(options);
        logger.ReadFrom.Configuration(configuration)
            .Enrich.FromLogContext()
            .Enrich.With<SensitiveDataEnricher>()
            .WriteTo.Scrubbed(sinks =>
            {
                if (writeToConsole)
                {
                    sinks.Console(new RenderedCompactJsonFormatter());
                }

                if (otlpEndpoint is not null)
                {
                    sinks.OpenTelemetry(sink =>
                    {
                        sink.Endpoint = new Uri(otlpEndpoint, "v1/logs").ToString();
                        sink.Protocol = OtlpProtocol.HttpProtobuf;
                        sink.HttpMessageHandler = otlpHandler;
                        sink.ResourceAttributes = new Dictionary<string, object>
                        {
                            ["service.name"] = options.ServiceName,
                            ["deployment.environment"] = options.Environment,
                        };
                    });
                }

                foreach (var sink in extraSinks)
                {
                    sinks.Sink(sink);
                }
            });
    }

    private static Uri? OtlpEndpoint(ObservabilityOptions options) =>
        string.IsNullOrWhiteSpace(options.OtlpEndpoint) ? null : new Uri(options.OtlpEndpoint);

    private static void UseEndpoint(OtlpExporterOptions otlp, Uri endpoint, string signalPath)
    {
        // Set explicitly, the endpoint is used as is, so it carries the signal's path.
        otlp.Endpoint = new Uri(endpoint, signalPath);
        otlp.Protocol = OtlpExportProtocol.HttpProtobuf;
    }
}
