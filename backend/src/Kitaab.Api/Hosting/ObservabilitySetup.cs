using Kitaab.Infrastructure.Identity;
using Kitaab.Infrastructure.Observability;
using Npgsql;
using OpenTelemetry.Exporter;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;
using Sentry.Extensibility;
using Serilog;
using Serilog.Core;
using Serilog.Events;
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

        AddKitaabLogging(builder.Services, builder.Configuration, options);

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
                    .AddHttpClientInstrumentation(http =>
                    {
                        http.RecordException = false;

                        // No span for marked requests (the HIBP range check: its path holds a hash prefix).
                        http.FilterHttpRequestMessage = request =>
                            !request.Options.TryGetValue(OutboundRequests.Untraced, out var untraced) || !untraced;
                    })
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
    /// Logging through Microsoft.Extensions.Logging into Serilog (<see cref="ConfigureLogger"/>). Sinks
    /// registered in DI join the scrubbed ones; only tests register any.
    /// </summary>
    internal static void AddKitaabLogging(
        IServiceCollection services,
        IConfiguration configuration,
        ObservabilityOptions options,
        bool writeToConsole = true,
        HttpMessageHandler? otlpHandler = null)
    {
        services.AddSerilog((provider, logger) => ConfigureLogger(
            logger,
            configuration,
            options,
            provider.GetServices<ILogEventSink>(),
            writeToConsole,
            otlpHandler));

        // Exception template arguments are described before Serilog captures them as text
        // (ExceptionArgumentScrubbingLoggerFactory). AddSerilog's own factory is kept, wrapped.
        var serilogFactory = services.LastOrDefault(d => d.ServiceType == typeof(ILoggerFactory))
            ?? throw new InvalidOperationException("AddSerilog registered no ILoggerFactory.");
        services.Remove(serilogFactory);
        services.AddSingleton<ILoggerFactory>(provider =>
            new ExceptionArgumentScrubbingLoggerFactory(Create(serilogFactory, provider)));

        static ILoggerFactory Create(ServiceDescriptor descriptor, IServiceProvider provider) => descriptor switch
        {
            { ImplementationFactory: { } factory } => (ILoggerFactory)factory(provider),
            { ImplementationInstance: ILoggerFactory instance } => instance,
            _ => (ILoggerFactory)ActivatorUtilities.CreateInstance(provider, descriptor.ImplementationType!),
        };
    }

    /// <summary>
    /// The Serilog pipeline: the minimum levels from configuration, the sensitive-data enricher, then the
    /// console, the OTLP sink when configured, and <paramref name="extraSinks"/>, all behind
    /// <see cref="ExceptionScrubbingSink"/>. Only the levels are read from configuration
    /// (<c>Serilog:MinimumLevel</c>): a sink added through settings or an environment variable
    /// (<c>Serilog:WriteTo</c>) would bypass the scrubbing, so none is.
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
        ApplyMinimumLevels(logger, configuration.GetSection("Serilog:MinimumLevel"));
        logger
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

    /// <summary>
    /// <c>Serilog:MinimumLevel</c> as a level ("Warning") or as <c>Default</c> plus <c>Override:&lt;source&gt;</c>.
    /// An unknown level name stops startup, as Serilog's own settings reader would.
    /// </summary>
    private static void ApplyMinimumLevels(LoggerConfiguration logger, IConfigurationSection section)
    {
        if (section.Value is { } level)
        {
            logger.MinimumLevel.Is(Enum.Parse<LogEventLevel>(level, ignoreCase: true));
        }

        if (section["Default"] is { } defaultLevel)
        {
            logger.MinimumLevel.Is(Enum.Parse<LogEventLevel>(defaultLevel, ignoreCase: true));
        }

        foreach (var source in section.GetSection("Override").GetChildren())
        {
            if (source.Value is { } overrideLevel)
            {
                logger.MinimumLevel.Override(source.Key, Enum.Parse<LogEventLevel>(overrideLevel, ignoreCase: true));
            }
        }
    }

    /// <summary>
    /// The endpoint, or null when it is empty or invalid: an invalid one is reported by name by the options
    /// validation at startup, which also runs when settings are already known here.
    /// </summary>
    private static Uri? OtlpEndpoint(ObservabilityOptions options) =>
        options.HasValidOtlpEndpoint() && !string.IsNullOrWhiteSpace(options.OtlpEndpoint) ? new Uri(options.OtlpEndpoint) : null;

    private static void UseEndpoint(OtlpExporterOptions otlp, Uri endpoint, string signalPath)
    {
        // Set explicitly, the endpoint is used as is, so it carries the signal's path.
        otlp.Endpoint = new Uri(endpoint, signalPath);
        otlp.Protocol = OtlpExportProtocol.HttpProtobuf;
    }
}
