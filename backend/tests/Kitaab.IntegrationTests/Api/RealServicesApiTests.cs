using System.Net;
using System.Text.Json;
using Kitaab.IntegrationTests.TestServices;

namespace Kitaab.IntegrationTests.Api;

/// <summary>
/// The API against PostgreSQL and SeaweedFS in containers: readiness checks both (PLAN §16.3), and
/// GET /v1/config is served from the migrated database.
/// </summary>
public sealed class RealServicesApiTests(PostgresServer postgres, ObjectStorageServer storage)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task It_is_ready_when_the_database_and_the_bucket_are_reachable()
    {
        using var factory = ApiFactory.WithSettings(await SettingsAsync());

        var response = await factory.CreateClient().GetAsync(new Uri("/health/ready", UriKind.Relative), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Fact]
    public async Task It_is_not_ready_when_the_bucket_is_missing()
    {
        var settings = await SettingsAsync();
        settings["ObjectStorage:Bucket"] = "kitaab-no-such-bucket";
        using var factory = ApiFactory.WithSettings(settings);

        var response = await factory.CreateClient().GetAsync(new Uri("/health/ready", UriKind.Relative), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.ServiceUnavailable);
    }

    [Fact]
    public async Task It_is_not_ready_when_the_database_is_unreachable()
    {
        var settings = await SettingsAsync();
        settings["Database:ConnectionString"] = "Host=127.0.0.1;Port=1;Database=kitaab;Username=kitaab;Password=unused;Timeout=5";
        using var factory = ApiFactory.WithSettings(settings);

        var response = await factory.CreateClient().GetAsync(new Uri("/health/ready", UriKind.Relative), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.ServiceUnavailable);
    }

    [Fact]
    public async Task It_serves_the_config_from_the_database()
    {
        using var factory = ApiFactory.WithSettings(await SettingsAsync());

        var response = await factory.CreateClient().GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
        response.Headers.ETag.ShouldNotBeNull();
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync(Cancel));
        body.RootElement.GetProperty("minSupportedVersion").GetString().ShouldBe("0.1.0");
        body.RootElement.GetProperty("latestVersion").GetString().ShouldBe("0.1.0");
        body.RootElement.GetProperty("maintenance").GetProperty("active").GetBoolean().ShouldBeFalse();
    }

    private async Task<Dictionary<string, string?>> SettingsAsync()
    {
        var s3 = await storage.GetOptionsAsync(Cancel);
        return new Dictionary<string, string?>
        {
            ["Database:ConnectionString"] = await postgres.NewMigratedDatabaseAsync(Cancel),
            ["ObjectStorage:ServiceUrl"] = s3.ServiceUrl,
            ["ObjectStorage:Region"] = s3.Region,
            ["ObjectStorage:Bucket"] = s3.Bucket,
            ["ObjectStorage:AccessKeyId"] = s3.AccessKeyId,
            ["ObjectStorage:SecretAccessKey"] = s3.SecretAccessKey,
        };
    }
}
