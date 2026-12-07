using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Routing;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Who may call every endpoint (PLAN §15.1, CLAUDE.md "authorization tests for every endpoint"). The
/// matrix must list every mapped /v1 endpoint: a new endpoint without a row fails the first test.
/// </summary>
public sealed class AuthorizationMatrixTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    public enum Access
    {
        /// <summary>Anyone; the endpoint never asks for a token.</summary>
        Anonymous,

        /// <summary>A valid access token for an active session.</summary>
        SignedIn,

        /// <summary>Signed in, plus an unused reauthToken for the endpoint's purpose (ADR-0028).</summary>
        SignedInReauth,

        /// <summary>Signed in with a verified address, plus a reauthToken for the endpoint's purpose.</summary>
        SignedInVerifiedReauth,
    }

    /// <summary>Every /v1 endpoint, by method and route template.</summary>
    public static readonly IReadOnlyDictionary<string, Access> Matrix = new Dictionary<string, Access>(StringComparer.Ordinal)
    {
        ["GET /v1/config"] = Access.Anonymous,
        ["POST /v1/auth/register"] = Access.Anonymous,
        ["POST /v1/auth/email/verify"] = Access.Anonymous,
        ["POST /v1/auth/email/resend"] = Access.Anonymous,
        ["POST /v1/auth/login"] = Access.Anonymous,
        ["POST /v1/auth/google"] = Access.Anonymous,
        ["POST /v1/auth/refresh"] = Access.Anonymous,
        ["POST /v1/auth/password/forgot"] = Access.Anonymous,
        ["POST /v1/auth/password/reset"] = Access.Anonymous,
        ["POST /v1/auth/logout"] = Access.SignedIn,
        ["GET /v1/sessions/"] = Access.SignedIn,
        ["DELETE /v1/sessions/{sessionId:guid}"] = Access.SignedIn,
        ["DELETE /v1/sessions/"] = Access.SignedIn,
        ["POST /v1/auth/reauth"] = Access.SignedIn,
        ["GET /v1/me/"] = Access.SignedIn,
        ["PATCH /v1/me/"] = Access.SignedIn,
        ["POST /v1/me/password"] = Access.SignedInVerifiedReauth,
        ["POST /v1/me/google"] = Access.SignedInVerifiedReauth,
        ["DELETE /v1/me/google"] = Access.SignedInReauth,
        ["POST /v1/me/email"] = Access.SignedInVerifiedReauth,
        ["POST /v1/me/email/confirm"] = Access.Anonymous,
        ["POST /v1/me/email/revert"] = Access.Anonymous,
    };

    [Fact]
    public void Every_mapped_endpoint_is_in_the_matrix_with_the_access_it_declares()
    {
        using var factory = new Api.ApiFactory();
        var endpoints = factory.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>()
            .Where(e => e.RoutePattern.RawText!.StartsWith("/v1", StringComparison.Ordinal))
            .SelectMany(e => (e.Metadata.GetMetadata<HttpMethodMetadata>()?.HttpMethods ?? ["ANY"])
                .Select(method => (Key: $"{method} {e.RoutePattern.RawText}", Endpoint: e)))
            .ToList();

        endpoints.Select(e => e.Key).Order(StringComparer.Ordinal).ShouldBe(Matrix.Keys.Order(StringComparer.Ordinal));
        foreach (var (key, endpoint) in endpoints)
        {
            var access = Matrix[key];
            endpoint.Metadata.GetOrderedMetadata<IAuthorizeData>().Any().ShouldBe(access != Access.Anonymous, key);
            (endpoint.Metadata.GetMetadata<Kitaab.Api.Hosting.RequiresVerifiedEmailMetadata>() is not null)
                .ShouldBe(access == Access.SignedInVerifiedReauth, key);
            (endpoint.Metadata.GetMetadata<Kitaab.Api.Hosting.RequiresReauthMetadata>() is not null)
                .ShouldBe(access is Access.SignedInReauth or Access.SignedInVerifiedReauth, key);
        }
    }

    [Fact]
    public void No_endpoint_takes_a_token_in_its_route_or_query()
    {
        using var factory = new Api.ApiFactory();
        var endpoints = factory.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>();
        foreach (var endpoint in endpoints)
        {
            endpoint.RoutePattern.Parameters.Select(p => p.Name)
                .ShouldNotContain(name => name.Contains("token", StringComparison.OrdinalIgnoreCase), endpoint.RoutePattern.RawText);
            var parameters = endpoint.Metadata.OfType<System.Reflection.MethodInfo>().SelectMany(m => m.GetParameters());
            parameters.Where(p => p.ParameterType != typeof(CancellationToken)).Select(p => p.Name!)
                .ShouldNotContain(name => name.Contains("token", StringComparison.OrdinalIgnoreCase), endpoint.RoutePattern.RawText);
        }
    }

    [Fact]
    public async Task Every_signed_in_endpoint_refuses_no_bad_expired_foreign_and_revoked_tokens_with_its_code()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = $"ali.{Guid.CreateVersion7():N}@example.com";
        var userId = await host.CreateVerifiedAccountAsync(mail, email);
        var device = Guid.CreateVersion7();
        var valid = (await host.LoginAsync(device, email)).GetProperty("accessToken").GetString()!;
        var sessionId = new JsonWebToken(valid).GetClaim("sid").Value;

        var unknownKey = Token(ECDsa.Create(ECCurve.NamedCurves.nistP256), "other-key", userId, sessionId, host.Time.GetUtcNow());
        var expired = TokenWithTestKey(userId, sessionId, host.Time.GetUtcNow().AddMinutes(-16));
        var otherIssuer = TokenWithTestKey(userId, sessionId, host.Time.GetUtcNow(), issuer: "https://evil.example");
        var noSession = TokenWithTestKey(userId, Guid.CreateVersion7().ToString("D"), host.Time.GetUtcNow());

        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(device), method, path, null, "auth_token_missing");
            await ExpectAsync(host.App(device), method, path, "not-a-jwt", "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, unknownKey, "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, otherIssuer, "auth_token_invalid");
            await ExpectAsync(host.App(device), method, path, expired, "auth_token_expired");
            await ExpectAsync(host.App(device), method, path, noSession, "auth_token_invalid");
        }

        // Signed out: the token is still unexpired, but its session has ended.
        (await host.Authorized(device, valid).PostAsync("/v1/auth/logout", null, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);
        foreach (var (method, path) in SignedInRequests(Guid.CreateVersion7()))
        {
            await ExpectAsync(host.App(device), method, path, valid, "auth_session_revoked");
        }
    }

    [Fact]
    public async Task Anonymous_endpoints_never_answer_401_without_a_token()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var client = host.App(Guid.CreateVersion7());

        foreach (var path in new[] { "/v1/auth/register", "/v1/auth/email/verify", "/v1/auth/email/resend", "/v1/auth/password/forgot", "/v1/auth/password/reset", "/v1/auth/google", "/v1/me/email/confirm", "/v1/me/email/revert" })
        {
            var response = await client.PostAsJsonAsync(path, new { }, Cancel);
            response.StatusCode.ShouldBe(HttpStatusCode.BadRequest, path);
        }

        (await client.GetAsync("/v1/config?platform=android", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Fact]
    public async Task Another_users_session_is_not_found_rather_than_forbidden()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var ali = $"ali.{Guid.CreateVersion7():N}@example.com";
        var sara = $"sara.{Guid.CreateVersion7():N}@example.com";
        await host.CreateVerifiedAccountAsync(mail, ali);
        await host.CreateVerifiedAccountAsync(mail, sara);
        var aliDevice = Guid.CreateVersion7();
        var saraDevice = Guid.CreateVersion7();
        var aliToken = (await host.LoginAsync(aliDevice, ali)).GetProperty("accessToken").GetString()!;
        var saraToken = (await host.LoginAsync(saraDevice, sara)).GetProperty("accessToken").GetString()!;
        var saraSession = new JsonWebToken(saraToken).GetClaim("sid").Value;

        var response = await host.Authorized(aliDevice, aliToken).DeleteAsync($"/v1/sessions/{saraSession}", Cancel);

        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.NotFound, "not_found");
    }

    private static IEnumerable<(HttpMethod Method, string Path)> SignedInRequests(Guid someSession) =>
    [
        (HttpMethod.Post, "/v1/auth/logout"),
        (HttpMethod.Get, "/v1/sessions"),
        (HttpMethod.Delete, $"/v1/sessions/{someSession}"),
        (HttpMethod.Delete, "/v1/sessions"),
        (HttpMethod.Post, "/v1/auth/reauth"),
        (HttpMethod.Get, "/v1/me"),
        (HttpMethod.Patch, "/v1/me"),
        (HttpMethod.Post, "/v1/me/password"),
        (HttpMethod.Post, "/v1/me/google"),
        (HttpMethod.Delete, "/v1/me/google"),
        (HttpMethod.Post, "/v1/me/email"),
    ];

    private static async Task ExpectAsync(HttpClient client, HttpMethod method, string path, string? token, string code)
    {
        using var request = new HttpRequestMessage(method, path);
        if (token is not null)
        {
            request.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", token);
        }

        var response = await client.SendAsync(request, Cancel);
        response.Headers.WwwAuthenticate.ToString().ShouldStartWith("Bearer", customMessage: $"{method} {path}");
        await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.Unauthorized, code);
    }

    private static string TokenWithTestKey(Guid userId, string sessionId, DateTimeOffset issuedAt, string issuer = Api.ApiFactory.BaseUrl)
    {
        var key = ECDsa.Create();
        key.ImportFromPem(Api.TestSecrets.SigningKeyPem);
        return Token(key, Api.TestSecrets.Kid, userId, sessionId, issuedAt, issuer);
    }

    private static string Token(ECDsa key, string kid, Guid userId, string sessionId, DateTimeOffset issuedAt, string issuer = Api.ApiFactory.BaseUrl) =>
        new JsonWebTokenHandler { SetDefaultTimesOnTokenCreation = false }.CreateToken(new SecurityTokenDescriptor
        {
            Issuer = issuer,
            Audience = "kitaab-app",
            IssuedAt = issuedAt.UtcDateTime,
            NotBefore = issuedAt.UtcDateTime,
            Expires = issuedAt.AddMinutes(15).UtcDateTime,
            TokenType = "at+jwt",
            SigningCredentials = new SigningCredentials(new ECDsaSecurityKey(key) { KeyId = kid }, SecurityAlgorithms.EcdsaSha256),
            Claims = new Dictionary<string, object>
            {
                [JwtRegisteredClaimNames.Sub] = userId.ToString("D"),
                ["sid"] = sessionId,
                [JwtRegisteredClaimNames.Jti] = Guid.CreateVersion7().ToString("D"),
            },
        });
}
