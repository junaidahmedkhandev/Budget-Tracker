using Kitaab.Application.Admin.RemoteConfig;

namespace Kitaab.UnitTests.Application.Admin;

public sealed class AppVersionTests
{
    [Theory]
    [InlineData("0.0.0", 0, 0, 0)]
    [InlineData("1.2.3", 1, 2, 3)]
    [InlineData("10.20.300", 10, 20, 300)]
    public void Valid_versions_parse(string text, int major, int minor, int patch)
    {
        AppVersion.TryParse(text, out var version).ShouldBeTrue();
        version.ShouldBe(new AppVersion(major, minor, patch));
        version.ToString().ShouldBe(text);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("1.2")]
    [InlineData("1.2.3.4")]
    [InlineData("1.2.x")]
    [InlineData("1.2.3+45")]
    [InlineData("-1.2.3")]
    [InlineData("1..3")]
    [InlineData("1234567.0.0")]
    public void Invalid_versions_are_rejected(string? text)
    {
        AppVersion.TryParse(text, out _).ShouldBeFalse();
        Should.Throw<FormatException>(() => AppVersion.Parse(text!));
    }

    [Fact]
    public void Versions_compare_by_major_then_minor_then_patch()
    {
        string[] unsorted = ["1.10.0", "1.2.10", "1.2.9", "2.0.0", "0.9.99"];
        string[] sorted = ["0.9.99", "1.2.9", "1.2.10", "1.10.0", "2.0.0"];

        unsorted.Select(AppVersion.Parse).Order().Select(v => v.ToString()).ShouldBe(sorted);
        (AppVersion.Parse("1.2.3") < AppVersion.Parse("1.3.0")).ShouldBeTrue();
        (AppVersion.Parse("1.3.0") > AppVersion.Parse("1.2.3")).ShouldBeTrue();
        (AppVersion.Parse("1.2.3") <= AppVersion.Parse("1.2.3")).ShouldBeTrue();
        (AppVersion.Parse("1.2.3") >= AppVersion.Parse("1.2.4")).ShouldBeFalse();
    }
}
