using System.Buffers.Binary;
using System.Buffers.Text;
using System.Security.Cryptography;
using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Kitaab.Infrastructure.Identity;

/// <summary>
/// The ES256 keys from configuration (PLAN §10.2): the active one signs; all of them verify, so a key can
/// be rotated without signing anyone out. Built once at startup; a bad key stops the process.
/// </summary>
public sealed class JwtKeyRing : IDisposable
{
    public const string Algorithm = SecurityAlgorithms.EcdsaSha256;
    public const string TokenType = "at+jwt";

    private readonly List<ECDsa> _keys = [];

    /// <summary>
    /// The factory every key of this ring signs and validates through, with signature providers not
    /// cached. Microsoft.IdentityModel's default factory caches providers process-wide by key, so a ring
    /// rebuilt from the same key (a second host in one process, as in tests) would get a cached provider
    /// wrapping this ring's ECDsa after it was disposed (CI on PR #8). Owning the factory keeps every
    /// provider tied to a live key; creating one per token costs little next to the ECDSA operation.
    /// </summary>
    public CryptoProviderFactory CryptoProviderFactory { get; } = new() { CacheSignatureProviders = false };

    public JwtKeyRing(IOptions<JwtOptions> options)
    {
        ArgumentNullException.ThrowIfNull(options);
        var settings = options.Value;
        Issuer = settings.Issuer;
        Audience = settings.Audience;

        var verification = new List<SecurityKey>();
        foreach (var configured in settings.SigningKeys)
        {
            var ecdsa = ECDsa.Create();
            _keys.Add(ecdsa);
            ecdsa.ImportFromPem(configured.PrivateKeyPem);
            if (ecdsa.KeySize != 256)
            {
                throw new InvalidOperationException($"Jwt signing key '{configured.Kid}' isn't a P-256 key.");
            }

            var key = new ECDsaSecurityKey(ecdsa) { KeyId = configured.Kid, CryptoProviderFactory = CryptoProviderFactory };
            verification.Add(key);
            if (configured.Kid == settings.ActiveKid)
            {
                Signing = new SigningCredentials(key, Algorithm) { CryptoProviderFactory = CryptoProviderFactory };
            }
        }

        VerificationKeys = verification;
        if (Signing is null)
        {
            throw new InvalidOperationException("Jwt:ActiveKid must name one of Jwt:SigningKeys.");
        }
    }

    public string Issuer { get; }

    public string Audience { get; }

    public SigningCredentials Signing { get; }

    public IReadOnlyList<SecurityKey> VerificationKeys { get; }

    public void Dispose()
    {
        foreach (var key in _keys)
        {
            key.Dispose();
        }
    }

    /// <summary>Settings checks that run before anything is built (ValidateOnStart).</summary>
    public static bool IsValid(JwtOptions options)
    {
        ArgumentNullException.ThrowIfNull(options);
        var kids = options.SigningKeys.Select(k => k.Kid).ToList();
        return kids.Count > 0
               && kids.Distinct(StringComparer.Ordinal).Count() == kids.Count
               && kids.Contains(options.ActiveKid)
               && options.SigningKeys.All(k => !string.IsNullOrWhiteSpace(k.Kid) && k.PrivateKeyPem.Contains("PRIVATE KEY", StringComparison.Ordinal));
    }
}

/// <summary>Issues the 15-minute access token: sub, sid, jti, iss, aud, iat, nbf, exp and nothing else (PLAN §10.2).</summary>
internal sealed class JwtAccessTokenIssuer(JwtKeyRing keys) : IAccessTokenIssuer
{
    private readonly JsonWebTokenHandler _handler = new() { SetDefaultTimesOnTokenCreation = false };

    public IssuedToken Issue(Guid userId, Guid sessionId, DateTimeOffset now)
    {
        var expiresAt = now + Sessions.AccessTokenLifetime;
        var token = _handler.CreateToken(new SecurityTokenDescriptor
        {
            Issuer = keys.Issuer,
            Audience = keys.Audience,
            IssuedAt = now.UtcDateTime,
            NotBefore = now.UtcDateTime,
            Expires = expiresAt.UtcDateTime,
            TokenType = JwtKeyRing.TokenType,
            SigningCredentials = keys.Signing,
            Claims = new Dictionary<string, object>(StringComparer.Ordinal)
            {
                [JwtRegisteredClaimNames.Sub] = userId.ToString("D"),
                ["sid"] = sessionId.ToString("D"),
                [JwtRegisteredClaimNames.Jti] = Guid.CreateVersion7(now).ToString("D"),
            },
        });
        return new IssuedToken(token, expiresAt);
    }
}

/// <summary>
/// reauthTokens (ADR-0028): ES256 from the same key ring as access tokens, but <c>typ: reauth+jwt</c> with a
/// <c>purpose</c>, so neither is ever accepted as the other (access tokens require <c>at+jwt</c>; this reader
/// requires <c>reauth+jwt</c> and a purpose). Claims: iss, aud, sub, sid, purpose, jti, iat, nbf, exp (+5 min).
/// Read with no skew: the same server issued it on the same clock.
/// </summary>
internal sealed class JwtReauthTokens(JwtKeyRing keys, TimeProvider time) : IReauthTokens
{
    public const string TokenType = "reauth+jwt";
    public const string PurposeClaim = "purpose";

    private readonly JsonWebTokenHandler _handler = new() { SetDefaultTimesOnTokenCreation = false };

    public IssuedToken Issue(Guid userId, Guid sessionId, ReauthPurpose purpose, DateTimeOffset now)
    {
        var expiresAt = now + Reauth.TokenLifetime;
        var token = _handler.CreateToken(new SecurityTokenDescriptor
        {
            Issuer = keys.Issuer,
            Audience = keys.Audience,
            IssuedAt = now.UtcDateTime,
            NotBefore = now.UtcDateTime,
            Expires = expiresAt.UtcDateTime,
            TokenType = TokenType,
            SigningCredentials = keys.Signing,
            Claims = new Dictionary<string, object>(StringComparer.Ordinal)
            {
                [JwtRegisteredClaimNames.Sub] = userId.ToString("D"),
                ["sid"] = sessionId.ToString("D"),
                [PurposeClaim] = Reauth.ToStored(purpose),
                [JwtRegisteredClaimNames.Jti] = Guid.CreateVersion7(now).ToString("D"),
            },
        });
        return new IssuedToken(token, expiresAt);
    }

    public async Task<ReauthGrant?> ReadAsync(string token, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(token);
        if (token.Length is 0 or > 4096)
        {
            return null;
        }

        var result = await _handler.ValidateTokenAsync(token, new TokenValidationParameters
        {
            ValidIssuer = keys.Issuer,
            ValidAudience = keys.Audience,
            IssuerSigningKeys = keys.VerificationKeys,
            CryptoProviderFactory = keys.CryptoProviderFactory,
            ValidAlgorithms = [JwtKeyRing.Algorithm],
            ValidTypes = [TokenType],
            RequireSignedTokens = true,
            RequireExpirationTime = true,
            ClockSkew = TimeSpan.Zero,
            LifetimeValidator = (notBefore, expires, _, _) => IsWithinLifetime(notBefore, expires, time.GetUtcNow()),
        }).ConfigureAwait(false);
        if (!result.IsValid || result.SecurityToken is not JsonWebToken jwt)
        {
            return null;
        }

        return Guid.TryParse(jwt.Subject, out var userId)
               && jwt.TryGetPayloadValue<string>("sid", out var sid) && Guid.TryParse(sid, out var sessionId)
               && jwt.TryGetPayloadValue<string>(PurposeClaim, out var purposeText) && Reauth.TryParse(purposeText, out var purpose)
               && Guid.TryParse(jwt.Id, out var jti)
            ? new ReauthGrant(userId, sessionId, purpose, jti, new DateTimeOffset(jwt.ValidTo, TimeSpan.Zero))
            : null;
    }

    private static bool IsWithinLifetime(DateTime? notBefore, DateTime? expires, DateTimeOffset now) =>
        expires is { } exp && now <= new DateTimeOffset(exp, TimeSpan.Zero)
        && (notBefore is not { } nbf || now >= new DateTimeOffset(nbf, TimeSpan.Zero));
}

/// <summary>The refresh grace copy (ADR-0012), Data-Protected under its own purpose.</summary>
internal sealed class RefreshSuccessorProtector(IDataProtectionProvider provider) : IRefreshSuccessorProtector
{
    private readonly IDataProtector _protector = provider.CreateProtector("Kitaab.Identity.RefreshGrace.v1");

    public string Protect(string refreshToken) => _protector.Protect(refreshToken);

    public string? Unprotect(string protectedToken)
    {
        try
        {
            return _protector.Unprotect(protectedToken);
        }
        catch (CryptographicException)
        {
            return null;
        }
    }
}

/// <summary>
/// Email-link tokens (PLAN §10.2): user ID, expiry and binding, encrypted and authenticated by Data
/// Protection with one purpose per kind, base64url for the URL fragment. Nothing is stored.
/// </summary>
internal sealed class EmailLinkTokens(IDataProtectionProvider provider) : IEmailLinkTokens
{
    private const int BindingLength = 32;
    private const int PayloadLength = 16 + 8 + BindingLength;

    public string Create(EmailLinkKind kind, Guid userId, byte[] binding, DateTimeOffset expiresAt)
    {
        ArgumentNullException.ThrowIfNull(binding);
        if (binding.Length != BindingLength)
        {
            throw new ArgumentException("The binding must be a SHA-256.", nameof(binding));
        }

        var payload = new byte[PayloadLength];
        userId.TryWriteBytes(payload.AsSpan(0, 16), bigEndian: true, out _);
        BinaryPrimitives.WriteInt64BigEndian(payload.AsSpan(16, 8), expiresAt.ToUnixTimeMilliseconds());
        binding.CopyTo(payload, 24);
        return Base64Url.EncodeToString(Protector(kind).Protect(payload));
    }

    public EmailLinkPayload? Read(EmailLinkKind kind, string token)
    {
        ArgumentNullException.ThrowIfNull(token);
        byte[] payload;
        try
        {
            payload = Protector(kind).Unprotect(Base64Url.DecodeFromChars(token));
        }
        catch (Exception exception) when (exception is CryptographicException or FormatException)
        {
            return null;
        }

        if (payload.Length != PayloadLength)
        {
            return null;
        }

        return new EmailLinkPayload(
            new Guid(payload.AsSpan(0, 16), bigEndian: true),
            payload[24..],
            DateTimeOffset.FromUnixTimeMilliseconds(BinaryPrimitives.ReadInt64BigEndian(payload.AsSpan(16, 8))));
    }

    private IDataProtector Protector(EmailLinkKind kind) => provider.CreateProtector("Kitaab.Identity.EmailLink." + kind + ".v1");
}
