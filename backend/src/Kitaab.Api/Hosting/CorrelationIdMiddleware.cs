using System.Diagnostics;
using System.Text.RegularExpressions;
using Serilog.Context;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Accepts a well-formed X-Correlation-Id (or makes one), echoes it, and attaches it to logs and traces
/// (PLAN §3.3, §10.1). ProblemDetails include it as correlationId.
/// </summary>
public sealed partial class CorrelationIdMiddleware(RequestDelegate next)
{
    public const string HeaderName = "X-Correlation-Id";

    public async Task InvokeAsync(HttpContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        var incoming = context.Request.Headers[HeaderName].ToString();
        var correlationId = WellFormed().IsMatch(incoming) ? incoming : Guid.CreateVersion7().ToString("N");

        context.TraceIdentifier = correlationId;
        context.Response.Headers[HeaderName] = correlationId;
        Activity.Current?.SetTag("correlation.id", correlationId);

        using (LogContext.PushProperty("CorrelationId", correlationId))
        {
            await next(context).ConfigureAwait(false);
        }
    }

    [GeneratedRegex("^[A-Za-z0-9._-]{1,64}$")]
    private static partial Regex WellFormed();
}
