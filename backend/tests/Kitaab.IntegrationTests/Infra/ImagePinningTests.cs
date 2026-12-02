using System.Text.RegularExpressions;
using Kitaab.IntegrationTests.TestServices;

namespace Kitaab.IntegrationTests.Infra;

/// <summary>
/// Every image is pinned by digest (PLAN §4.4), so a re-pushed tag can't change what runs. Dependabot
/// updates the tag and the digest together.
/// </summary>
public sealed partial class ImagePinningTests
{
    [Theory]
    [InlineData("postgres")]
    [InlineData("seaweedfs")]
    [InlineData("mailpit")]
    public void Compose_services_are_pinned_by_digest(string service) =>
        PinnedByDigest().IsMatch(ComposeImages.For(service)).ShouldBeTrue(ComposeImages.For(service));

    [Fact]
    public void Dockerfile_base_images_are_pinned_by_digest()
    {
        var external = File.ReadAllLines(RepositoryPaths.Get("backend", "Dockerfile"))
            .Where(line => line.StartsWith("FROM ", StringComparison.Ordinal))
            .Select(line => line.Split(' ', StringSplitOptions.RemoveEmptyEntries)[1])
            .Where(image => image.Contains('/', StringComparison.Ordinal))
            .ToList();

        external.ShouldNotBeEmpty();
        external.ShouldAllBe(image => PinnedByDigest().IsMatch(image));
    }

    [GeneratedRegex("^[a-z0-9./-]+:[A-Za-z0-9._-]+@sha256:[0-9a-f]{64}$")]
    private static partial Regex PinnedByDigest();
}
