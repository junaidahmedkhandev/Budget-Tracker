using Kitaab.Api.Hosting;
using Kitaab.Domain.SharedKernel.Text;

namespace Kitaab.IntegrationTests.Api;

/// <summary>Misconfiguration stops the process at startup (PLAN §3.3, §4.4).</summary>
public sealed class StartupTests
{
    [Fact]
    public void A_missing_public_base_url_fails_fast()
    {
        using var factory = ApiFactory.WithSettings(new Dictionary<string, string?> { ["Api:PublicBaseUrl"] = string.Empty });

        var exception = Should.Throw<Exception>(() => factory.CreateClient());

        exception.ToString().ShouldContain("PublicBaseUrl");
    }

    [Fact]
    public void An_invalid_otlp_endpoint_fails_fast()
    {
        using var factory = ApiFactory.WithSettings(new Dictionary<string, string?> { ["Observability:OtlpEndpoint"] = "not a url" });

        var exception = Should.Throw<Exception>(() => factory.CreateClient());

        exception.ToString().ShouldContain("Observability:OtlpEndpoint");
    }

    [Fact]
    public void The_normalization_self_test_passes_in_this_runtime() =>
        NormalizationSelfTest.FindFailure(TextNormalizer.Normalize).ShouldBeNull();

    [Fact]
    public void The_normalization_self_test_reports_a_runtime_without_nfkc() =>
        NormalizationSelfTest.FindFailure(text => text)!.ShouldStartWith("NFKC");

    [Fact]
    public void The_normalization_self_test_reports_invariant_globalization() =>
        NormalizationSelfTest.FindFailure(_ => throw new PlatformNotSupportedException("no ICU"))!.ShouldContain("no ICU");
}
