using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Email;
using Kitaab.Infrastructure.Identity;
using Kitaab.Infrastructure.Persistence;
using Kitaab.IntegrationTests.Api;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Time.Testing;
using Serilog.Core;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The API on a migrated PostgreSQL database with Mailpit for email: one per test, so tests never share
/// data or rate-limit counters. Time is a <see cref="FakeTimeProvider"/> (starting now), the breach check
/// talks to <see cref="FakeHibp"/>, and the outbox is dispatched when a test calls
/// <see cref="DispatchOutboxAsync"/> (the Hangfire tests use the real trigger and server).
/// </summary>
internal sealed class IdentityHost : IAsyncDisposable
{
    public const string AppVersion = "0.2.0";
    public const string Password = "correct horse battery 42";

    private readonly ApiFactory _factory;

    private IdentityHost(ApiFactory factory, FakeTimeProvider time, FakeHibp hibp, TestGoogleIssuer google, CollectingLogSink logs, string connectionString)
    {
        _factory = factory;
        Time = time;
        Hibp = hibp;
        Google = google;
        Logs = logs;
        ConnectionString = connectionString;
    }

    public FakeTimeProvider Time { get; }

    public FakeHibp Hibp { get; }

    /// <summary>Google, as far as the API can tell: a test issuer with its own keys (tests never call Google).</summary>
    public TestGoogleIssuer Google { get; }

    /// <summary>Every log event the API wrote, after the scrubbing pipeline.</summary>
    public CollectingLogSink Logs { get; }

    public string ConnectionString { get; }

    public IServiceProvider Services => _factory.Services;

    public static async Task<IdentityHost> StartAsync(
        PostgresServer postgres,
        MailServer mail,
        IReadOnlyDictionary<string, string?>? extraSettings = null,
        Action<IServiceCollection>? services = null,
        Action<IWebHostBuilder>? webHost = null,
        bool realOutboxTrigger = false)
    {
        var cancel = TestContext.Current.CancellationToken;
        var connectionString = await postgres.NewMigratedDatabaseAsync(cancel);
        var (smtpHost, smtpPort) = await mail.GetSmtpAsync(cancel);
        var settings = new Dictionary<string, string?>
        {
            ["Database:ConnectionString"] = connectionString,
            ["Email:Host"] = smtpHost,
            ["Email:Port"] = smtpPort.ToString(System.Globalization.CultureInfo.InvariantCulture),
            ["Email:LinkBaseUrl"] = "https://site.example.test",
            ["Hibp:Enabled"] = "true",
            ["Hibp:BaseUrl"] = "https://hibp.example.test/",
            ["RateLimits:SignInPerIpPerMinute"] = "1000",
            ["RateLimits:AccountEmailsPerIpPerHour"] = "1000",
            ["RateLimits:EmailLinkTokensPerIpPerMinute"] = "1000",
            ["RateLimits:RefreshPerDevicePerMinute"] = "1000",
            ["Identity:AccountEmailsPerAddressPerHour"] = "100",
            ["Identity:RegisterEmailsPerAddressPerHour"] = "100",
            ["Google:MetadataAddress"] = TestGoogleIssuer.MetadataAddress,
            ["Google:WebClientId"] = TestGoogleIssuer.WebClientId,
            ["Google:AndroidClientIds:0"] = TestGoogleIssuer.AndroidClientId,
        };
        foreach (var (key, value) in extraSettings ?? new Dictionary<string, string?>())
        {
            settings[key] = value;
        }

        // Start on a whole second. PostgreSQL stores timestamptz to the microsecond and Npgsql drops the
        // 100-ns digit when writing (PgTimestamp.Encode divides the ticks by 10), so a start with a fraction
        // of a microsecond reads back earlier than it was written, and a check exactly on an edge (the 60 s
        // refresh grace) would pass or fail at random (CI round 3 on PR #8).
        var now = TimeProvider.System.GetUtcNow();
        var time = new FakeTimeProvider(new DateTimeOffset(now.Ticks - (now.Ticks % TimeSpan.TicksPerSecond), TimeSpan.Zero));
        var hibp = new FakeHibp();
        var google = new TestGoogleIssuer();
        var logs = new CollectingLogSink();
        var factory = ApiFactory.OnRealServices(
            settings,
            collection =>
            {
                collection.Replace(ServiceDescriptor.Singleton<TimeProvider>(time));
                collection.AddSingleton<ILogEventSink>(logs);
                collection.AddHttpClient<IBreachedPasswords, HibpBreachedPasswords>().ConfigurePrimaryHttpMessageHandler(() => hibp);
                collection.AddHttpClient(GoogleSigningKeys.HttpClientName).ConfigurePrimaryHttpMessageHandler(() => google);
                if (!realOutboxTrigger)
                {
                    collection.Replace(ServiceDescriptor.Singleton<IOutboxDispatchTrigger, ManualOutboxTrigger>());
                }

                services?.Invoke(collection);
            },
            webHost);
        _ = factory.Server; // starts the host
        return new IdentityHost(factory, time, hibp, google, logs, connectionString);
    }

    /// <summary>A client for one device, with the app's headers.</summary>
    public HttpClient App(Guid deviceId, string appVersion = AppVersion)
    {
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", deviceId.ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", appVersion);
        client.DefaultRequestHeaders.Add("X-Platform", "android");
        return client;
    }

    /// <summary>A client with no app headers, like the website's pages.</summary>
    public HttpClient Browser() => _factory.CreateClient();

    /// <summary>Sends every due outbox message, as the Hangfire job does.</summary>
    public async Task<int> DispatchOutboxAsync()
    {
        await using var scope = _factory.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<OutboxDispatchJob>().RunAsync(TestContext.Current.CancellationToken);
    }

    public KitaabDbContext Database() => PostgresServer.CreateContext(ConnectionString);

    /// <summary>Signs up and verifies through the emailed link, as a user would.</summary>
    public async Task<Guid> CreateVerifiedAccountAsync(MailServer mail, string email, string locale = "en")
    {
        var cancel = TestContext.Current.CancellationToken;
        var client = App(Guid.CreateVersion7());
        (await client.PostAsJsonAsync("/v1/auth/register", new { email, password = Password, locale }, cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        await DispatchOutboxAsync();
        var link = await LinkAsync(mail, email, "verify-email");
        (await Browser().PostAsJsonAsync("/v1/auth/email/verify", new { userId = link.UserId, token = link.Token }, cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        return link.UserId;
    }

    /// <summary>
    /// Signs up, signs in on <paramref name="deviceId"/>, and verifies through the emailed link opened in the
    /// signed-in app, so the address is verified and the password confirmed (2A's rule). Returns the pair.
    /// </summary>
    public async Task<JsonElement> CreateSignedInConfirmedAccountAsync(MailServer mail, string email, Guid deviceId)
    {
        var cancel = TestContext.Current.CancellationToken;
        (await App(deviceId).PostAsJsonAsync("/v1/auth/register", new { email, password = Password, locale = "en" }, cancel))
            .StatusCode.ShouldBe(HttpStatusCode.Accepted);
        var pair = await LoginAsync(deviceId, email);
        await DispatchOutboxAsync();
        var link = await LinkAsync(mail, email, "verify-email");
        (await Authorized(deviceId, pair.GetProperty("accessToken").GetString()!).PostAsJsonAsync("/v1/auth/email/verify", new { userId = link.UserId, token = link.Token }, cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);
        return pair;
    }

    /// <summary>POST /v1/auth/reauth from a signed-in client; returns the response.</summary>
    public static Task<HttpResponseMessage> ReauthResponseAsync(HttpClient signedIn, string purpose, string? password = Password, string? googleIdToken = null) =>
        signedIn.PostAsJsonAsync("/v1/auth/reauth", new { purpose, password, googleIdToken }, TestContext.Current.CancellationToken);

    /// <summary>A reauthToken for <paramref name="purpose"/> (the password re-auth must succeed).</summary>
    public static async Task<string> ReauthAsync(HttpClient signedIn, string purpose, string password = Password)
    {
        var response = await ReauthResponseAsync(signedIn, purpose, password);
        response.StatusCode.ShouldBe(HttpStatusCode.OK, await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        return (await response.Content.ReadFromJsonAsync<JsonElement>(TestContext.Current.CancellationToken)).GetProperty("reauthToken").GetString()!;
    }

    /// <summary>A request carrying a reauthToken in the X-Reauth-Token header.</summary>
    public static HttpRequestMessage WithReauth(HttpMethod method, string path, string? reauthToken, object? body = null)
    {
        var request = new HttpRequestMessage(method, path) { Content = body is null ? null : JsonContent.Create(body) };
        if (reauthToken is not null)
        {
            request.Headers.Add("X-Reauth-Token", reauthToken);
        }

        return request;
    }

    public async Task<JsonElement> LoginAsync(Guid deviceId, string email, string password = Password)
    {
        var response = await LoginResponseAsync(deviceId, email, password);
        response.StatusCode.ShouldBe(HttpStatusCode.OK, await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        return await response.Content.ReadFromJsonAsync<JsonElement>(TestContext.Current.CancellationToken);
    }

    public Task<HttpResponseMessage> LoginResponseAsync(Guid deviceId, string email, string password = Password) =>
        App(deviceId).PostAsJsonAsync(
            "/v1/auth/login",
            new { email, password, device = new { deviceId, deviceName = "Redmi Note 11", platform = "android", appVersion = AppVersion } },
            TestContext.Current.CancellationToken);

    /// <summary>POST /v1/auth/google from one device with a token from the test issuer (valid unless <paramref name="claims"/> say otherwise).</summary>
    public Task<HttpResponseMessage> GoogleSignInAsync(Guid deviceId, string sub, string email, string? locale = null, System.Text.Json.Nodes.JsonObject? claims = null) =>
        App(deviceId).PostAsJsonAsync(
            "/v1/auth/google",
            new
            {
                idToken = Google.Mint(claims ?? TestGoogleIssuer.Claims(Time.GetUtcNow(), sub, email)),
                device = new { deviceId, deviceName = "Redmi Note 11", platform = "android", appVersion = AppVersion },
                locale,
            },
            TestContext.Current.CancellationToken);

    public HttpClient Authorized(Guid deviceId, string accessToken)
    {
        var client = App(deviceId);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return client;
    }

    /// <summary>The user ID and token from the newest email to <paramref name="email"/> with a link to <paramref name="page"/>.</summary>
    public static async Task<(Guid UserId, string Token, MailMessage Message)> LinkAsync(MailServer mail, string email, string page)
    {
        var cancel = TestContext.Current.CancellationToken;
        foreach (var summary in await mail.WaitForAsync(email, 1, cancel))
        {
            var message = await mail.GetAsync(summary.ID, cancel);
            var marker = $"https://site.example.test/{page}#u=";
            var start = message.Text.IndexOf(marker, StringComparison.Ordinal);
            if (start < 0)
            {
                continue;
            }

            var fragment = message.Text[(start + marker.Length)..].Split('\n')[0].Trim();
            var parts = fragment.Split("&t=");
            return (Guid.Parse(parts[0]), parts[1], message);
        }

        throw new InvalidOperationException($"No {page} link reached {email}.");
    }

    public async ValueTask DisposeAsync() => await _factory.DisposeAsync();

    /// <summary>Records dispatch triggers instead of enqueueing Hangfire jobs.</summary>
    private sealed class ManualOutboxTrigger : IOutboxDispatchTrigger
    {
        public void Trigger()
        {
        }
    }
}

/// <summary>
/// A stand-in for the HIBP range API: answers with padded lines, reports the passwords in
/// <see cref="Breached"/>, or fails like an outage. It records each prefix it was asked for.
/// </summary>
public sealed class FakeHibp : HttpMessageHandler
{
    public HashSet<string> Breached { get; } = new(StringComparer.Ordinal);

    public bool Down { get; set; }

    public List<string> RequestedPaths { get; } = [];

    public List<string?> PaddingHeaders { get; } = [];

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        RequestedPaths.Add(request.RequestUri!.AbsolutePath);
        PaddingHeaders.Add(request.Headers.TryGetValues("Add-Padding", out var values) ? values.Single() : null);
        if (Down)
        {
            throw new HttpRequestException("HIBP is down (test).");
        }

        var prefix = request.RequestUri.AbsolutePath[^5..];
        var body = new StringBuilder();
        foreach (var password in Breached)
        {
#pragma warning disable CA5350 // the HIBP protocol, as in HibpBreachedPasswords
            var hash = Convert.ToHexString(SHA1.HashData(Encoding.UTF8.GetBytes(password)));
#pragma warning restore CA5350
            if (hash.StartsWith(prefix, StringComparison.Ordinal))
            {
                body.Append(hash[5..]).Append(":42\r\n");
            }
        }

        body.Append("0000000000000000000000000000000000A:0\r\n"); // a padded line
        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(body.ToString()) });
    }
}
