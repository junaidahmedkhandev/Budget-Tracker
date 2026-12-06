using System.ComponentModel.DataAnnotations;
using System.Globalization;
using System.Security.Claims;
using System.Threading.RateLimiting;
using Kitaab.Api.Problems;
using Kitaab.Infrastructure.Identity;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.IdentityModel.JsonWebTokens;

namespace Kitaab.Api.Hosting;

/// <summary>Settings section "RateLimits": the PLAN §10.4 numbers, configurable so tests can use small ones.</summary>
public sealed class RateLimitOptions
{
    public const string Section = "RateLimits";

    [Range(1, 10_000)] public int SignInPerIpPerMinute { get; set; } = 10;

    [Range(1, 10_000)] public int AccountEmailsPerIpPerHour { get; set; } = 5;

    [Range(1, 10_000)] public int EmailLinkTokensPerIpPerMinute { get; set; } = 10;

    [Range(1, 10_000)] public int RefreshPerDevicePerMinute { get; set; } = 30;

    /// <summary>A ceiling per client address over the per-device refresh limit (owner's 2A review item 4), generous for shared mobile IPs.</summary>
    [Range(1, 100_000)] public int RefreshPerIpPerMinute { get; set; } = 120;

    [Range(1, 10_000)] public int ConfigPerIpPerMinute { get; set; } = 60;

    [Range(1, 100_000)] public int SignedInPerUserPerMinute { get; set; } = 300;
}

/// <summary>
/// The rate-limit classes (PLAN §10.4), on ASP.NET Core's built-in limiter, in memory per instance. A
/// rejection is <c>429 rate_limited</c> with <c>Retry-After</c>, and counts in the
/// <c>kitaab.rate_limited</c> metric labelled with the class only. The per-email limits live in the
/// handlers, because the address is in the body.
/// </summary>
public static class RateLimits
{
    public const string SignIn = "sign_in";
    public const string AccountEmails = "account_emails";
    public const string EmailLinkTokens = "email_link_tokens";
    public const string Refresh = "refresh";
    public const string Config = "config";
    public const string SignedIn = "signed_in";

    public static IServiceCollection AddKitaabRateLimits(this IServiceCollection services, IConfiguration configuration)
    {
        var limits = configuration.GetSection(RateLimitOptions.Section).Get<RateLimitOptions>() ?? new RateLimitOptions();
        Validator.ValidateObject(limits, new ValidationContext(limits), validateAllProperties: true);
        services.AddOptions<RateLimitOptions>().BindConfiguration(RateLimitOptions.Section).ValidateDataAnnotations();
        services.AddSingleton<RefreshIpCeiling>();

        services.AddRateLimiter(limiter =>
        {
            limiter.AddPolicy(SignIn, http => PerIp(http, limits.SignInPerIpPerMinute, TimeSpan.FromMinutes(1)));
            limiter.AddPolicy(AccountEmails, http => PerIp(http, limits.AccountEmailsPerIpPerHour, TimeSpan.FromHours(1)));
            limiter.AddPolicy(EmailLinkTokens, http => PerIp(http, limits.EmailLinkTokensPerIpPerMinute, TimeSpan.FromMinutes(1)));
            limiter.AddPolicy(Config, http => PerIp(http, limits.ConfigPerIpPerMinute, TimeSpan.FromMinutes(1)));
            limiter.AddPolicy(Refresh, http => Window(
                "device:" + (DeviceHeaders.TryDeviceIdOf(http)?.ToString("N") ?? IpOf(http)), limits.RefreshPerDevicePerMinute, TimeSpan.FromMinutes(1)));
            limiter.AddPolicy(SignedIn, http => Window(
                "user:" + (http.User.FindFirstValue(JwtRegisteredClaimNames.Sub) ?? IpOf(http)), limits.SignedInPerUserPerMinute, TimeSpan.FromMinutes(1)));

            limiter.OnRejected = OnRejectedAsync;
        });
        return services;
    }

    private static RateLimitPartition<string> PerIp(HttpContext http, int permits, TimeSpan window) => Window("ip:" + IpOf(http), permits, window);

    private static RateLimitPartition<string> Window(string key, int permits, TimeSpan window) =>
        RateLimitPartition.GetFixedWindowLimiter(key, _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = permits,
            Window = window,
            QueueLimit = 0,
        });

    /// <summary>The client's address key (App Platform's proxy sets the address through the forwarded headers).</summary>
    internal static string IpOf(HttpContext http) => ClientAddress.KeyOf(http.Connection.RemoteIpAddress);

    private static async ValueTask OnRejectedAsync(OnRejectedContext context, CancellationToken cancellationToken)
    {
        var http = context.HttpContext;
        var policy = http.GetEndpoint()?.Metadata.GetMetadata<EnableRateLimitingAttribute>()?.PolicyName ?? "unknown";
        http.RequestServices.GetRequiredService<KitaabMetrics>().CountRateLimited(policy);

        var retryAfter = context.Lease.TryGetMetadata(MetadataName.RetryAfter, out var wait) ? wait : TimeSpan.FromMinutes(1);
        await ProblemWriting.RateLimitedAsync(http, retryAfter).ConfigureAwait(false);
    }
}

internal static class ProblemWriting
{
    /// <summary>A 429 rate_limited ProblemDetails with Retry-After in whole seconds (at least 1).</summary>
    public static async Task RateLimitedAsync(HttpContext http, TimeSpan retryAfter)
    {
        http.Response.StatusCode = StatusCodes.Status429TooManyRequests;
        http.Response.Headers.RetryAfter = Math.Max(1, (int)Math.Ceiling(retryAfter.TotalSeconds)).ToString(CultureInfo.InvariantCulture);
        await http.RequestServices.GetRequiredService<IProblemDetailsService>().WriteAsync(new ProblemDetailsContext
        {
            HttpContext = http,
            ProblemDetails = { Status = StatusCodes.Status429TooManyRequests, Extensions = { ["code"] = ProblemCodes.RateLimited } },
        }).ConfigureAwait(false);
    }
}

/// <summary>
/// The key every per-IP limit uses (PLAN §10.4; owner's 2A review item 9). An IPv6 client usually controls a
/// whole /64 and could use a new address for every request, so IPv6 is keyed by its /64 prefix. IPv4 is
/// keyed by the full address, and an IPv4-mapped IPv6 address counts as the IPv4 address it carries.
/// </summary>
public static class ClientAddress
{
    public static string KeyOf(System.Net.IPAddress? address)
    {
        if (address is null)
        {
            return "unknown";
        }

        if (address.IsIPv4MappedToIPv6)
        {
            address = address.MapToIPv4();
        }

        if (address.AddressFamily != System.Net.Sockets.AddressFamily.InterNetworkV6)
        {
            return "ip4:" + address;
        }

        Span<byte> bytes = stackalloc byte[16];
        address.TryWriteBytes(bytes, out _);
        bytes[8..].Clear();
        return "ip6:" + new System.Net.IPAddress(bytes) + "/64";
    }
}

/// <summary>
/// The per-address ceiling on refresh (owner's 2A review item 4), on top of the per-device policy: a client
/// can't get round the device limit by sending a new X-Device-Id each time. An endpoint filter, so it runs
/// after the policy and both must pass; a rejection is a 429 counted as "refresh_per_ip".
/// </summary>
internal sealed class RefreshIpCeiling : IDisposable
{
    public const string LimitClass = "refresh_per_ip";

    private readonly PartitionedRateLimiter<string> _limiter;

    public RefreshIpCeiling(Microsoft.Extensions.Options.IOptions<RateLimitOptions> options)
    {
        var permits = options.Value.RefreshPerIpPerMinute;
        _limiter = PartitionedRateLimiter.Create<string, string>(key => RateLimitPartition.GetFixedWindowLimiter(
            key, _ => new FixedWindowRateLimiterOptions { PermitLimit = permits, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
    }

    public static async ValueTask<object?> FilterAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        var ceiling = context.HttpContext.RequestServices.GetRequiredService<RefreshIpCeiling>();
        using var lease = ceiling._limiter.AttemptAcquire(RateLimits.IpOf(context.HttpContext));
        if (!lease.IsAcquired)
        {
            throw new Kitaab.Application.Identity.RateLimitedException(
                lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter) ? retryAfter : TimeSpan.FromMinutes(1), LimitClass);
        }

        return await next(context).ConfigureAwait(false);
    }

    public void Dispose() => _limiter.Dispose();
}
