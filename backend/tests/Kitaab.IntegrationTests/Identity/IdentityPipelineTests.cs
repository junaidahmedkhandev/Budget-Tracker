using System.Diagnostics.Metrics;
using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Identity;
using Kitaab.IntegrationTests.Api;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Options;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The 2A pipeline without a database (PLAN §10.1, §10.4; owner's 2A review items 1, 8 and 9): device
/// headers, the 426 check, the rate limits with their metric, the hashing limit, and the 2 MB body limit
/// on a real Kestrel server. These run on any machine.
/// </summary>
public sealed class IdentityPipelineTests
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static readonly object LoginBody = new
    {
        email = "ali@example.com",
        password = "correct horse 42",
        device = new { deviceId = Guid.Empty, deviceName = "Phone", platform = "android", appVersion = "0.2.0" },
    };

    [Fact]
    public async Task App_endpoints_require_the_device_headers()
    {
        using var factory = Factory(new AppVersion(0, 1, 0));
        var client = factory.CreateClient();

        var response = await client.PostAsJsonAsync("/v1/auth/login", LoginBody, Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        var errors = (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("errors");
        errors.GetProperty("X-Device-Id")[0].GetString().ShouldBe("device_id_required");
        errors.GetProperty("X-App-Version")[0].GetString().ShouldBe("app_version_required");
    }

    [Theory]
    [InlineData("not-a-guid", "device_id_invalid")]
    [InlineData("00000000-0000-0000-0000-000000000000", "device_id_invalid")]
    public async Task A_malformed_device_id_is_refused(string deviceId, string code)
    {
        using var factory = Factory(new AppVersion(0, 1, 0));
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", deviceId);
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");

        var response = await client.PostAsJsonAsync("/v1/auth/login", LoginBody, Cancel);

        (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("errors").GetProperty("X-Device-Id")[0].GetString().ShouldBe(code);
    }

    [Theory]
    [InlineData("/v1/config?platform=android")]
    public async Task Config_never_requires_the_headers(string path)
    {
        using var factory = Factory(new AppVersion(0, 1, 0));

        (await factory.CreateClient().GetAsync(path, Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Theory]
    [InlineData("/v1/auth/email/verify")]
    [InlineData("/v1/auth/password/reset")]
    public async Task The_websites_link_endpoints_never_require_the_headers(string path)
    {
        using var factory = Factory(new AppVersion(0, 1, 0));

        // An empty body: the answer is about the body, not about missing headers.
        var response = await factory.CreateClient().PostAsJsonAsync(path, new { }, Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        var errors = (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("errors");
        errors.TryGetProperty("X-Device-Id", out _).ShouldBeFalse();
        errors.TryGetProperty("userId", out _).ShouldBeTrue();
    }

    [Fact]
    public async Task An_app_below_the_minimum_version_gets_426_everywhere_including_config()
    {
        using var factory = Factory(new AppVersion(0, 3, 0));
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", Guid.CreateVersion7().ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.9");
        client.DefaultRequestHeaders.Add("X-Platform", "android");

        foreach (var response in new[]
                 {
                     await client.PostAsJsonAsync("/v1/auth/login", LoginBody, Cancel),
                     await client.GetAsync("/v1/config?platform=android", Cancel),
                 })
        {
            response.StatusCode.ShouldBe(HttpStatusCode.UpgradeRequired);
            (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("code").GetString().ShouldBe("app_version_unsupported");
        }

        // Without X-App-Version, config still answers: old apps learn they must update there.
        (await factory.CreateClient().GetAsync("/v1/config?platform=android", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Fact]
    public async Task A_rate_limit_answers_429_with_Retry_After_and_counts_its_class_only()
    {
        using var factory = ApiFactory.WithSettings(new Dictionary<string, string?> { ["RateLimits:SignInPerIpPerMinute"] = "2" });
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", Guid.CreateVersion7().ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");
        var counted = new List<(long Value, KeyValuePair<string, object?>[] Tags)>();
        using var listener = Listen(counted);

        for (var i = 0; i < 2; i++)
        {
            (await client.PostAsJsonAsync("/v1/auth/login", new { }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        }

        var limited = await client.PostAsJsonAsync("/v1/auth/login", new { }, Cancel);

        limited.StatusCode.ShouldBe(HttpStatusCode.TooManyRequests);
        limited.Headers.RetryAfter!.Delta!.Value.ShouldBeGreaterThan(TimeSpan.Zero);
        (await limited.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("code").GetString().ShouldBe("rate_limited");
        var (value, tags) = counted.ShouldHaveSingleItem();
        value.ShouldBe(1);
        tags.ShouldBe([new KeyValuePair<string, object?>("class", "sign_in")]);
    }

    [Fact]
    public async Task Unknown_json_fields_in_a_login_are_refused_without_echoing_the_body()
    {
        using var factory = new ApiFactory();
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", Guid.CreateVersion7().ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");

        var response = await client.PostAsync(
            "/v1/auth/login",
            new StringContent("""{"email":"ali@example.com","password":"hunter2 secret 42","isAdmin":true}""", Encoding.UTF8, "application/json"),
            Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        var text = await response.Content.ReadAsStringAsync(Cancel);
        text.ShouldNotContain("hunter2");
        text.ShouldNotContain("ali@example.com");
    }

    [Fact]
    public async Task The_hashing_limit_turns_a_burst_into_429s_and_the_dummy_check_queues_the_same_way()
    {
        var options = Options.Create(new IdentitySecurityOptions { MaxConcurrentHashes = 1, HashQueueTimeout = TimeSpan.FromMilliseconds(100) });
        using var hashing = new PasswordHashing(options);

        // Eight at once with one slot and 100 ms of patience: a 210,000-iteration hash takes longer than
        // that on any machine we use, so some must be turned away.
        var attempts = Enumerable.Range(0, 8)
            .Select(i => Task.Run(
                async () =>
                {
                    if (i % 2 == 0)
                    {
                        await hashing.HashAsync("correct horse 42", Cancel);
                    }
                    else
                    {
                        using var slot = await hashing.AcquireAsync(Cancel);
                        slot.Verify(null, "correct horse 42");
                    }
                },
                Cancel))
            .ToArray();
        var outcomes = await Task.WhenAll(attempts.Select(async attempt =>
        {
            try
            {
                await attempt;
                return "done";
            }
            catch (Application.Identity.RateLimitedException limited)
            {
                limited.LimitClass.ShouldBe(PasswordHashing.LimitClass);
                return "limited";
            }
        }));

        outcomes.ShouldContain("done");
        outcomes.ShouldContain("limited");
    }

    [Fact]
    public async Task The_dummy_check_fails_and_a_real_hash_verifies()
    {
        using var hashing = new PasswordHashing(Options.Create(new IdentitySecurityOptions()));
        var hash = await hashing.HashAsync("correct horse 42", Cancel);

        using var slot = await hashing.AcquireAsync(Cancel);
        slot.Verify(hash, "correct horse 42").ShouldBe(Application.Identity.PasswordVerification.Success);
        slot.Verify(hash, "wrong horse 4242").ShouldBe(Application.Identity.PasswordVerification.Failed);
        slot.Verify(null, "correct horse 42").ShouldBe(Application.Identity.PasswordVerification.Failed);
    }

    [Fact]
    public async Task A_body_over_2_MB_is_refused_by_Kestrel()
    {
        using var factory = new ApiFactory();
        factory.UseKestrel(0);
        factory.StartServer();
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", Guid.CreateVersion7().ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");
        var body = $"{{\"email\":\"{new string('a', (2 * 1024 * 1024) + 1)}\"}}";

        var response = await client.PostAsync("/v1/auth/email/resend", new StringContent(body, Encoding.UTF8, "application/json"), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.RequestEntityTooLarge);
        (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("code").GetString().ShouldBe("payload_too_large");
    }

    private static ApiFactory Factory(AppVersion minimum) =>
        ApiFactory.WithServices(services => services.Replace(ServiceDescriptor.Scoped<IRemoteConfigStore>(_ => new FixedConfig(minimum))));

    private static MeterListener Listen(List<(long Value, KeyValuePair<string, object?>[] Tags)> counted)
    {
        var listener = new MeterListener
        {
            InstrumentPublished = (instrument, l) =>
            {
                if (instrument.Meter.Name == KitaabMetrics.MeterName && instrument.Name == "kitaab.rate_limited")
                {
                    l.EnableMeasurementEvents(instrument);
                }
            },
        };
        listener.SetMeasurementEventCallback<long>((_, value, tags, _) =>
        {
            lock (counted)
            {
                counted.Add((value, tags.ToArray()));
            }
        });
        listener.Start();
        return listener;
    }

    private sealed class FixedConfig(AppVersion minimum) : IRemoteConfigStore
    {
        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) =>
            Task.FromResult(new RemoteConfigSnapshot(
                new Dictionary<ClientPlatform, PlatformVersions> { [ClientPlatform.Android] = new(minimum, minimum) },
                new Dictionary<string, bool>(),
                new Dictionary<string, bool>(),
                [],
                new MaintenanceState(false, null)));
    }
}
