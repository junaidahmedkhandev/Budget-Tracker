using System.Text.Json.Serialization;
using Hangfire;
using Kitaab.Api.Admin.Cli;
using Kitaab.Api.Endpoints.Admin;
using Kitaab.Api.Endpoints.Entitlements;
using Kitaab.Api.Endpoints.Identity;
using Kitaab.Api.Hosting;
using Kitaab.Api.Problems;
using Kitaab.Domain.SharedKernel.Text;
using Kitaab.Infrastructure;
using Kitaab.Infrastructure.Hosting;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.AspNetCore.HttpOverrides;
using Scalar.AspNetCore;
using Serilog;

// Development secrets (PLAN §10.2): `admin <verb>` writes them into user secrets and exits.
if (args is ["admin", .. var adminArgs])
{
    return AdminCli.Run(adminArgs, Console.Out, TimeProvider.System);
}

// Fail fast if NFKC doesn't work in this runtime (PLAN §4.4): App Platform then keeps the previous
// deployment, because this one never becomes healthy.
var selfTestFailure = NormalizationSelfTest.FindFailure(TextNormalizer.Normalize);
if (selfTestFailure is not null)
{
    await Console.Error.WriteLineAsync(
        $"Startup self-test failed: text normalization (ICU) doesn't work in this runtime. {selfTestFailure}")
        .ConfigureAwait(false);
    return 1;
}

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOptions<ApiOptions>()
    .BindConfiguration(ApiOptions.Section)
    .ValidateDataAnnotations()
    .ValidateWhenStarting();
builder.Services.AddOptions<ObservabilityOptions>()
    .BindConfiguration(ObservabilityOptions.Section)
    .ValidateDataAnnotations()
    .Validate(o => o.HasValidOtlpEndpoint(), "Observability:OtlpEndpoint must be empty or an absolute http(s) URL.")
    .ValidateWhenStarting();
var http = builder.Configuration.GetSection(HttpEdgeOptions.Section).Get<HttpEdgeOptions>() ?? new HttpEdgeOptions();

builder.AddKitaabObservability();
builder.WebHost.ConfigureKestrel(kestrel =>
{
    kestrel.AddServerHeader = false;
    kestrel.Limits.MaxRequestBodySize = 2 * 1024 * 1024; // 2 MB, also applied after decompression
});

builder.Services.AddKitaabProblemDetails();
builder.Services.AddRequestDecompression();
builder.Services.AddCors(cors => cors.AddDefaultPolicy(policy =>
    policy.WithOrigins([.. http.AllowedOrigins]).AllowAnyHeader().AllowAnyMethod()));
builder.Services.ConfigureHttpJsonOptions(json =>
{
    // Unknown fields are rejected (PLAN §15.1). Numbers must be JSON numbers: the web defaults also
    // accept "12345" for 12345, which is looser input than the API allows, and makes the OpenAPI
    // document type every integer as "integer or string".
    json.SerializerOptions.UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow;
    json.SerializerOptions.NumberHandling = JsonNumberHandling.Strict;
});
builder.Services.AddHealthChecks();
builder.Services.AddOpenApi(openApi =>
{
    openApi.AddDocumentTransformer((document, _, _) =>
    {
        document.Info.Title = "Kitaab API";
        document.Info.Version = "v1";
        OpenResponseSchemas.Apply(document);
        return Task.CompletedTask;
    });
    openApi.AddOperationTransformer(Reauthentication.DocumentHeaderAsync);
});
builder.Services.AddApplicationHandlers();
builder.Services.AddInfrastructure(builder.Configuration, builder.Environment);
builder.Services.AddKitaabAuthentication();
builder.Services.AddKitaabRateLimits(builder.Configuration);

if (http.TrustForwardedHeaders)
{
    builder.Services.Configure<ForwardedHeadersOptions>(forwarded =>
    {
        forwarded.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
        forwarded.KnownIPNetworks.Clear();
        forwarded.KnownProxies.Clear();
    });
}

var app = builder.Build();

// Pipeline order: PLAN §3.3.
if (http.TrustForwardedHeaders)
{
    app.UseForwardedHeaders();
}

app.UseMiddleware<CorrelationIdMiddleware>();
app.UseSerilogRequestLogging();
app.UseExceptionHandler();
app.UseStatusCodePages();
if (!app.Environment.IsDevelopment())
{
    app.UseHsts();
}

app.UseMiddleware<SecurityHeadersMiddleware>();
app.UseRequestDecompression(); // the Kestrel body limit above also applies to the decompressed body
app.UseCors();

// Device headers, then the 426 app-version check, then authentication, then the rate limiter (after
// authentication, so the per-user limit knows the user), then authorization (PLAN §3.3, §10.1, §10.4).
app.UseMiddleware<DeviceHeaders>();
app.UseMiddleware<AppVersionCheck>();
app.UseAuthentication();
app.UseRateLimiter();
app.UseAuthorization();

app.MapHealthChecks("/health/live", new HealthCheckOptions
{
    Predicate = _ => false,
    ResponseWriter = HealthResponse.WriteAsync,
});
app.MapHealthChecks("/health/ready", new HealthCheckOptions
{
    Predicate = check => check.Tags.Contains(DependencyInjection.ReadyTag),
    ResponseWriter = HealthResponse.WriteAsync,
});

app.MapRemoteConfigEndpoints();
app.MapAuthEndpoints();
app.MapSessionEndpoints();
app.MapMeEndpoints();
app.MapEntitlementEndpoints();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.MapScalarApiReference();
    if (!StartupValidation.IsGeneratingOpenApiDocument && app.Configuration.GetValue("Jobs:RunServer", defaultValue: true))
    {
        // Local only: Hangfire's default dashboard filter allows requests from this machine alone. Only
        // with the job server: mapping it opens Hangfire's storage at startup.
        app.MapHangfireDashboard("/hangfire");
    }
}

await app.RunAsync().ConfigureAwait(false);
return 0;

/// <summary>Visible to the integration tests' WebApplicationFactory.</summary>
public partial class Program;
