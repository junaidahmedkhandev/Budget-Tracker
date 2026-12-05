using System.Net;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace Kitaab.IntegrationTests.Api;

/// <summary>The HTTP pipeline (PLAN §3.3, §10.1): health, correlation IDs, security headers, ProblemDetails.</summary>
public sealed class PipelineTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    [Fact]
    public async Task Liveness_is_healthy_and_not_cached()
    {
        var response = await _client.GetAsync(new Uri("/health/live", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
        var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
        body.ShouldBe("""{"status":"Healthy"}""");
        response.Headers.CacheControl!.NoStore.ShouldBeTrue();
    }

    [Fact]
    public void Json_rejects_unknown_fields_and_numbers_written_as_strings()
    {
        var options = factory.Services
            .GetRequiredService<IOptions<Microsoft.AspNetCore.Http.Json.JsonOptions>>().Value.SerializerOptions;

        options.UnmappedMemberHandling.ShouldBe(JsonUnmappedMemberHandling.Disallow);
        options.NumberHandling.ShouldBe(JsonNumberHandling.Strict);
        Should.Throw<JsonException>(() => JsonSerializer.Deserialize<AmountProbe>("""{"amountMinor":"12345"}""", options));
        JsonSerializer.Deserialize<AmountProbe>("""{"amountMinor":12345}""", options)!.AmountMinor.ShouldBe(12345);
    }

    [Fact]
    public async Task Every_response_has_the_security_headers()
    {
        var response = await _client.GetAsync(new Uri("/health/live", UriKind.Relative), TestContext.Current.CancellationToken);

        response.Headers.GetValues("X-Content-Type-Options").ShouldBe(["nosniff"]);
        response.Headers.GetValues("X-Frame-Options").ShouldBe(["DENY"]);
        response.Headers.GetValues("Referrer-Policy").ShouldBe(["no-referrer"]);
        response.Headers.GetValues("Content-Security-Policy").ShouldBe(["default-src 'none'; frame-ancestors 'none'"]);
        response.Headers.Contains("Server").ShouldBeFalse();
    }

    [Fact]
    public async Task A_well_formed_correlation_id_is_echoed()
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/health/live");
        request.Headers.Add("X-Correlation-Id", "app-1234.abc_DEF");

        var response = await _client.SendAsync(request, TestContext.Current.CancellationToken);

        response.Headers.GetValues("X-Correlation-Id").ShouldBe(["app-1234.abc_DEF"]);
    }

    [Theory]
    [InlineData("has spaces")]
    [InlineData("<script>")]
    [InlineData("0123456789012345678901234567890123456789012345678901234567890123456789")]
    public async Task A_malformed_correlation_id_is_replaced(string incoming)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/health/live");
        request.Headers.TryAddWithoutValidation("X-Correlation-Id", incoming);

        var response = await _client.SendAsync(request, TestContext.Current.CancellationToken);

        var echoed = response.Headers.GetValues("X-Correlation-Id").Single();
        echoed.ShouldNotBe(incoming);
        echoed.Length.ShouldBe(32);
    }

    [Fact]
    public async Task An_unknown_route_is_a_not_found_problem()
    {
        var response = await _client.GetAsync(new Uri("/v1/nothing-here", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.NotFound);
        response.Content.Headers.ContentType!.MediaType.ShouldBe("application/problem+json");

        using var problem = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        var root = problem.RootElement;
        root.GetProperty("status").GetInt32().ShouldBe(404);
        root.GetProperty("code").GetString().ShouldBe("not_found");
        root.GetProperty("type").GetString().ShouldBe($"{ApiFactory.BaseUrl}/problems/not_found");
        root.GetProperty("instance").GetString().ShouldBe("/v1/nothing-here");
        root.GetProperty("correlationId").GetString().ShouldBe(response.Headers.GetValues("X-Correlation-Id").Single());
        root.TryGetProperty("traceId", out _).ShouldBeFalse();
    }

    [Fact]
    public async Task The_openapi_document_is_served_in_development()
    {
        var response = await _client.GetAsync(new Uri("/openapi/v1.json", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        document.RootElement.GetProperty("openapi").GetString()!.ShouldStartWith("3.1");
    }

    private sealed record AmountProbe(long AmountMinor);
}
