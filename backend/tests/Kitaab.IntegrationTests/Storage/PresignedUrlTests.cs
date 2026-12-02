using System.Net;
using System.Net.Http.Headers;
using Amazon.S3;
using Amazon.S3.Model;
using Kitaab.Infrastructure.Storage;
using Kitaab.IntegrationTests.TestServices;

namespace Kitaab.IntegrationTests.Storage;

/// <summary>
/// SigV4 presigned PUT and GET on the local store behave like DigitalOcean Spaces (ADR-0018, PLAN §21.2):
/// the signed content type is enforced, expired and tampered URLs are refused, and an upload never
/// creates a bucket. Attachments (Phase 4) depend on all of this.
/// </summary>
public sealed class PresignedUrlTests(ObjectStorageServer storage)
{
    private const string Jpeg = "image/jpeg";
    private static readonly byte[] Photo = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01];
    private static readonly HttpClient Http = new();

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_presigned_put_then_a_presigned_get_round_trips_the_file()
    {
        var options = await storage.GetOptionsAsync(Cancel);
        using var s3 = ObjectStorageClient.Create(options);
        var key = NewKey();

        using var put = await PutAsync(await PresignAsync(s3, options.Bucket, key, HttpVerb.PUT, Jpeg, TimeSpan.FromMinutes(5)), Jpeg);
        put.StatusCode.ShouldBe(HttpStatusCode.OK);

        using var get = await Http.GetAsync(await PresignAsync(s3, options.Bucket, key, HttpVerb.GET, null, TimeSpan.FromMinutes(5)), Cancel);
        get.StatusCode.ShouldBe(HttpStatusCode.OK);
        get.Content.Headers.ContentType.ShouldNotBeNull().MediaType.ShouldBe(Jpeg);
        (await get.Content.ReadAsByteArrayAsync(Cancel)).ShouldBe(Photo);
    }

    [Fact]
    public async Task A_presigned_put_with_another_content_type_is_refused()
    {
        var options = await storage.GetOptionsAsync(Cancel);
        using var s3 = ObjectStorageClient.Create(options);

        using var put = await PutAsync(await PresignAsync(s3, options.Bucket, NewKey(), HttpVerb.PUT, Jpeg, TimeSpan.FromMinutes(5)), "text/html");

        put.StatusCode.ShouldBe(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task An_expired_presigned_url_is_refused()
    {
        var options = await storage.GetOptionsAsync(Cancel);
        using var s3 = ObjectStorageClient.Create(options);
        var key = NewKey();
        using var put = await PutAsync(await PresignAsync(s3, options.Bucket, key, HttpVerb.PUT, Jpeg, TimeSpan.FromMinutes(5)), Jpeg);
        put.StatusCode.ShouldBe(HttpStatusCode.OK);
        var shortLived = await PresignAsync(s3, options.Bucket, key, HttpVerb.GET, null, TimeSpan.FromSeconds(2));

        await Task.Delay(TimeSpan.FromSeconds(5), Cancel);
        using var get = await Http.GetAsync(shortLived, Cancel);

        get.StatusCode.ShouldBe(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task A_presigned_url_with_a_tampered_signature_is_refused()
    {
        var options = await storage.GetOptionsAsync(Cancel);
        using var s3 = ObjectStorageClient.Create(options);
        var url = (await PresignAsync(s3, options.Bucket, NewKey(), HttpVerb.PUT, Jpeg, TimeSpan.FromMinutes(5))).ToString();
        const string SignatureParameter = "X-Amz-Signature=";
        var at = url.IndexOf(SignatureParameter, StringComparison.Ordinal);
        at.ShouldBeGreaterThan(0);
        at += SignatureParameter.Length;

        var tampered = url[..at] + (url[at] == '0' ? '1' : '0') + url[(at + 1)..];
        using var put = await PutAsync(new Uri(tampered), Jpeg);

        put.StatusCode.ShouldBe(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task An_upload_to_a_missing_bucket_fails_instead_of_creating_it()
    {
        var options = await storage.GetOptionsAsync(Cancel);
        using var s3 = ObjectStorageClient.Create(options);

        using var put = await PutAsync(await PresignAsync(s3, "kitaab-no-such-bucket", NewKey(), HttpVerb.PUT, Jpeg, TimeSpan.FromMinutes(5)), Jpeg);

        put.StatusCode.ShouldBe(HttpStatusCode.NotFound);
        (await put.Content.ReadAsStringAsync(Cancel)).ShouldContain("NoSuchBucket");
    }

    private static string NewKey() => $"tests/{Guid.CreateVersion7():N}.jpg";

    private static async Task<Uri> PresignAsync(AmazonS3Client s3, string bucket, string key, HttpVerb verb, string? contentType, TimeSpan validFor)
    {
        var request = new GetPreSignedUrlRequest
        {
            BucketName = bucket,
            Key = key,
            Verb = verb,
            Expires = TimeProvider.System.GetUtcNow().UtcDateTime.Add(validFor),
            // The SDK defaults to https; the local store is plain http.
            Protocol = Protocol.HTTP,
        };
        if (contentType is not null)
        {
            // Signed, so the upload must send exactly this Content-Type (as with Spaces).
            request.ContentType = contentType;
        }

        return new Uri(await s3.GetPreSignedURLAsync(request));
    }

    private static async Task<HttpResponseMessage> PutAsync(Uri url, string contentType)
    {
        using var content = new ByteArrayContent(Photo);
        content.Headers.ContentType = new MediaTypeHeaderValue(contentType);
        return await Http.PutAsync(url, content, Cancel);
    }
}
