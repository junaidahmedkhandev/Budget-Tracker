using DotNet.Testcontainers.Configurations;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// Tests that need Docker (Testcontainers). GitHub Actions sets CI=true, and there they always run, so
/// a broken Docker setup fails the build instead of skipping. On a machine without Docker they're
/// skipped with a reason (owner, 2026-12-02: Docker is checked in CI until it's installed locally).
/// </summary>
internal static class DockerGate
{
    // Testcontainers pings the Docker endpoint once; the configuration is null when none answered.
    private static readonly Lazy<bool> DockerAnswers = new(() => TestcontainersSettings.OS.DockerEndpointAuthConfig is not null);

    public static bool IsCi { get; } =
        string.Equals(Environment.GetEnvironmentVariable("CI"), "true", StringComparison.OrdinalIgnoreCase);

    /// <summary>Skips the calling test when Docker can't be reached, except in CI.</summary>
    public static void RequireDocker() =>
        Assert.SkipUnless(IsCi || DockerAnswers.Value, "Docker isn't available on this machine; this test runs in GitHub Actions.");
}
