using Kitaab.Infrastructure.Identity;
using Kitaab.IntegrationTests.Api;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// A key ring rebuilt from the same key must never reuse a provider that wraps the old ring's disposed
/// ECDsa (CI on PR #8: Microsoft.IdentityModel's default CryptoProviderFactory caches signature providers
/// process-wide by key, so the second host signed with a disposed key). No Docker needed.
/// </summary>
public sealed class JwtKeyRingTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

    private static JwtKeyRing Ring()
    {
        var options = new JwtOptions { Issuer = "https://api.example.test", Audience = "kitaab-app", ActiveKid = TestSecrets.Kid };
        options.SigningKeys.Add(new JwtSigningKey { Kid = TestSecrets.Kid, PrivateKeyPem = TestSecrets.SigningKeyPem });
        return new JwtKeyRing(Options.Create(options));
    }

    private static async Task<TokenValidationResult> ValidateAsync(JwtKeyRing ring, string token) =>
        await new JsonWebTokenHandler().ValidateTokenAsync(token, new TokenValidationParameters
        {
            ValidIssuer = ring.Issuer,
            ValidAudience = ring.Audience,
            IssuerSigningKeys = ring.VerificationKeys,
            ValidAlgorithms = [JwtKeyRing.Algorithm],
            ValidTypes = [JwtKeyRing.TokenType],
            CryptoProviderFactory = ring.CryptoProviderFactory,
            LifetimeValidator = (_, _, _, _) => true,
        });

    [Fact]
    public async Task A_second_key_ring_from_the_same_key_signs_and_validates_after_the_first_is_disposed()
    {
        var first = Ring();
        var token = new JwtAccessTokenIssuer(first).Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), Now).Token;
        (await ValidateAsync(first, token)).IsValid.ShouldBeTrue();
        first.Dispose();

        using var second = Ring();
        var next = new JwtAccessTokenIssuer(second).Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), Now).Token;

        var result = await ValidateAsync(second, next);
        result.IsValid.ShouldBeTrue(result.Exception?.GetType().Name);
        (await ValidateAsync(second, token)).IsValid.ShouldBeTrue("the old token, same key, validates with the new ring");
    }

    [Fact]
    public void The_key_ring_owns_its_crypto_provider_factory_and_caches_nothing()
    {
        using var ring = Ring();

        ring.CryptoProviderFactory.ShouldNotBeSameAs(CryptoProviderFactory.Default);
        ring.CryptoProviderFactory.CacheSignatureProviders.ShouldBeFalse();
        ring.Signing.CryptoProviderFactory.ShouldBeSameAs(ring.CryptoProviderFactory);
        ring.VerificationKeys.ShouldAllBe(key => key.CryptoProviderFactory == ring.CryptoProviderFactory);
    }
}
