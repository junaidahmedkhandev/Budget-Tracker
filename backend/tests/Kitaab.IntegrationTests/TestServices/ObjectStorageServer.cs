using System.Security.Cryptography;
using Amazon.Runtime;
using Amazon.S3.Model;
using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;
using Kitaab.Infrastructure.Storage;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// SeaweedFS, the local S3 store (ADR-0018): the compose image with the compose flags, started on first
/// use and shared by the test run. Like in compose, the keys come from the environment (random here) and
/// one bucket is created at startup.
/// </summary>
public sealed class ObjectStorageServer : IAsyncLifetime
{
    public const string Bucket = "kitaab-test-attachments";
    private const ushort S3Port = 8333;

    private readonly string _accessKeyId = "kitaab-test-" + RandomNumberGenerator.GetHexString(8, lowercase: true);
    private readonly string _secretAccessKey = RandomNumberGenerator.GetHexString(40, lowercase: true);
    private readonly SemaphoreSlim _startLock = new(1, 1);
    private IContainer? _container;

    /// <summary>Settings for the API or <see cref="ObjectStorageClient"/>, pointing at the container.</summary>
    public async Task<ObjectStorageOptions> GetOptionsAsync(CancellationToken cancellationToken) =>
        OptionsFor(await StartAsync(cancellationToken));

    public ValueTask InitializeAsync() => ValueTask.CompletedTask;

    public async ValueTask DisposeAsync()
    {
        if (_container is not null)
        {
            await _container.DisposeAsync();
        }

        _startLock.Dispose();
    }

    private ObjectStorageOptions OptionsFor(IContainer container) => new()
    {
        ServiceUrl = $"http://{container.Hostname}:{container.GetMappedPublicPort(S3Port)}",
        Region = "us-east-1",
        Bucket = Bucket,
        AccessKeyId = _accessKeyId,
        SecretAccessKey = _secretAccessKey,
    };

    private async Task<IContainer> StartAsync(CancellationToken cancellationToken)
    {
        DockerGate.RequireDocker();
        await _startLock.WaitAsync(cancellationToken);
        try
        {
            if (_container is null)
            {
                var container = new ContainerBuilder(ComposeImages.For("seaweedfs"))
                    // The same flags as the seaweedfs service in infra/docker-compose.yml.
                    .WithCommand("mini", "-s3.autoCreateBucket=false", "-webdav=false")
                    .WithEnvironment("AWS_ACCESS_KEY_ID", _accessKeyId)
                    .WithEnvironment("AWS_SECRET_ACCESS_KEY", _secretAccessKey)
                    .WithEnvironment("S3_BUCKET", Bucket)
                    .WithPortBinding(S3Port, assignRandomHostPort: true)
                    .WithWaitStrategy(Wait.ForUnixContainer()
                        .UntilHttpRequestIsSucceeded(request => request.ForPort(S3Port).ForPath("/healthz")))
                    .Build();
                try
                {
                    await container.StartAsync(cancellationToken);
                    await WaitForBucketAsync(OptionsFor(container), cancellationToken);
                }
                catch
                {
                    await container.DisposeAsync();
                    throw;
                }

                _container = container;
            }

            return _container;
        }
        finally
        {
            _startLock.Release();
        }
    }

    /// <summary>The gateway answers before the startup bucket exists, so wait for the bucket too.</summary>
    private static async Task WaitForBucketAsync(ObjectStorageOptions options, CancellationToken cancellationToken)
    {
        using var s3 = ObjectStorageClient.Create(options);
        for (var attempt = 1; ; attempt++)
        {
            try
            {
                await s3.HeadBucketAsync(new HeadBucketRequest { BucketName = options.Bucket }, cancellationToken);
                return;
            }
            catch (Exception exception) when (attempt < 60 && exception is AmazonServiceException or HttpRequestException)
            {
                await Task.Delay(TimeSpan.FromMilliseconds(500), cancellationToken);
            }
        }
    }
}
