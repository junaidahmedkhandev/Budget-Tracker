using Kitaab.Api.Hosting;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.Extensions.Options;

namespace Kitaab.Api.Problems;

/// <summary>
/// Every error is RFC 9457 ProblemDetails with a stable code and the correlation ID (PLAN §10.1).
/// Stack traces and exception messages never reach clients.
/// </summary>
public static class ProblemDetailsSetup
{
    public static IServiceCollection AddKitaabProblemDetails(this IServiceCollection services)
    {
        services.AddExceptionHandler<UnhandledExceptionHandler>();
        services.AddProblemDetails(options => options.CustomizeProblemDetails = Customize);
        return services;
    }

    private static void Customize(ProblemDetailsContext context)
    {
        var problem = context.ProblemDetails;
        var status = problem.Status ?? context.HttpContext.Response.StatusCode;
        var code = problem.Extensions.TryGetValue("code", out var value) && value is string given
            ? given
            : ProblemCodes.ForStatus(status);

        var baseUrl = context.HttpContext.RequestServices.GetRequiredService<IOptions<ApiOptions>>().Value.PublicBaseUrl;
        problem.Type = $"{baseUrl.TrimEnd('/')}/problems/{code}";
        problem.Instance ??= context.HttpContext.Request.Path;
        problem.Extensions["code"] = code;
        problem.Extensions["correlationId"] = context.HttpContext.TraceIdentifier;
        problem.Extensions.Remove("traceId");
        problem.Extensions.Remove("requestId");
    }
}

/// <summary>Turns exceptions into ProblemDetails. Only 5xx errors are logged as errors.</summary>
public sealed partial class UnhandledExceptionHandler(
    IProblemDetailsService problemDetails,
    ILogger<UnhandledExceptionHandler> logger) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext httpContext, Exception exception, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(httpContext);

        var (status, code) = exception switch
        {
            BadHttpRequestException { StatusCode: StatusCodes.Status413PayloadTooLarge } =>
                (StatusCodes.Status413PayloadTooLarge, ProblemCodes.PayloadTooLarge),
            BadHttpRequestException bad => (bad.StatusCode, ProblemCodes.ForStatus(bad.StatusCode)),
            _ => (StatusCodes.Status500InternalServerError, ProblemCodes.InternalError),
        };

        if (status >= StatusCodes.Status500InternalServerError)
        {
            LogUnhandled(logger, exception);
        }

        httpContext.Response.StatusCode = status;
        return await problemDetails.TryWriteAsync(new ProblemDetailsContext
        {
            HttpContext = httpContext,
            Exception = exception,
            ProblemDetails = { Status = status, Extensions = { ["code"] = code } },
        }).ConfigureAwait(false);
    }

    [LoggerMessage(Level = LogLevel.Error, Message = "Unhandled exception")]
    private static partial void LogUnhandled(ILogger logger, Exception exception);
}
