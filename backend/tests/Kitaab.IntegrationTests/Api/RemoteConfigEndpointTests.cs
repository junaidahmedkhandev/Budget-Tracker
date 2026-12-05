using System.Net;
using System.Net.Http.Headers;
using System.Text.Json;
using Kitaab.Application.Admin.RemoteConfig;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace Kitaab.IntegrationTests.Api;

/// <summary>GET /v1/config (PLAN §10.3) over HTTP, with an in-memory store.</summary>
public sealed class RemoteConfigEndpointTests
{
    private static readonly RemoteConfigSnapshot Snapshot = new(
        new Dictionary<ClientPlatform, PlatformVersions>
        {
            [ClientPlatform.Android] = new(AppVersion.Parse("1.2.0"), AppVersion.Parse("1.4.0")),
        },
        new Dictionary<string, bool> { ["quickText"] = true },
        new Dictionary<string, bool>(),
        [new RemoteNotice("eid", "info", new("Eid Mubarak", "عید مبارک"), new("Body", "متن"), null, null)],
        new MaintenanceState(false, null));

    [Fact]
    public async Task It_returns_the_config_with_an_etag_and_an_hour_of_caching()
    {
        using var factory = Factory(new FixedStore(Snapshot));
        var client = factory.CreateClient();

        var response = await client.GetAsync(new Uri("/v1/config?platform=android&appVersion=1.3.0", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
        response.Headers.ETag.ShouldNotBeNull();
        // Private: a shared cache must not hold a forced update for an hour (owner, Phase 1 review).
        response.Headers.CacheControl!.Private.ShouldBeTrue();
        response.Headers.CacheControl.Public.ShouldBeFalse();
        response.Headers.CacheControl.MaxAge.ShouldBe(TimeSpan.FromHours(1));

        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        var root = body.RootElement;
        root.GetProperty("minSupportedVersion").GetString().ShouldBe("1.2.0");
        root.GetProperty("latestVersion").GetString().ShouldBe("1.4.0");
        root.GetProperty("flags").GetProperty("quickText").GetBoolean().ShouldBeTrue();
        root.GetProperty("notices")[0].GetProperty("title").GetProperty("ur").GetString().ShouldBe("عید مبارک");
        root.GetProperty("maintenance").GetProperty("active").GetBoolean().ShouldBeFalse();
    }

    [Fact]
    public async Task A_matching_etag_gets_not_modified()
    {
        using var factory = Factory(new FixedStore(Snapshot));
        var client = factory.CreateClient();
        var first = await client.GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), TestContext.Current.CancellationToken);

        using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/config?platform=android");
        request.Headers.IfNoneMatch.Add(first.Headers.ETag!);
        var second = await client.SendAsync(request, TestContext.Current.CancellationToken);

        second.StatusCode.ShouldBe(HttpStatusCode.NotModified);
        second.Headers.ETag.ShouldBe(first.Headers.ETag);
        (await second.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken)).ShouldBeEmpty();
    }

    [Fact]
    public async Task A_different_etag_gets_the_full_config()
    {
        using var factory = Factory(new FixedStore(Snapshot));
        using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/config?platform=android");
        request.Headers.IfNoneMatch.Add(new EntityTagHeaderValue("\"stale\""));

        var response = await factory.CreateClient().SendAsync(request, TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Theory]
    [InlineData("/v1/config", "platform", "platform_invalid")]
    [InlineData("/v1/config?platform=windows", "platform", "platform_invalid")]
    [InlineData("/v1/config?platform=Android", "platform", "platform_invalid")]
    [InlineData("/v1/config?platform=android&appVersion=1.2", "appVersion", "app_version_invalid")]
    public async Task Invalid_parameters_are_a_validation_problem(string url, string field, string fieldCode)
    {
        using var factory = Factory(new FixedStore(Snapshot));

        var response = await factory.CreateClient().GetAsync(new Uri(url, UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        using var problem = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        problem.RootElement.GetProperty("code").GetString().ShouldBe("validation_failed");
        problem.RootElement.GetProperty("errors").GetProperty(field)[0].GetString().ShouldBe(fieldCode);
    }

    [Fact]
    public async Task A_failure_is_an_internal_error_without_details()
    {
        using var factory = Factory(new FailingStore());

        var response = await factory.CreateClient().GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.InternalServerError);
        response.Content.Headers.ContentType!.MediaType.ShouldBe("application/problem+json");
        var text = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
        using var problem = JsonDocument.Parse(text);
        problem.RootElement.GetProperty("code").GetString().ShouldBe("internal_error");
        text.ShouldNotContain(FailingStore.Secret);
        text.ShouldNotContain("FailingStore");
    }

    [Fact]
    public async Task With_no_good_config_it_is_unavailable_and_not_cached()
    {
        using var factory = Factory(new UnavailableStore());

        var response = await factory.CreateClient().GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.ServiceUnavailable);
        response.Headers.CacheControl!.NoStore.ShouldBeTrue();
        response.Headers.RetryAfter!.Delta.ShouldBe(TimeSpan.FromSeconds(30));
        response.Headers.ETag.ShouldBeNull();
        using var problem = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        problem.RootElement.GetProperty("code").GetString().ShouldBe("config_unavailable");
    }

    private static ApiFactory Factory(IRemoteConfigStore store) =>
        ApiFactory.WithServices(services => services.Replace(ServiceDescriptor.Scoped(_ => store)));

    private sealed class FixedStore(RemoteConfigSnapshot snapshot) : IRemoteConfigStore
    {
        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) => Task.FromResult(snapshot);
    }

    private sealed class UnavailableStore : IRemoteConfigStore
    {
        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) =>
            throw new RemoteConfigUnavailableException();
    }

    private sealed class FailingStore : IRemoteConfigStore
    {
        public const string Secret = "connection to db-host-42 refused";

        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) =>
            throw new InvalidOperationException(Secret);
    }
}
