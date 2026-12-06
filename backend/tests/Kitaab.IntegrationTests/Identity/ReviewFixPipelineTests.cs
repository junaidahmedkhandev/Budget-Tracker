using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.Api.Endpoints.Identity;
using Kitaab.Api.Hosting;
using Kitaab.IntegrationTests.Api;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>Review items that need no database (owner's 2A review items 4, 5 and 9).</summary>
public sealed class ReviewFixPipelineTests
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_new_device_id_on_every_refresh_still_meets_the_per_address_ceiling()
    {
        using var factory = ApiFactory.WithSettings(new Dictionary<string, string?>
        {
            ["RateLimits:RefreshPerIpPerMinute"] = "2",
            ["RateLimits:RefreshPerDevicePerMinute"] = "100",
        });

        var statuses = new List<HttpStatusCode>();
        string? lastBody = null;
        for (var i = 0; i < 3; i++)
        {
            var client = factory.CreateClient();
            client.DefaultRequestHeaders.Add("X-Device-Id", Guid.CreateVersion7().ToString("D"));
            client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");
            var response = await client.PostAsJsonAsync("/v1/auth/refresh", new { }, Cancel);
            statuses.Add(response.StatusCode);
            lastBody = await response.Content.ReadAsStringAsync(Cancel);
        }

        statuses.ShouldBe([HttpStatusCode.BadRequest, HttpStatusCode.BadRequest, HttpStatusCode.TooManyRequests]);
        JsonDocument.Parse(lastBody!).RootElement.GetProperty("code").GetString().ShouldBe("rate_limited");
    }

    [Theory]
    [InlineData("203.0.113.7", "ip4:203.0.113.7")]
    [InlineData("::ffff:203.0.113.7", "ip4:203.0.113.7")]
    [InlineData("2001:db8:1234:5678:9abc:def0:1234:5678", "ip6:2001:db8:1234:5678::/64")]
    [InlineData("2001:db8:1234:5678::1", "ip6:2001:db8:1234:5678::/64")]
    [InlineData("2001:db8:1234:5679::1", "ip6:2001:db8:1234:5679::/64")]
    [InlineData("::1", "ip6:::/64")]
    public void Per_address_limits_key_IPv4_by_address_and_IPv6_by_its_64_prefix(string address, string key) =>
        ClientAddress.KeyOf(IPAddress.Parse(address)).ShouldBe(key);

    [Fact]
    public void Two_addresses_in_one_64_share_a_key_and_no_address_is_unknown()
    {
        ClientAddress.KeyOf(IPAddress.Parse("2001:db8:aa:bb:1::1")).ShouldBe(ClientAddress.KeyOf(IPAddress.Parse("2001:db8:aa:bb:ffff::ffff")));
        ClientAddress.KeyOf(null).ShouldBe("unknown");
    }

    [Theory]
    [InlineData("Redmi Note 11")]
    [InlineData("Ali’s phone 📱")]
    [InlineData("علی کا فون")]
    public void Ordinary_device_names_are_accepted(string name) => AuthEndpoints.IsValidDeviceName(name).ShouldBeTrue();

    /// <summary>Format characters (Unicode Cf), separators and controls, written as code points.</summary>
    [Theory]
    [InlineData(0x200B)]
    [InlineData(0x200C)]
    [InlineData(0x200D)]
    [InlineData(0x200E)]
    [InlineData(0x200F)]
    [InlineData(0x202A)]
    [InlineData(0x202B)]
    [InlineData(0x202C)]
    [InlineData(0x202D)]
    [InlineData(0x202E)]
    [InlineData(0x2066)]
    [InlineData(0x2067)]
    [InlineData(0x2068)]
    [InlineData(0x2069)]
    [InlineData(0xFEFF)]
    [InlineData(0x2028)]
    [InlineData(0x2029)]
    [InlineData(0x0007)]
    [InlineData(0x000A)]
    public void Device_names_with_format_separator_or_control_characters_are_refused(int codePoint) =>
        AuthEndpoints.IsValidDeviceName("Phone" + char.ConvertFromUtf32(codePoint) + "x").ShouldBeFalse();

    [Theory]
    [InlineData("")]
    public void Empty_or_too_long_device_names_are_refused(string name)
    {
        AuthEndpoints.IsValidDeviceName(name).ShouldBeFalse();
        AuthEndpoints.IsValidDeviceName(new string('a', 101)).ShouldBeFalse();
        AuthEndpoints.IsValidDeviceName(new string('a', 100)).ShouldBeTrue();
    }

    [Fact]
    public async Task A_sign_in_with_a_disguised_device_name_is_a_validation_error()
    {
        using var factory = new ApiFactory();
        var device = Guid.CreateVersion7();
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Add("X-Device-Id", device.ToString("D"));
        client.DefaultRequestHeaders.Add("X-App-Version", "0.2.0");

        var response = await client.PostAsJsonAsync(
            "/v1/auth/login",
            new { email = "ali@example.com", password = "correct horse 42", device = new { deviceId = device, deviceName = "Phone\u202Egnp.exe", platform = "android", appVersion = "0.2.0" } },
            Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        (await response.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("errors").GetProperty("device.deviceName")[0].GetString()
            .ShouldBe(AuthEndpoints.DeviceNameInvalid);
    }
}
