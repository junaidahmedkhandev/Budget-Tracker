using System.Security.Cryptography.X509Certificates;
using System.Xml.Linq;
using Kitaab.IntegrationTests.Api;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.DataProtection.KeyManagement;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The test host's Data Protection keys are encrypted with the certificate it's given (PLAN §10.2). No
/// Docker. An encrypted key holds an encryptedSecret whose decryptor is EncryptedXmlDecryptor, with the
/// encrypting certificate as X509Data; a plain one holds a masterKey.
/// </summary>
public sealed class DataProtectionTests
{
    [Fact]
    public void A_test_hosts_keys_are_encrypted_with_its_certificate()
    {
        using var factory = new ApiFactory();
        _ = factory.Server;
        factory.Services.GetRequiredService<IDataProtectionProvider>().CreateProtector("test").Protect("probe");

        var xml = string.Join("\n", factory.Services.GetRequiredService<IOptions<KeyManagementOptions>>().Value.XmlRepository!
            .GetAllElements().Select(e => e.ToString()));

        ShouldBeEncryptedWithTheTestCertificate(xml);
    }

    /// <summary>
    /// Asserts the key XML is encrypted, and that the certificate in its X509Data is the test host's own
    /// (TestSecrets.DataProtection), compared by thumbprint: our certificate encrypted it, not just any.
    /// </summary>
    internal static void ShouldBeEncryptedWithTheTestCertificate(string xml)
    {
        xml.ShouldContain("encryptedSecret");
        xml.ShouldContain("Microsoft.AspNetCore.DataProtection.XmlEncryption.EncryptedXmlDecryptor");
        xml.ShouldContain("X509Data");
        xml.ShouldNotContain("<masterKey");

        var thumbprints = XElement.Parse("<keys>" + xml + "</keys>")
            .Descendants()
            .Where(e => e.Name.LocalName == "X509Certificate")
            .Select(e => X509CertificateLoader.LoadCertificate(Convert.FromBase64String(e.Value.Trim())))
            .Select(certificate =>
            {
                using (certificate)
                {
                    return certificate.Thumbprint;
                }
            })
            .ToList();
        thumbprints.ShouldNotBeEmpty();
        thumbprints.ShouldAllBe(thumbprint => thumbprint == TestSecrets.DataProtection.Thumbprint);
    }
}
