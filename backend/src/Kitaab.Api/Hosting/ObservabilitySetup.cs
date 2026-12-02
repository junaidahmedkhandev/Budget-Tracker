using Kitaab.Infrastructure.Observability;
using Npgsql;
using OpenTelemetry;
using OpenTelemetry.Exporter;
using OpenTelemetry.Metrics;
using OpenTelemetry.Resources;
using OpenTelemetry.Trace;
using Sentry.Extensibility;
using Serilog;
using Serilog.Formatting.Compact;
using Serilog.Sinks.OpenTelemetry;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Logs (Serilog, compact JSON to stdout), traces and metrics (OpenTelemetry) and errors (Sentry),
/// PLAN §3.3. Exporters are off unless configured; nothing sensitive is logged (SensitiveDataEnricher).
/// </summary>
public static class ObservabilitySetup
{
    public static WebApplicationBuilder AddKitaabObservability(this WebApplicationBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);

        var options = builder.Configuration.GetSection(ObservabilityOptions.Section).Get<ObservabilityOptions>()
            ?? new ObservabilityOptions();
        var otlpEndpoint = string.IsNullOrWhiteSpace(options.OtlpEndpoint) ? null : new Uri(options.OtlpEndpoint);

        builder.Services.AddSerilog((_, logger) =>
        {
            logger.ReadFrom.Configuration(builder.Configuration)
                .Enrich.FromLogContext()
                .Enrich.With<SensitiveDataEnricher>()
                .WriteTo.Console(new RenderedCompactJsonFormatter());

            if (otlpEndpoint is not null)
            {
                logger.WriteTo.OpenTelemetry(sink =>
                {
                    sink.Endpoint = new Uri(otlpEndpoint, "v1/logs").ToString();
                    sink.Protocol = OtlpProtocol.HttpProtobuf;
                    sink.ResourceAttributes = new Dictionary<string, object>
                    {
                        ["service.name"] = options.ServiceName,
                        ["deployment.environment"] = options.Environment,
                    };
                });
            }
        });

        var telemetry = builder.Services.AddOpenTelemetry()
            .ConfigureResource(resource => resource
                .AddService(options.ServiceName)
                .AddAttributes([new KeyValuePair<string, object>("deployment.environment", options.Environment)]))
            .WithTracing(tracing => tracing
                .AddAspNetCoreInstrumentation(aspNet =>
                    aspNet.Filter = context => !context.Request.Path.StartsWithSegments("/health", StringComparison.Ordinal))
                .AddHttpClientInstrumentation()
                .AddNpgsql())
            .WithMetrics(metrics => metrics
                .AddAspNetCoreInstrumentation()
                .AddHttpClientInstrumentation());

        if (otlpEndpoint is not null)
        {
            telemetry.UseOtlpExporter(OtlpExportProtocol.HttpProtobuf, otlpEndpoint);
        }

        if (!string.IsNullOrWhiteSpace(options.SentryDsn))
        {
            builder.WebHost.UseSentry(sentry =>
            {
                sentry.Dsn = options.SentryDsn;
                sentry.Environment = options.Environment;
                sentry.SendDefaultPii = false;
                sentry.MaxRequestBodySize = RequestSize.None;
                sentry.MaxBreadcrumbs = 0;
                sentry.SetBeforeSend((sentryEvent, _) => SentryEventScrubber.Scrub(sentryEvent));
            });
        }

        return builder;
    }
}
