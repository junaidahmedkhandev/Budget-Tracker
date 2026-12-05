using Kitaab.Application.Admin.RemoteConfig;

namespace Kitaab.UnitTests.Application.Admin;

public sealed class GetRemoteConfigHandlerTests
{
    private static readonly LocalizedText Text = new("Hello", "سلام");

    [Fact]
    public async Task It_returns_the_platform_versions_flags_and_maintenance()
    {
        var store = new FakeStore(Snapshot(
            platforms: new Dictionary<ClientPlatform, PlatformVersions>
            {
                [ClientPlatform.Android] = new(AppVersion.Parse("1.2.0"), AppVersion.Parse("1.4.1")),
            },
            maintenance: new MaintenanceState(true, Text)));

        var result = await new GetRemoteConfigHandler(store).HandleAsync(
            new GetRemoteConfigQuery(ClientPlatform.Android, AppVersion.Parse("1.3.0")),
            TestContext.Current.CancellationToken);

        result.MinSupportedVersion.ShouldBe("1.2.0");
        result.LatestVersion.ShouldBe("1.4.1");
        result.Flags["newHome"].ShouldBeTrue();
        result.KillSwitches["attachments"].ShouldBeFalse();
        result.Maintenance.ShouldBe(new MaintenanceDto(true, Text));
    }

    [Fact]
    public async Task A_platform_without_settings_has_no_requirements()
    {
        var result = await new GetRemoteConfigHandler(new FakeStore(Snapshot())).HandleAsync(
            new GetRemoteConfigQuery(ClientPlatform.Ios, null),
            TestContext.Current.CancellationToken);

        result.MinSupportedVersion.ShouldBe("0.0.0");
        result.LatestVersion.ShouldBe("0.0.0");
    }

    [Theory]
    [InlineData(null, new[] { "everyone" })]
    [InlineData("1.0.0", new[] { "everyone", "up-to-1.1" })]
    [InlineData("1.1.0", new[] { "everyone", "from-1.1", "up-to-1.1", "only-1.1" })]
    [InlineData("1.2.0", new[] { "everyone", "from-1.1" })]
    public async Task Version_limited_notices_reach_only_versions_in_their_range(string? appVersion, string[] expectedIds)
    {
        var v = AppVersion.Parse;
        var notices = new RemoteNotice[]
        {
            new("everyone", "info", Text, Text, null, null),
            new("from-1.1", "info", Text, Text, v("1.1.0"), null),
            new("up-to-1.1", "warning", Text, Text, null, v("1.1.0")),
            new("only-1.1", "info", Text, Text, v("1.1.0"), v("1.1.0")),
        };

        var result = await new GetRemoteConfigHandler(new FakeStore(Snapshot(notices: notices))).HandleAsync(
            new GetRemoteConfigQuery(ClientPlatform.Android, appVersion is null ? null : v(appVersion)),
            TestContext.Current.CancellationToken);

        result.Notices.Select(n => n.Id).ShouldBe(expectedIds);
    }

    private static RemoteConfigSnapshot Snapshot(
        Dictionary<ClientPlatform, PlatformVersions>? platforms = null,
        RemoteNotice[]? notices = null,
        MaintenanceState? maintenance = null) =>
        new(
            platforms ?? [],
            new Dictionary<string, bool> { ["newHome"] = true },
            new Dictionary<string, bool> { ["attachments"] = false },
            notices ?? [],
            maintenance ?? new MaintenanceState(false, null));

    [Fact]
    public async Task Unavailable_config_reaches_the_endpoint_unchanged_so_it_can_answer_503()
    {
        var cause = new InvalidOperationException("connection refused");
        var handler = new GetRemoteConfigHandler(new UnavailableStore(new RemoteConfigUnavailableException("No good config.", cause)));

        var error = await Should.ThrowAsync<RemoteConfigUnavailableException>(() => handler.HandleAsync(
            new GetRemoteConfigQuery(ClientPlatform.Android, null),
            TestContext.Current.CancellationToken));

        error.InnerException.ShouldBeSameAs(cause);
        new RemoteConfigUnavailableException().Message.ShouldBe("Remote config is unavailable.");
    }

    private sealed class FakeStore(RemoteConfigSnapshot snapshot) : IRemoteConfigStore
    {
        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) => Task.FromResult(snapshot);
    }

    private sealed class UnavailableStore(RemoteConfigUnavailableException error) : IRemoteConfigStore
    {
        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) => Task.FromException<RemoteConfigSnapshot>(error);
    }
}
