using System.Text.Json;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Admin;

namespace Kitaab.IntegrationTests.Admin;

public sealed class RemoteConfigParserTests
{
    [Fact]
    public void Every_key_is_parsed()
    {
        var snapshot = RemoteConfigParser.Parse(new Dictionary<string, string>
        {
            ["platform.android"] = """{"minSupportedVersion":"1.0.0","latestVersion":"1.2.3"}""",
            ["platform.ios"] = """{"minSupportedVersion":"0.0.0","latestVersion":"0.0.0"}""",
            ["flags"] = """{"quickText":true}""",
            ["killSwitches"] = """{"attachments":true}""",
            ["notices"] = """[{"id":"n1","severity":"warning","title":{"en":"T","ur":"ٹ"},"body":{"en":"B","ur":"ب"},"minAppVersion":"1.0.0","maxAppVersion":null}]""",
            ["maintenance"] = """{"active":true,"message":{"en":"Back soon","ur":"جلد واپس"}}""",
        });

        snapshot.Platforms[ClientPlatform.Android].ShouldBe(new PlatformVersions(AppVersion.Parse("1.0.0"), AppVersion.Parse("1.2.3")));
        snapshot.Platforms.ShouldContainKey(ClientPlatform.Ios);
        snapshot.Flags["quickText"].ShouldBeTrue();
        snapshot.KillSwitches["attachments"].ShouldBeTrue();
        snapshot.Notices.Single().MinAppVersion.ShouldBe(AppVersion.Parse("1.0.0"));
        snapshot.Notices.Single().MaxAppVersion.ShouldBeNull();
        snapshot.Maintenance.ShouldBe(new MaintenanceState(true, new LocalizedText("Back soon", "جلد واپس")));
    }

    [Fact]
    public void Missing_keys_mean_nothing_is_configured()
    {
        var snapshot = RemoteConfigParser.Parse(new Dictionary<string, string>());

        snapshot.Platforms.ShouldBeEmpty();
        snapshot.Flags.ShouldBeEmpty();
        snapshot.KillSwitches.ShouldBeEmpty();
        snapshot.Notices.ShouldBeEmpty();
        snapshot.Maintenance.Active.ShouldBeFalse();
    }

    [Theory]
    [InlineData("flags", """{"quickText":"yes"}""")]
    [InlineData("platform.android", """{"minSupportedVersion":"1.0","latestVersion":"1.0.0"}""")]
    [InlineData("maintenance", """{"active":false,"typo":1}""")]
    [InlineData("notices", "null")]
    [InlineData("flags", "{")]
    public void A_malformed_value_is_an_error_not_a_silent_default(string key, string value)
    {
        // The error names the row's key (logged by RemoteConfigCache), and wraps the parser's own error.
        var error = Should.Throw<RemoteConfigFormatException>(() => RemoteConfigParser.Parse(new Dictionary<string, string> { [key] = value }));

        error.Key.ShouldBe(key);
        error.InnerException!.GetType().ShouldBeOneOf(typeof(JsonException), typeof(FormatException));
    }
}
