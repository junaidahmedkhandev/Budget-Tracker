using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace Kitaab.Api.Hosting;

/// <summary>Health responses are small JSON documents, without check details (PLAN §3.3).</summary>
public static class HealthResponse
{
    public static Task WriteAsync(HttpContext context, HealthReport report)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(report);

        return context.Response.WriteAsJsonAsync(new { status = report.Status.ToString() });
    }
}
