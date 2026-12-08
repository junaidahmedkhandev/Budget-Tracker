using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Identity;
using Kitaab.IntegrationTests.Api;
using Microsoft.Extensions.Options;
using Microsoft.Extensions.Time.Testing;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// reauthTokens (ADR-0028) without a database: what they carry, their exact 5-minute life, and that neither
/// a reauthToken nor an access token passes for the other. The HTTP side is in AccountSettingsFlowTests.
/// </summary>
public sealed class ReauthTokenTests : IDisposable
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private readonly FakeTimeProvider _time = new(new DateTimeOffset(2026, 12, 7, 10, 0, 0, TimeSpan.Zero));
    private readonly JwtKeyRing _keys;
    private readonly JwtReauthTokens _tokens;

    public ReauthTokenTests()
    {
        var options = new JwtOptions { Issuer = ApiFactory.BaseUrl, Audience = "kitaab-app", ActiveKid = TestSecrets.Kid };
        options.SigningKeys.Add(new JwtSigningKey { Kid = TestSecrets.Kid, PrivateKeyPem = TestSecrets.SigningKeyPem });
        _keys = new JwtKeyRing(Options.Create(options));
        _tokens = new JwtReauthTokens(_keys, _time);
    }

    [Fact]
    public async Task A_token_carries_its_user_session_purpose_and_a_jti_and_lives_exactly_five_minutes()
    {
        var userId = Guid.CreateVersion7();
        var sessionId = Guid.CreateVersion7();
        var issued = _tokens.Issue(userId, sessionId, ReauthPurpose.ChangeEmail, _time.GetUtcNow());

        var grant = await _tokens.ReadAsync(issued.Token, Cancel);
        grant.ShouldNotBeNull();
        (grant.UserId, grant.SessionId, grant.Purpose, grant.ExpiresAt).ShouldBe((userId, sessionId, ReauthPurpose.ChangeEmail, issued.ExpiresAt));
        grant.Jti.ShouldNotBe(Guid.Empty);
        new JsonWebToken(issued.Token).Typ.ShouldBe("reauth+jwt");

        _time.Advance(TimeSpan.FromMinutes(5));
        (await _tokens.ReadAsync(issued.Token, Cancel)).ShouldNotBeNull("valid up to its expiry");
        _time.Advance(TimeSpan.FromSeconds(1));
        (await _tokens.ReadAsync(issued.Token, Cancel)).ShouldBeNull("no skew after it");
    }

    [Fact]
    public async Task An_access_token_isnt_a_reauth_token_and_a_reauth_token_isnt_an_access_token()
    {
        var access = new JwtAccessTokenIssuer(_keys).Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), _time.GetUtcNow()).Token;
        (await _tokens.ReadAsync(access, Cancel)).ShouldBeNull();

        var reauth = _tokens.Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), ReauthPurpose.DeleteAccount, _time.GetUtcNow()).Token;
        var asAccess = await new JsonWebTokenHandler().ValidateTokenAsync(reauth, new TokenValidationParameters
        {
            ValidIssuer = _keys.Issuer,
            ValidAudience = _keys.Audience,
            IssuerSigningKeys = _keys.VerificationKeys,
            CryptoProviderFactory = _keys.CryptoProviderFactory,
            ValidAlgorithms = [JwtKeyRing.Algorithm],
            ValidTypes = [JwtKeyRing.TokenType], // what Authentication requires of access tokens
            LifetimeValidator = (_, _, _, _) => true,
        });
        asAccess.IsValid.ShouldBeFalse();
        asAccess.Exception.ShouldBeOfType<SecurityTokenInvalidTypeException>();
    }

    [Fact]
    public async Task Tampered_malformed_and_oversized_tokens_are_refused()
    {
        var token = _tokens.Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), ReauthPurpose.ChangePassword, _time.GetUtcNow()).Token;
        var parts = token.Split('.');
        var otherPayload = _tokens.Issue(Guid.CreateVersion7(), Guid.CreateVersion7(), ReauthPurpose.DeleteAccount, _time.GetUtcNow()).Token.Split('.')[1];

        (await _tokens.ReadAsync(parts[0] + "." + otherPayload + "." + parts[2], Cancel)).ShouldBeNull();
        (await _tokens.ReadAsync("not-a-token", Cancel)).ShouldBeNull();
        (await _tokens.ReadAsync(string.Empty, Cancel)).ShouldBeNull();
        (await _tokens.ReadAsync(new string('a', 5000), Cancel)).ShouldBeNull();
    }

    public void Dispose() => _keys.Dispose();
}
