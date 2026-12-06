using System.Net;
using DotNet.Testcontainers.Builders;
using Kitaab.IntegrationTests.TestServices;

namespace Kitaab.IntegrationTests.Api;

/// <summary>
/// The built API image (PLAN §4.4). The API exits before serving anything if the NFKC self-test fails,
/// so an answer from /health/live shows that text normalization works on the chiseled "-extra"
/// runtime. CI builds the image and sets KITAAB_API_IMAGE; locally, build it first (CLAUDE.md Commands).
/// </summary>
public sealed class ApiImageTests
{
    private const ushort ApiPort = 8080;

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task The_image_starts_with_the_text_normalization_self_test_passing()
    {
        await using var container = new ContainerBuilder(ApiImage())
            .WithEnvironment("Api__PublicBaseUrl", "http://localhost:8080")
            // Startup checks that these are set but doesn't connect, and /health/live needs neither.
            .WithEnvironment("Database__ConnectionString", "Host=database.invalid;Database=kitaab")
            .WithEnvironment("ObjectStorage__ServiceUrl", "http://storage.invalid:8333")
            .WithEnvironment("ObjectStorage__Region", "us-east-1")
            .WithEnvironment("ObjectStorage__Bucket", "kitaab-unused")
            .WithEnvironment("ObjectStorage__AccessKeyId", "unused")
            .WithEnvironment("ObjectStorage__SecretAccessKey", "unused")
            // Production validates every 2A setting at start: the secrets are this run's (TestSecrets),
            // made in memory and never written anywhere; the job server stays off (no database here).
            .WithEnvironment("Jwt__Issuer", "http://localhost:8080")
            .WithEnvironment("Jwt__Audience", "kitaab-app")
            .WithEnvironment("Jwt__ActiveKid", TestSecrets.Kid)
            .WithEnvironment("Jwt__SigningKeys__0__Kid", TestSecrets.Kid)
            .WithEnvironment("Jwt__SigningKeys__0__PrivateKeyPem", TestSecrets.SigningKeyPem)
            .WithEnvironment("Identity__EmailHashKey", TestSecrets.EmailHashKey)
            .WithEnvironment("DataProtection__CertificatePfx", TestSecrets.DataProtection.PfxBase64)
            .WithEnvironment("DataProtection__CertificatePassword", TestSecrets.DataProtection.Password)
            .WithEnvironment("Email__Host", "mail.invalid")
            .WithEnvironment("Email__FromAddress", "no-reply@example.test")
            .WithEnvironment("Email__LinkBaseUrl", "https://site.example.test")
            .WithEnvironment("Jobs__RunServer", "false")
            .WithPortBinding(ApiPort, assignRandomHostPort: true)
            .WithWaitStrategy(Wait.ForUnixContainer()
                .UntilHttpRequestIsSucceeded(request => request.ForPort(ApiPort).ForPath("/health/live")))
            .Build();

        await container.StartAsync(Cancel);

        using var http = new HttpClient { BaseAddress = new Uri($"http://{container.Hostname}:{container.GetMappedPublicPort(ApiPort)}") };
        var live = await http.GetAsync(new Uri("/health/live", UriKind.Relative), Cancel);
        live.StatusCode.ShouldBe(HttpStatusCode.OK);
        var (stdout, stderr) = await container.GetLogsAsync(ct: Cancel);
        (stdout + stderr).ShouldNotContain("self-test failed");
    }

    private static string ApiImage()
    {
        DockerGate.RequireDocker();
        var image = Environment.GetEnvironmentVariable("KITAAB_API_IMAGE");
        Assert.SkipWhen(
            string.IsNullOrWhiteSpace(image) && !DockerGate.IsCi,
            "Build the API image and set KITAAB_API_IMAGE to run this test (CLAUDE.md Commands).");
        return string.IsNullOrWhiteSpace(image)
            ? throw new InvalidOperationException("CI must build the API image and set KITAAB_API_IMAGE.")
            : image;
    }
}
