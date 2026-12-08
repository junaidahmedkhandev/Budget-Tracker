using System.Buffers.Text;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// A stand-in for Google's OpenID provider, so tests never call Google (2B plan): it serves the discovery
/// document and a key set of its own RSA keys, and mints ID tokens with any claim or header changed. It can
/// rotate its keys, go down, and counts what it served.
/// </summary>
public sealed class TestGoogleIssuer : HttpMessageHandler
{
    public const string WebClientId = "123-web.apps.googleusercontent.com";
    public const string AndroidClientId = "123-android.apps.googleusercontent.com";
    public const string MetadataAddress = "https://accounts.google.test/.well-known/openid-configuration";
    public const string JwksAddress = "https://accounts.google.test/oauth2/v3/certs";
    public const string Issuer = "https://accounts.google.com";

    private readonly List<(string Kid, RSA Key)> _published = [];
    private int _nextKid;

    public TestGoogleIssuer() => Rotate();

    /// <summary>The key new tokens are signed with (the newest published one).</summary>
    public string CurrentKid => _published[^1].Kid;

    public bool Down { get; set; }

    /// <summary>How many times the key set was served (each fetch reads the discovery document, then the key set).</summary>
    public int KeySetFetches { get; private set; }

    /// <summary>Publishes a new key and stops publishing the old ones (Google's rotation, compressed).</summary>
    public void Rotate()
    {
        var key = RSA.Create(2048);
        _published.Clear();
        _published.Add(($"test-kid-{++_nextKid}", key));
    }

    /// <summary>An RSA key nobody publishes, with its own kid.</summary>
    public static (string Kid, RSA Key) Stranger() => ("stranger-kid", RSA.Create(2048));

    /// <summary>The claims of a valid token at <paramref name="now"/>; tests change or remove (null) any of them.</summary>
    public static JsonObject Claims(DateTimeOffset now, string sub = "109876543210", string email = "ali@example.com") => new()
    {
        ["iss"] = Issuer,
        ["aud"] = WebClientId,
        ["azp"] = AndroidClientId,
        ["sub"] = sub,
        ["email"] = email,
        ["email_verified"] = true,
        ["iat"] = now.ToUnixTimeSeconds(),
        ["exp"] = now.AddHours(1).ToUnixTimeSeconds(),
    };

    /// <summary>An RS256 token signed with the current key (or <paramref name="signer"/>), with the given claims.</summary>
    public string Mint(JsonObject claims, (string Kid, RSA Key)? signer = null, string alg = "RS256")
    {
        var (kid, key) = signer ?? _published[^1];
        var header = new JsonObject { ["alg"] = alg, ["kid"] = kid, ["typ"] = "JWT" };
        var signingInput = Encode(header) + "." + Encode(claims);
        var name = alg switch
        {
            "RS384" => HashAlgorithmName.SHA384,
            "RS512" => HashAlgorithmName.SHA512,
            _ => HashAlgorithmName.SHA256,
        };
        var signature = key.SignData(Encoding.ASCII.GetBytes(signingInput), name, RSASignaturePadding.Pkcs1);
        return signingInput + "." + Base64Url.EncodeToString(signature);
    }

    /// <summary>An unsigned token (<c>alg: none</c>) naming the current key.</summary>
    public string MintUnsigned(JsonObject claims) =>
        Encode(new JsonObject { ["alg"] = "none", ["kid"] = CurrentKid, ["typ"] = "JWT" }) + "." + Encode(claims) + ".";

    /// <summary>
    /// The classic algorithm-confusion token: HS256, "signed" with the published public key (its JWK text)
    /// as the HMAC secret, naming the real kid.
    /// </summary>
    public string MintHs256WithThePublicKey(JsonObject claims)
    {
        var signingInput = Encode(new JsonObject { ["alg"] = "HS256", ["kid"] = CurrentKid, ["typ"] = "JWT" }) + "." + Encode(claims);
        var secret = Encoding.UTF8.GetBytes(Jwk(_published[^1]).ToJsonString());
        return signingInput + "." + Base64Url.EncodeToString(HMACSHA256.HashData(secret, Encoding.ASCII.GetBytes(signingInput)));
    }

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (Down)
        {
            throw new HttpRequestException("Google is down (test).");
        }

        var url = request.RequestUri!.ToString();
        string body;
        if (url == MetadataAddress)
        {
            body = new JsonObject
            {
                ["issuer"] = Issuer,
                ["jwks_uri"] = JwksAddress,
                ["id_token_signing_alg_values_supported"] = new JsonArray("RS256"),
            }.ToJsonString();
        }
        else if (url == JwksAddress)
        {
            KeySetFetches++;
            body = new JsonObject { ["keys"] = new JsonArray([.. _published.Select(k => (JsonNode)Jwk(k))]) }.ToJsonString();
        }
        else
        {
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.NotFound));
        }

        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(body, Encoding.UTF8, "application/json") });
    }

    private static JsonObject Jwk((string Kid, RSA Key) published)
    {
        var parameters = published.Key.ExportParameters(includePrivateParameters: false);
        return new JsonObject
        {
            ["kty"] = "RSA",
            ["use"] = "sig",
            ["alg"] = "RS256",
            ["kid"] = published.Kid,
            ["n"] = Base64Url.EncodeToString(parameters.Modulus),
            ["e"] = Base64Url.EncodeToString(parameters.Exponent),
        };
    }

    private static string Encode(JsonNode node) => Base64Url.EncodeToString(Encoding.UTF8.GetBytes(node.ToJsonString(JsonOptions)));

    // The keys aren't disposed with the handler: IHttpClientFactory may dispose a primary handler while a
    // test still mints tokens with it. They're released with the process.
    private static readonly JsonSerializerOptions JsonOptions = new();
}

/// <summary>An <see cref="IHttpClientFactory"/> whose clients all go to one handler.</summary>
public sealed class HandlerHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
{
    public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
}
