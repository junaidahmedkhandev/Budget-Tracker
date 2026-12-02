using System.ComponentModel.DataAnnotations;
using Amazon.Runtime;
using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;

namespace Kitaab.Infrastructure.Storage;

/// <summary>
/// Settings section "ObjectStorage": DigitalOcean Spaces in the cloud, SeaweedFS locally (ADR-0005,
/// ADR-0018). The keys are secrets: user secrets locally, encrypted environment variables in the cloud.
/// </summary>
public sealed class ObjectStorageOptions
{
    public const string Section = "ObjectStorage";

    [Required]
    [Url]
    public string ServiceUrl { get; set; } = string.Empty;

    [Required]
    public string Region { get; set; } = string.Empty;

    [Required]
    public string Bucket { get; set; } = string.Empty;

    [Required]
    public string AccessKeyId { get; set; } = string.Empty;

    [Required]
    public string SecretAccessKey { get; set; } = string.Empty;

    /// <summary>Path-style URLs (https://host/bucket/key), which SeaweedFS needs.</summary>
    public bool ForcePathStyle { get; set; } = true;
}

internal static class ObjectStorageClient
{
    public static AmazonS3Client Create(ObjectStorageOptions options) =>
        new(
            new BasicAWSCredentials(options.AccessKeyId, options.SecretAccessKey),
            new AmazonS3Config
            {
                ServiceURL = options.ServiceUrl,
                AuthenticationRegion = options.Region,
                ForcePathStyle = options.ForcePathStyle,

                // S3-compatible stores don't all support the SDK's default checksums (PLAN §4.2).
                RequestChecksumCalculation = RequestChecksumCalculation.WHEN_REQUIRED,
                ResponseChecksumValidation = ResponseChecksumValidation.WHEN_REQUIRED,
            });
}

/// <summary>Readiness: the attachment bucket is reachable with the configured keys.</summary>
internal sealed class ObjectStorageHealthCheck(IAmazonS3 s3, IOptions<ObjectStorageOptions> options) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        try
        {
            await s3.HeadBucketAsync(new HeadBucketRequest { BucketName = options.Value.Bucket }, cancellationToken)
                .ConfigureAwait(false);
            return HealthCheckResult.Healthy();
        }
        catch (AmazonServiceException exception)
        {
            return HealthCheckResult.Unhealthy("The bucket isn't reachable.", exception);
        }
        catch (HttpRequestException exception)
        {
            return HealthCheckResult.Unhealthy("The object store isn't reachable.", exception);
        }
    }
}
