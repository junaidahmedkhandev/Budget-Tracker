using Kitaab.Api.Hosting;
using Kitaab.Application.Identity;
using Kitaab.Domain.SharedKernel.Errors;
using Kitaab.Infrastructure.Identity;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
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

        if (exception is RateLimitedException limited)
        {
            // The hashing limit and the per-email limits (the endpoint limits answer in the rate limiter).
            ForgetException(httpContext);
            httpContext.RequestServices.GetRequiredService<KitaabMetrics>().CountRateLimited(limited.LimitClass);
            await ProblemWriting.RateLimitedAsync(httpContext, limited.RetryAfter).ConfigureAwait(false);
            return true;
        }

        var (status, code) = exception switch
        {
            BadHttpRequestException { StatusCode: StatusCodes.Status413PayloadTooLarge } =>
                (StatusCodes.Status413PayloadTooLarge, ProblemCodes.PayloadTooLarge),
            BadHttpRequestException bad => (bad.StatusCode, ProblemCodes.ForStatus(bad.StatusCode)),
            DomainRuleException => (StatusCodes.Status400BadRequest, ProblemCodes.ValidationFailed),
            AuthenticationFailedException failed => (StatusCodes.Status401Unauthorized, failed.Code),
            ForbiddenException forbidden => (StatusCodes.Status403Forbidden, forbidden.Code),
            ConflictException conflict => (StatusCodes.Status409Conflict, conflict.Code),
            ServiceUnavailableException unavailable => (StatusCodes.Status503ServiceUnavailable, unavailable.Code),
            NotFoundException notFound => (StatusCodes.Status404NotFound, notFound.Code),
            _ => (StatusCodes.Status500InternalServerError, ProblemCodes.InternalError),
        };

        if (exception is ServiceUnavailableException down)
        {
            // An expected outage of a service we depend on (Google's keys): the client retries later.
            ForgetException(httpContext);
            httpContext.Response.Headers.RetryAfter =
                Math.Max(1, (int)Math.Ceiling(down.RetryAfter.TotalSeconds)).ToString(System.Globalization.CultureInfo.InvariantCulture);
        }
        else if (status >= StatusCodes.Status500InternalServerError)
        {
            LogUnhandled(logger, exception);
        }
        else
        {
            // An expected answer (a broken rule, a failed sign-in, a missing resource), not an error:
            // nothing for Sentry, which reports handled exceptions from the exception feature.
            ForgetException(httpContext);
        }

        // A broken domain rule is a 400 validation_failed with its stable code under the field it's about
        // (Phase 1 "Later": DomainRuleException → 4xx). Its message never leaves the server.
        ProblemDetails problem = exception is DomainRuleException rule
            ? new HttpValidationProblemDetails(new Dictionary<string, string[]>(StringComparer.Ordinal) { [rule.Field ?? "$"] = [rule.Code] })
            : new ProblemDetails();
        problem.Status = status;
        problem.Extensions["code"] = code;

        httpContext.Response.StatusCode = status;
        return await problemDetails.TryWriteAsync(new ProblemDetailsContext
        {
            HttpContext = httpContext,
            Exception = exception,
            ProblemDetails = problem,
        }).ConfigureAwait(false);
    }

    private static void ForgetException(HttpContext httpContext)
    {
        httpContext.Features.Set<IExceptionHandlerFeature>(null);
        httpContext.Features.Set<IExceptionHandlerPathFeature>(null);
    }

    [LoggerMessage(Level = LogLevel.Error, Message = "Unhandled exception")]
    private static partial void LogUnhandled(ILogger logger, Exception exception);

    [LoggerMessage(Level = LogLevel.Information, Message = "Request aborted by the client")]
    private static partial void LogClientAborted(ILogger logger);
}
