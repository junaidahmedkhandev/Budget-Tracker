using Kitaab.Api.Problems;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Admin.RemoteConfig;

namespace Kitaab.Api.Hosting;

/// <summary>
/// X-Device-Id and X-App-Version on app calls (PLAN §10.1, §10.4; owner's 2A review item 1). Required on
/// every /v1 endpoint except those listed in <see cref="Optional"/>: /v1/config (old apps learn they
/// must update there, so a missing header must never fail it) and the email-link endpoints, which the
/// website's pages call from a browser. Health endpoints aren't under /v1.
/// </summary>
public sealed class DeviceHeaders(RequestDelegate next)
{
    public const string DeviceIdHeader = "X-Device-Id";
    public const string AppVersionHeader = "X-App-Version";
    public const string PlatformHeader = "X-Platform";
    public const string DeviceIdRequired = "device_id_required";
    public const string DeviceIdInvalid = "device_id_invalid";
    public const string AppVersionRequired = "app_version_required";
    public const string AppVersionInvalid = "app_version_invalid";

    private const string ItemKey = "kitaab.deviceId";

    /// <summary>The paths where the headers are accepted but never required.</summary>
    public static readonly IReadOnlySet<string> Optional = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
    {
        "/v1/config", "/v1/auth/email/verify", "/v1/auth/password/reset", "/v1/me/email/confirm", "/v1/me/email/revert",
        "/v1/auth/account/restore",
    };

    public async Task InvokeAsync(HttpContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        var path = context.Request.Path;

        // Only real endpoints: an unknown route stays a plain 404 (routing has run by now).
        if (!path.StartsWithSegments("/v1", StringComparison.OrdinalIgnoreCase) || context.GetEndpoint() is null)
        {
            await next(context).ConfigureAwait(false);
            return;
        }

        var required = !Optional.Contains(path.Value!.TrimEnd('/'));
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        var deviceId = context.Request.Headers[DeviceIdHeader].ToString();
        if (deviceId.Length == 0)
        {
            if (required)
            {
                errors[DeviceIdHeader] = [DeviceIdRequired];
            }
        }
        else if (Guid.TryParseExact(deviceId, "D", out var parsed) && parsed != Guid.Empty)
        {
            context.Items[ItemKey] = parsed;
        }
        else
        {
            errors[DeviceIdHeader] = [DeviceIdInvalid];
        }

        var appVersion = context.Request.Headers[AppVersionHeader].ToString();
        if (appVersion.Length == 0)
        {
            if (required)
            {
                errors[AppVersionHeader] = [AppVersionRequired];
            }
        }
        else if (!AppVersion.TryParse(appVersion, out _))
        {
            errors[AppVersionHeader] = [AppVersionInvalid];
        }

        if (errors.Count > 0)
        {
            await TypedResults.ValidationProblem(errors).ExecuteAsync(context).ConfigureAwait(false);
            return;
        }

        await next(context).ConfigureAwait(false);
    }

    /// <summary>The validated X-Device-Id of a request that requires it.</summary>
    public static Guid DeviceIdOf(HttpContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        return context.Items[ItemKey] is Guid id ? id : throw new InvalidOperationException("X-Device-Id wasn't validated for this endpoint.");
    }

    public static Guid? TryDeviceIdOf(HttpContext context) => context?.Items[ItemKey] as Guid?;
}

/// <summary>
/// The forced update (PLAN §10.1): a request whose X-App-Version is below the platform's minimum gets
/// 426 app_version_unsupported, wherever the header is sent. If the remote config can't be read, the
/// request goes through: a config outage must not lock every app out.
/// </summary>
public sealed class AppVersionCheck(RequestDelegate next)
{
    public const string Unsupported = "app_version_unsupported";

    public async Task InvokeAsync(HttpContext context, IQueryHandler<GetRemoteConfigQuery, RemoteConfigDto> config, IProblemDetailsService problems)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(config);
        ArgumentNullException.ThrowIfNull(problems);

        var header = context.Request.Headers[DeviceHeaders.AppVersionHeader].ToString();
        ClientPlatform? platform = context.Request.Headers[DeviceHeaders.PlatformHeader].ToString() switch
        {
            "android" => ClientPlatform.Android,
            "ios" => ClientPlatform.Ios,
            _ => null,
        };

        if (platform is { } client && AppVersion.TryParse(header, out var version)
            && context.Request.Path.StartsWithSegments("/v1", StringComparison.OrdinalIgnoreCase))
        {
            RemoteConfigDto? current = null;
            try
            {
                current = await config.HandleAsync(new GetRemoteConfigQuery(client, version), context.RequestAborted).ConfigureAwait(false);
            }
            catch (RemoteConfigUnavailableException)
            {
                // No good config since start: let the request through (see the summary).
            }

            if (current is not null && AppVersion.TryParse(current.MinSupportedVersion, out var minimum) && version < minimum)
            {
                context.Response.StatusCode = StatusCodes.Status426UpgradeRequired;
                await problems.WriteAsync(new ProblemDetailsContext
                {
                    HttpContext = context,
                    ProblemDetails = { Status = StatusCodes.Status426UpgradeRequired, Extensions = { ["code"] = Unsupported } },
                }).ConfigureAwait(false);
                return;
            }
        }

        await next(context).ConfigureAwait(false);
    }
}
