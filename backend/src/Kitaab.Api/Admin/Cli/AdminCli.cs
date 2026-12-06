using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Extensions.Configuration.UserSecrets;

namespace Kitaab.Api.Admin.Cli;

/// <summary>
/// Development secrets (PLAN §10.2, owner's 2A review item 7): each verb writes straight into this API's
/// user secrets and prints only a key ID or a certificate thumbprint. A secret is never printed, so it
/// never reaches a terminal log or a chat. Staging and production keys live in App Platform's encrypted
/// variables (Phase 4).
/// <code>
/// dotnet run --project src/Kitaab.Api -- admin generate-signing-key [--kid &lt;id&gt;] [--activate]
/// dotnet run --project src/Kitaab.Api -- admin generate-dp-certificate
/// dotnet run --project src/Kitaab.Api -- admin generate-email-hash-key [--force]
/// </code>
/// </summary>
public static class AdminCli
{
    /// <summary>The API project's UserSecretsId.</summary>
    public const string UserSecretsId = "kitaab-api-dev";

    private static readonly JsonSerializerOptions Indented = new() { WriteIndented = true };

    /// <summary>Runs a verb; returns the process exit code.</summary>
    public static int Run(IReadOnlyList<string> args, TextWriter output, TimeProvider time, string? secretsPath = null)
    {
        ArgumentNullException.ThrowIfNull(args);
        ArgumentNullException.ThrowIfNull(output);
        ArgumentNullException.ThrowIfNull(time);
        var path = secretsPath ?? PathHelper.GetSecretsPathFromSecretsId(UserSecretsId);

        switch (args.Count > 0 ? args[0] : string.Empty)
        {
            case "generate-signing-key":
                return GenerateSigningKey(args, output, time, path);
            case "generate-dp-certificate":
                return GenerateDataProtectionCertificate(output, time, path);
            case "generate-email-hash-key":
                return GenerateEmailHashKey(args, output, path);
            default:
                output.WriteLine("Usage: admin generate-signing-key [--kid <id>] [--activate] | generate-dp-certificate | generate-email-hash-key [--force]");
                return 2;
        }
    }

    private static int GenerateSigningKey(IReadOnlyList<string> args, TextWriter output, TimeProvider time, string path)
    {
        var secrets = Read(path);
        var index = 0;
        while (secrets.ContainsKey($"Jwt:SigningKeys:{index}:Kid"))
        {
            index++;
        }

        var kid = Option(args, "--kid") ?? "dev-" + time.GetUtcNow().ToString("yyyyMMddHHmmss", System.Globalization.CultureInfo.InvariantCulture);
        if (Enumerable.Range(0, index).Any(i => secrets[$"Jwt:SigningKeys:{i}:Kid"]?.GetValue<string>() == kid))
        {
            output.WriteLine($"A signing key with kid '{kid}' already exists; nothing written.");
            return 1;
        }

        secrets[$"Jwt:SigningKeys:{index}:Kid"] = kid;
        secrets[$"Jwt:SigningKeys:{index}:PrivateKeyPem"] = DevelopmentSecrets.CreateSigningKeyPem();
        var activate = args.Contains("--activate") || !secrets.ContainsKey("Jwt:ActiveKid");
        if (activate)
        {
            secrets["Jwt:ActiveKid"] = kid;
        }

        Write(path, secrets);
        output.WriteLine($"Signing key '{kid}' written to user secrets{(activate ? " and made active" : string.Empty)}.");
        return 0;
    }

    private static int GenerateDataProtectionCertificate(TextWriter output, TimeProvider time, string path)
    {
        var secrets = Read(path);
        if (secrets["DataProtection:CertificatePfx"] is { } current)
        {
            // Keep the old certificate, so keys it encrypted can still be read.
            var index = 0;
            while (secrets.ContainsKey($"DataProtection:PreviousCertificates:{index}:Pfx"))
            {
                index++;
            }

            secrets[$"DataProtection:PreviousCertificates:{index}:Pfx"] = current.GetValue<string>();
            secrets[$"DataProtection:PreviousCertificates:{index}:Password"] = secrets["DataProtection:CertificatePassword"]?.GetValue<string>();
        }

        var certificate = DevelopmentSecrets.CreateDataProtectionCertificate(time.GetUtcNow());
        secrets["DataProtection:CertificatePfx"] = certificate.PfxBase64;
        secrets["DataProtection:CertificatePassword"] = certificate.Password;
        Write(path, secrets);
        output.WriteLine($"Data Protection certificate {certificate.Thumbprint} written to user secrets.");
        return 0;
    }

    private static int GenerateEmailHashKey(IReadOnlyList<string> args, TextWriter output, string path)
    {
        var secrets = Read(path);
        if (secrets.ContainsKey("Identity:EmailHashKey") && !args.Contains("--force"))
        {
            output.WriteLine("Identity:EmailHashKey already exists; nothing written (--force replaces it and resets the login-delay counters).");
            return 1;
        }

        secrets["Identity:EmailHashKey"] = DevelopmentSecrets.CreateEmailHashKey();
        Write(path, secrets);
        output.WriteLine("Identity:EmailHashKey written to user secrets.");
        return 0;
    }

    private static string? Option(IReadOnlyList<string> args, string name)
    {
        for (var i = 0; i < args.Count - 1; i++)
        {
            if (args[i] == name)
            {
                return args[i + 1];
            }
        }

        return null;
    }

    private static JsonObject Read(string path) =>
        File.Exists(path) ? JsonNode.Parse(File.ReadAllText(path))?.AsObject() ?? [] : [];

    private static void Write(string path, JsonObject secrets)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, secrets.ToJsonString(Indented));
    }
}

/// <summary>Generators for development and test secrets. Nothing here is ever committed or printed.</summary>
public static class DevelopmentSecrets
{
    /// <summary>A new P-256 private key, PKCS#8 PEM.</summary>
    public static string CreateSigningKeyPem()
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        return key.ExportPkcs8PrivateKeyPem();
    }

    /// <summary>Base64 of 32 random bytes.</summary>
    public static string CreateEmailHashKey() => Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

    public sealed record Certificate(string PfxBase64, string Password, string Thumbprint);

    /// <summary>A self-signed RSA 3072 certificate for encrypting Data Protection keys, valid two years.</summary>
    public static Certificate CreateDataProtectionCertificate(DateTimeOffset now)
    {
        using var rsa = RSA.Create(3072);
        var request = new CertificateRequest("CN=Kitaab Data Protection (development)", rsa, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        using var certificate = request.CreateSelfSigned(now.AddMinutes(-5), now.AddYears(2));
        var password = Convert.ToBase64String(RandomNumberGenerator.GetBytes(24));
        return new Certificate(Convert.ToBase64String(certificate.Export(X509ContentType.Pkcs12, password)), password, certificate.Thumbprint);
    }
}
