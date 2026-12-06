using Kitaab.Api.Hosting;
using Kitaab.Api.Problems;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Application.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Api.Endpoints.Identity;

/// <summary>The device a sign-in comes from (PLAN §10.3).</summary>
public sealed record DeviceRequest(Guid? DeviceId, string? DeviceName, string? Platform, string? AppVersion);

public sealed record RegisterRequest(string? Email, string? Password, string? Locale);

public sealed record EmailRequest(string? Email);

public sealed record EmailLinkRequest(Guid? UserId, string? Token);

public sealed record LoginRequest(string? Email, string? Password, DeviceRequest? Device);

public sealed record RefreshRequest(string? RefreshToken, Guid? DeviceId);

public sealed record ResetPasswordRequest(Guid? UserId, string? Token, string? NewPassword);

/// <summary>
/// /v1/auth (PLAN §10.3). Tokens travel only in request bodies and the Authorization header, never in a
/// URL (PLAN §10.2). Responses that carry tokens are never cached.
/// </summary>
public static class AuthEndpoints
{
    public const string Required = "required";
    public const string DeviceIdMismatch = "device_id_mismatch";
    public const string PlatformInvalid = "platform_invalid";
    public const string AppVersionInvalid = "app_version_invalid";
    public const string DeviceNameInvalid = "device_name_invalid";
    public const int MaxDeviceNameLength = 100;

    public static IEndpointRouteBuilder MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/v1/auth").WithTags("Auth");

        auth.MapPost("/register", RegisterAsync)
            .WithName("Register").WithSummary("Create an account (always 202)")
            .RequireRateLimiting(RateLimits.AccountEmails)
            .Produces(StatusCodes.Status202Accepted).ProducesValidationProblem().ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/email/verify", VerifyEmailAsync)
            .WithName("VerifyEmail").WithSummary("Verify the address with the emailed link's token")
            .RequireRateLimiting(RateLimits.EmailLinkTokens)
            .Produces(StatusCodes.Status204NoContent).ProducesValidationProblem().ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/email/resend", ResendAsync)
            .WithName("ResendVerification").WithSummary("Send the verification email again (always 202)")
            .RequireRateLimiting(RateLimits.AccountEmails)
            .Produces(StatusCodes.Status202Accepted).ProducesValidationProblem().ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/login", LoginAsync)
            .WithName("Login").WithSummary("Sign in with email and password")
            .RequireRateLimiting(RateLimits.SignIn)
            .Produces<TokenPair>().ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/refresh", RefreshAsync)
            .WithName("Refresh").WithSummary("Rotate the refresh token (ADR-0012)")
            .RequireRateLimiting(RateLimits.Refresh)
            .Produces<TokenPair>().ProducesValidationProblem()
            .ProducesProblem(StatusCodes.Status401Unauthorized).ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/logout", LogoutAsync)
            .WithName("Logout").WithSummary("End this session")
            .RequireAuthorization().RequireRateLimiting(RateLimits.SignedIn)
            .Produces(StatusCodes.Status204NoContent).ProducesProblem(StatusCodes.Status401Unauthorized);
        auth.MapPost("/password/forgot", ForgotAsync)
            .WithName("ForgotPassword").WithSummary("Email a reset link (always 202)")
            .RequireRateLimiting(RateLimits.AccountEmails)
            .Produces(StatusCodes.Status202Accepted).ProducesValidationProblem().ProducesProblem(StatusCodes.Status429TooManyRequests);
        auth.MapPost("/password/reset", ResetAsync)
            .WithName("ResetPassword").WithSummary("Set a new password with the emailed link's token; ends every session")
            .RequireRateLimiting(RateLimits.EmailLinkTokens)
            .Produces(StatusCodes.Status204NoContent).ProducesValidationProblem().ProducesProblem(StatusCodes.Status429TooManyRequests);
        return app;
    }

    private static async Task<IResult> RegisterAsync(RegisterRequest body, ICommandHandler<RegisterCommand, Done> handler, CancellationToken cancellationToken)
    {
        RequireAll(("email", body.Email), ("password", body.Password), ("locale", body.Locale));
        await handler.HandleAsync(new RegisterCommand(body.Email!, body.Password!, body.Locale!), cancellationToken).ConfigureAwait(false);
        return TypedResults.Accepted((string?)null);
    }

    private static async Task<IResult> VerifyEmailAsync(EmailLinkRequest body, ICommandHandler<VerifyEmailCommand, Done> handler, CancellationToken cancellationToken)
    {
        RequireAll(("userId", body.UserId), ("token", body.Token));
        await handler.HandleAsync(new VerifyEmailCommand(body.UserId!.Value, body.Token!), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> ResendAsync(EmailRequest body, ICommandHandler<ResendVerificationCommand, Done> handler, CancellationToken cancellationToken)
    {
        RequireAll(("email", body.Email));
        await handler.HandleAsync(new ResendVerificationCommand(body.Email!), cancellationToken).ConfigureAwait(false);
        return TypedResults.Accepted((string?)null);
    }

    private static async Task<IResult> LoginAsync(LoginRequest body, HttpContext http, ICommandHandler<LoginCommand, TokenPair> handler, CancellationToken cancellationToken)
    {
        RequireAll(("email", body.Email), ("password", body.Password), ("device", body.Device));
        var device = ToDevice(body.Device!, DeviceHeaders.DeviceIdOf(http));
        var pair = await handler.HandleAsync(new LoginCommand(body.Email!, body.Password!, device), cancellationToken).ConfigureAwait(false);
        return NoStore(http, TypedResults.Ok(pair));
    }

    private static async Task<IResult> RefreshAsync(RefreshRequest body, HttpContext http, ICommandHandler<RefreshCommand, TokenPair> handler, CancellationToken cancellationToken)
    {
        RequireAll(("refreshToken", body.RefreshToken), ("deviceId", body.DeviceId));
        var pair = await handler.HandleAsync(
            new RefreshCommand(body.RefreshToken!, body.DeviceId!.Value, DeviceHeaders.DeviceIdOf(http)), cancellationToken).ConfigureAwait(false);
        return NoStore(http, TypedResults.Ok(pair));
    }

    private static async Task<IResult> LogoutAsync(HttpContext http, ICommandHandler<LogoutCommand, Done> handler, CancellationToken cancellationToken)
    {
        await handler.HandleAsync(new LogoutCommand(Authentication.CallerOf(http)), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    private static async Task<IResult> ForgotAsync(EmailRequest body, ICommandHandler<ForgotPasswordCommand, Done> handler, CancellationToken cancellationToken)
    {
        RequireAll(("email", body.Email));
        await handler.HandleAsync(new ForgotPasswordCommand(body.Email!), cancellationToken).ConfigureAwait(false);
        return TypedResults.Accepted((string?)null);
    }

    private static async Task<IResult> ResetAsync(ResetPasswordRequest body, ICommandHandler<ResetPasswordCommand, Done> handler, CancellationToken cancellationToken)
    {
        RequireAll(("userId", body.UserId), ("token", body.Token), ("newPassword", body.NewPassword));
        await handler.HandleAsync(new ResetPasswordCommand(body.UserId!.Value, body.Token!, body.NewPassword!), cancellationToken).ConfigureAwait(false);
        return TypedResults.NoContent();
    }

    /// <summary>The body's device, checked: its ID must be the X-Device-Id header's.</summary>
    private static DeviceInfo ToDevice(DeviceRequest device, Guid headerDeviceId)
    {
        RequireAll(("device.deviceId", device.DeviceId), ("device.deviceName", device.DeviceName), ("device.platform", device.Platform), ("device.appVersion", device.AppVersion));
        if (device.DeviceId != headerDeviceId)
        {
            throw Invalid("device.deviceId", DeviceIdMismatch);
        }

        var name = device.DeviceName!.Trim();
        if (name.Length == 0 || name.Length > MaxDeviceNameLength || name.Any(char.IsControl))
        {
            throw Invalid("device.deviceName", DeviceNameInvalid);
        }

        if (device.Platform is not ("android" or "ios"))
        {
            throw Invalid("device.platform", PlatformInvalid);
        }

        if (!AppVersion.TryParse(device.AppVersion!, out _))
        {
            throw Invalid("device.appVersion", AppVersionInvalid);
        }

        return new DeviceInfo(device.DeviceId!.Value, name, device.Platform, device.AppVersion!);
    }

    internal static void RequireAll(params (string Field, object? Value)[] fields)
    {
        foreach (var (field, value) in fields)
        {
            if (value is null)
            {
                throw Invalid(field, Required);
            }
        }
    }

    private static DomainRuleException Invalid(string field, string code) => new(code, $"Invalid {field}.") { Field = field };

    private static IResult NoStore(HttpContext http, IResult result)
    {
        http.Response.Headers.CacheControl = "no-store";
        return result;
    }
}
