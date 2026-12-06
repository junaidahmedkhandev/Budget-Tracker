using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text.Json;
using Kitaab.Api.Problems;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Admin.RemoteConfig;
using Microsoft.AspNetCore.Http.Json;
using Microsoft.Extensions.Options;
using Microsoft.Net.Http.Headers;

namespace Kitaab.Api.Endpoints.Admin;

/// <summary>
/// GET /v1/config (PLAN §10.3): anonymous, cached privately by clients for an hour, with an ETag so a refresh
/// costs a 304. Guests call only this endpoint.
/// </summary>
public static class RemoteConfigEndpoints
{
    public const string PlatformInvalid = "platform_invalid";
    public const string AppVersionInvalid = "app_version_invalid";

    public static IEndpointRouteBuilder MapRemoteConfigEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/v1/config", GetConfigAsync)
            .WithName("GetRemoteConfig")
            .WithTags("Config")
            .WithSummary("Remote config for one platform and app version")
            .Produces<RemoteConfigDto>(StatusCodes.Status200OK)
            .Produces(StatusCodes.Status304NotModified)
            .ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .RequireRateLimiting(Hosting.RateLimits.Config);
        return app;
    }

    /// <param name="platform">"android" or "ios".</param>
    /// <param name="appVersion">The app's MAJOR.MINOR.PATCH version, used to target notices.</param>
    private static async Task<IResult> GetConfigAsync(
        string? platform,
        string? appVersion,
        HttpContext http,
        IQueryHandler<GetRemoteConfigQuery, RemoteConfigDto> handler,
        IOptions<JsonOptions> json,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        ClientPlatform? client = platform switch
        {
            "android" => ClientPlatform.Android,
            "ios" => ClientPlatform.Ios,
            _ => null,
        };
        if (client is null)
        {
            errors["platform"] = [PlatformInvalid];
        }

        AppVersion? version = null;
        if (appVersion is not null)
        {
            if (AppVersion.TryParse(appVersion, out var parsed))
            {
                version = parsed;
            }
            else
            {
                errors["appVersion"] = [AppVersionInvalid];
            }
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        RemoteConfigDto config;
        try
        {
            config = await handler.HandleAsync(new GetRemoteConfigQuery(client!.Value, version), cancellationToken)
                .ConfigureAwait(false);
        }
        catch (RemoteConfigUnavailableException)
        {
            // No good config since this process started (already logged once per cache period). The app
            // keeps its cached config and forced-update decision, and asks again on its next start.
            http.Response.Headers.CacheControl = "no-store";
            http.Response.Headers.RetryAfter = "30";
            return TypedResults.Problem(
                statusCode: StatusCodes.Status503ServiceUnavailable,
                extensions: new Dictionary<string, object?> { ["code"] = ProblemCodes.ConfigUnavailable });
        }

        var body = JsonSerializer.SerializeToUtf8Bytes(config, json.Value.SerializerOptions);
        var etag = new EntityTagHeaderValue($"\"{Base64Url.EncodeToString(SHA256.HashData(body))}\"");
        http.Response.Headers.ETag = etag.ToString();
        // Private: a forced update must not sit in a shared cache for an hour (owner, Phase 1 review).
        http.Response.Headers.CacheControl = "private, max-age=3600";

        var ifNoneMatch = http.Request.GetTypedHeaders().IfNoneMatch;
        if (ifNoneMatch.Any(tag => tag.Compare(etag, useStrongComparison: false)))
        {
            return TypedResults.StatusCode(StatusCodes.Status304NotModified);
        }

        return TypedResults.Bytes(body, "application/json");
    }
}
