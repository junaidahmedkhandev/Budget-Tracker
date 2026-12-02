using System.ComponentModel.DataAnnotations;

namespace Kitaab.Api.Hosting;

/// <summary>Settings section "Api". Validated at startup; missing values stop the process.</summary>
public sealed class ApiOptions
{
    public const string Section = "Api";

    /// <summary>The API's public base URL, e.g. https://api.example.com. Used for ProblemDetails types.</summary>
    [Required]
    [Url]
    public string PublicBaseUrl { get; set; } = string.Empty;
}

/// <summary>Settings section "Http".</summary>
public sealed class HttpEdgeOptions
{
    public const string Section = "Http";

    /// <summary>Origins allowed by CORS: the website only (PLAN §3.3). Empty means none.</summary>
    public IList<string> AllowedOrigins { get; } = [];

    /// <summary>
    /// True behind DigitalOcean App Platform, whose proxy is the only way in, so X-Forwarded-For and
    /// X-Forwarded-Proto are trusted. Off locally.
    /// </summary>
    public bool TrustForwardedHeaders { get; set; }
}

/// <summary>Settings section "Observability". Every exporter is off unless configured.</summary>
public sealed class ObservabilityOptions
{
    public const string Section = "Observability";

    [Required]
    public string ServiceName { get; set; } = "kitaab-api";

    /// <summary>OTLP endpoint for traces, metrics and logs; empty turns export off.</summary>
    public string? OtlpEndpoint { get; set; }

    public bool HasValidOtlpEndpoint() =>
        string.IsNullOrWhiteSpace(OtlpEndpoint)
        || (Uri.TryCreate(OtlpEndpoint, UriKind.Absolute, out var uri) && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps));

    /// <summary>Sentry DSN (EU region, ADR-0003); empty turns Sentry off.</summary>
    public string? SentryDsn { get; set; }

    /// <summary>Environment name reported to Sentry and OpenTelemetry.</summary>
    [Required]
    public string Environment { get; set; } = "local";
}
