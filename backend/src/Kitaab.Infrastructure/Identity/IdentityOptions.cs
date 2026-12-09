using System.ComponentModel.DataAnnotations;

namespace Kitaab.Infrastructure.Identity;

/// <summary>Settings section "Identity". <see cref="EmailHashKey"/> is a secret.</summary>
public sealed class IdentitySecurityOptions
{
    public const string Section = "Identity";

    /// <summary>
    /// Base64 of at least 32 random bytes: the HMAC key for the login-throttle and per-email rate-limit
    /// keys (PLAN §10.2). Changing it only resets those counters. Dev: <c>admin generate-email-hash-key</c>.
    /// </summary>
    [Required]
    public string EmailHashKey { get; set; } = string.Empty;

    /// <summary>Password hashes and checks that may run at once (PLAN §10.2 CPU limit). 0 means the processor count.</summary>
    [Range(0, 64)]
    public int MaxConcurrentHashes { get; set; }

    /// <summary>How long a request waits for a hashing slot before a 429.</summary>
    [Range(typeof(TimeSpan), "00:00:00.100", "00:00:30")]
    public TimeSpan HashQueueTimeout { get; set; } = TimeSpan.FromSeconds(2);

    /// <summary>Account-email requests per normalized address per hour (PLAN §10.4).</summary>
    [Range(1, 100)]
    public int AccountEmailsPerAddressPerHour { get; set; } = 3;

    /// <summary>
    /// Register's emails per normalized address per hour (PLAN §10.4; owner, 2B2): its own budget, shared with no
    /// other endpoint, and silent (past it register sends nothing and still answers 202).
    /// </summary>
    [Range(1, 100)]
    public int RegisterEmailsPerAddressPerHour { get; set; } = 3;

    public bool HasValidEmailHashKey()
    {
        try
        {
            return Convert.FromBase64String(EmailHashKey).Length >= 32;
        }
        catch (FormatException)
        {
            return false;
        }
    }
}

/// <summary>Settings section "Hibp": the Have I Been Pwned range API (PLAN §10.2).</summary>
public sealed class HibpOptions
{
    public const string Section = "Hibp";

    [Required]
    [Url]
    public string BaseUrl { get; set; } = "https://api.pwnedpasswords.com/";

    /// <summary>Off only for local work without internet; the check then always passes (logged at start).</summary>
    public bool Enabled { get; set; } = true;
}

/// <summary>Settings section "Jwt" (PLAN §10.2). The private keys are secrets.</summary>
public sealed class JwtOptions
{
    public const string Section = "Jwt";

    [Required]
    public string Issuer { get; set; } = string.Empty;

    [Required]
    public string Audience { get; set; } = string.Empty;

    /// <summary>The key that signs new tokens; it must be one of <see cref="SigningKeys"/>.</summary>
    [Required]
    public string ActiveKid { get; set; } = string.Empty;

    /// <summary>Every key that may have signed a live token. Dev: <c>admin generate-signing-key</c>.</summary>
    public IList<JwtSigningKey> SigningKeys { get; } = [];
}

public sealed class JwtSigningKey
{
    [Required]
    public string Kid { get; set; } = string.Empty;

    /// <summary>A P-256 private key, PEM (PKCS#8 or SEC1).</summary>
    [Required]
    public string PrivateKeyPem { get; set; } = string.Empty;
}

/// <summary>Settings section "DataProtection" (PLAN §10.2). The certificate and its password are secrets.</summary>
public sealed class DataProtectionSettings
{
    public const string Section = "DataProtection";

    /// <summary>Base64 PFX whose key encrypts the Data Protection keys at rest. Dev: <c>admin generate-dp-certificate</c>.</summary>
    public string? CertificatePfx { get; set; }

    public string? CertificatePassword { get; set; }

    /// <summary>Earlier certificates, kept so keys they encrypted can still be read after a rotation.</summary>
    public IList<PreviousCertificate> PreviousCertificates { get; } = [];
}

public sealed class PreviousCertificate
{
    [Required]
    public string Pfx { get; set; } = string.Empty;

    public string? Password { get; set; }
}
