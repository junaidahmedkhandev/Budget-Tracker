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

/// <summary>
/// Turns exceptions into ProblemDetails. Only 5xx errors are logged as errors; a client that hung up is
/// 499 at Information (Phase 1 review, item 5).
/// </summary>
public sealed partial class UnhandledExceptionHandler(
    IProblemDetailsService problemDetails,
    ILogger<UnhandledExceptionHandler> logger) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext httpContext, Exception exception, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(httpContext);

        if (exception is OperationCanceledException && httpContext.RequestAborted.IsCancellationRequested)
        {
            // The client hung up: normal traffic, not a server error, and nothing can be sent back. .NET's
            // exception middleware already answers this case (499) before handlers run; this guard keeps
            // the rule if that changes. Sentry reports handled exceptions from the exception feature, so
            // it's cleared. A cancellation the server caused (RequestAborted not cancelled) stays a 500.
            httpContext.Features.Set<IExceptionHandlerFeature>(null);
            httpContext.Features.Set<IExceptionHandlerPathFeature>(null);
            LogClientAborted(logger);
            if (!httpContext.Response.HasStarted)
            {
                httpContext.Response.StatusCode = StatusCodes.Status499ClientClosedRequest;
            }

            return true;
        }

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

    [LoggerMessage(Level = LogLevel.Information, Message = "Request aborted by the client")]
    private static partial void LogClientAborted(ILogger logger);
}
