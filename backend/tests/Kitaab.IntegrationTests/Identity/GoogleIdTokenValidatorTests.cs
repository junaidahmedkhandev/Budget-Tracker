using System.Text.Json.Nodes;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Identity;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Microsoft.Extensions.Time.Testing;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// Google ID token validation (PLAN §10.2, the 2B design checkpoint) against a test issuer with its own
/// keys: every claim rule, algorithm confusion, unknown keys, the key cache, and Google being down. No
/// Docker, no network.
/// </summary>
public sealed class GoogleIdTokenValidatorTests : IDisposable
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private readonly TestGoogleIssuer _google = new();
    private readonly FakeTimeProvider _time = new(new DateTimeOffset(2026, 12, 7, 10, 0, 0, TimeSpan.Zero));
    private readonly GoogleOptions _options = new() { MetadataAddress = TestGoogleIssuer.MetadataAddress, WebClientId = TestGoogleIssuer.WebClientId };
    private readonly GoogleSigningKeys _keys;
    private readonly GoogleIdTokenValidator _validator;

    public GoogleIdTokenValidatorTests()
    {
        _options.AndroidClientIds.Add(TestGoogleIssuer.AndroidClientId);
        var options = Options.Create(_options);
        _keys = new GoogleSigningKeys(new HandlerHttpClientFactory(_google), options, _time, NullLogger<GoogleSigningKeys>.Instance);
        _validator = new GoogleIdTokenValidator(_keys, options, _time, new KitaabMetrics(), NullLogger<GoogleIdTokenValidator>.Instance);
    }

    private DateTimeOffset Now => _time.GetUtcNow();

    private Task<GoogleIdentity> ValidateAsync(string token) => _validator.ValidateAsync(token, Cancel);

    private async Task RejectedAsync(string token, string because)
    {
        var error = await Should.ThrowAsync<AuthenticationFailedException>(() => ValidateAsync(token), because);
        error.Code.ShouldBe(AuthCodes.SocialTokenInvalid);
    }

    private JsonObject With(string claim, JsonNode? value)
    {
        var claims = TestGoogleIssuer.Claims(Now);
        if (value is null)
        {
            claims.Remove(claim);
        }
        else
        {
            claims[claim] = value;
        }

        return claims;
    }

    [Fact]
    public async Task A_valid_token_gives_the_sub_and_the_address()
    {
        var identity = await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now, "sub-1", "Ali@Example.com")));

        identity.ShouldBe(new GoogleIdentity("sub-1", "Ali@Example.com"));
    }

    [Theory]
    [InlineData("https://accounts.google.com")]
    [InlineData("accounts.google.com")]
    public async Task Both_of_Googles_issuer_forms_are_accepted(string issuer) =>
        (await ValidateAsync(_google.Mint(With("iss", issuer)))).Subject.ShouldNotBeEmpty();

    [Fact]
    public async Task The_hosted_domain_is_passed_on_only_as_a_non_empty_string()
    {
        (await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)))).HostedDomain.ShouldBeNull();
        (await ValidateAsync(_google.Mint(With("hd", "company.com")))).HostedDomain.ShouldBe("company.com");
        (await ValidateAsync(_google.Mint(With("hd", "")))).HostedDomain.ShouldBeNull();

        // Not a string: whatever the library makes of it, it never matches a real domain, so no authority.
        var odd = await ValidateAsync(_google.Mint(With("hd", 42)));
        Kitaab.Domain.Identity.GoogleAuthority.IsAuthoritative("ALI@EXAMPLE.COM", odd.HostedDomain).ShouldBeFalse();
        var array = await ValidateAsync(_google.Mint(With("hd", new JsonArray("example.com"))));
        Kitaab.Domain.Identity.GoogleAuthority.IsAuthoritative("ALI@EXAMPLE.COM", array.HostedDomain).ShouldBeFalse();
    }

    [Fact]
    public async Task Email_verified_may_be_the_boolean_or_the_string_true() =>
        (await ValidateAsync(_google.Mint(With("email_verified", "true")))).Email.ShouldBe("ali@example.com");

    [Fact]
    public async Task Every_wrong_or_missing_claim_is_refused()
    {
        await RejectedAsync(_google.Mint(With("iss", "https://evil.example.com")), "another issuer");
        await RejectedAsync(_google.Mint(With("iss", "http://accounts.google.com")), "an issuer form Google doesn't use");
        await RejectedAsync(_google.Mint(With("aud", TestGoogleIssuer.AndroidClientId)), "aud must be our web client");
        await RejectedAsync(_google.Mint(With("aud", "someone-elses.apps.googleusercontent.com")), "another app's token");
        await RejectedAsync(_google.Mint(With("azp", null)), "no azp");
        await RejectedAsync(_google.Mint(With("azp", "someone-elses-android.apps.googleusercontent.com")), "another client's token");
        await RejectedAsync(_google.Mint(With("sub", null)), "no sub");
        await RejectedAsync(_google.Mint(With("sub", "")), "an empty sub");
        await RejectedAsync(_google.Mint(With("email", null)), "no address");
        await RejectedAsync(_google.Mint(With("email", "not an address")), "an invalid address");
        await RejectedAsync(_google.Mint(With("email_verified", false)), "an unverified address");
        await RejectedAsync(_google.Mint(With("email_verified", "false")), "an unverified address, as a string");
        await RejectedAsync(_google.Mint(With("email_verified", "yes")), "anything but true");
        await RejectedAsync(_google.Mint(With("email_verified", null)), "no email_verified");
        await RejectedAsync(_google.Mint(With("iat", null)), "no iat");
        await RejectedAsync(_google.Mint(With("exp", null)), "no exp");
    }

    [Fact]
    public async Task The_lifetime_is_checked_against_the_injected_clock_with_30_seconds_of_skew()
    {
        await ValidateAsync(_google.Mint(With("exp", Now.AddSeconds(-30).ToUnixTimeSeconds())));
        await RejectedAsync(_google.Mint(With("exp", Now.AddSeconds(-31).ToUnixTimeSeconds())), "expired beyond the skew");

        await ValidateAsync(_google.Mint(With("nbf", Now.AddSeconds(30).ToUnixTimeSeconds())));
        await RejectedAsync(_google.Mint(With("nbf", Now.AddSeconds(31).ToUnixTimeSeconds())), "not valid yet");

        await ValidateAsync(_google.Mint(With("iat", Now.AddSeconds(30).ToUnixTimeSeconds())));
        await RejectedAsync(_google.Mint(With("iat", Now.AddSeconds(31).ToUnixTimeSeconds())), "issued in the future");
    }

    [Fact]
    public async Task Algorithm_confusion_and_bad_signatures_are_refused()
    {
        var claims = TestGoogleIssuer.Claims(Now);
        await ValidateAsync(_google.Mint(claims)); // the keys are cached now

        await RejectedAsync(_google.MintUnsigned(claims), "alg none");
        await RejectedAsync(_google.MintHs256WithThePublicKey(claims), "HS256 with the public key as the secret");
        await RejectedAsync(_google.Mint(claims, alg: "RS384"), "only RS256");

        var stranger = TestGoogleIssuer.Stranger();
        await RejectedAsync(_google.Mint(claims, (_google.CurrentKid, stranger.Key)), "the right kid, the wrong key");

        var token = _google.Mint(claims);
        await RejectedAsync(token[..^4] + (token[^4] == 'A' ? "BBBB" : "AAAA"), "a tampered signature");
        var parts = token.Split('.');
        var changed = TestGoogleIssuer.Claims(Now, sub: "someone-else");
        await RejectedAsync(parts[0] + "." + _google.Mint(changed).Split('.')[1] + "." + parts[2], "a tampered payload");
    }

    [Fact]
    public async Task Malformed_oversized_and_kid_less_tokens_are_refused_without_fetching_keys()
    {
        await RejectedAsync("", "empty");
        await RejectedAsync("not.a.jwt", "malformed");
        await RejectedAsync(new string('a', GoogleIdTokenValidator.MaxTokenLength + 1), "oversized");

        var noKid = _google.Mint(TestGoogleIssuer.Claims(Now), (string.Empty, TestGoogleIssuer.Stranger().Key));
        await RejectedAsync(noKid, "no kid");

        _google.KeySetFetches.ShouldBe(0);
    }

    [Fact]
    public async Task The_keys_are_cached_and_refreshed_every_12_hours()
    {
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        _google.KeySetFetches.ShouldBe(1);

        _time.Advance(TimeSpan.FromHours(12) - TimeSpan.FromSeconds(1));
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        _google.KeySetFetches.ShouldBe(1);

        _time.Advance(TimeSpan.FromSeconds(1));
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        _google.KeySetFetches.ShouldBe(2);
    }

    [Fact]
    public async Task A_rotated_key_is_fetched_when_a_token_names_it_and_then_accepted()
    {
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        _google.Rotate();

        var identity = await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now, sub: "after-rotation")));

        identity.Subject.ShouldBe("after-rotation");
        _google.KeySetFetches.ShouldBe(2);
    }

    [Fact]
    public async Task An_unknown_kid_refreshes_at_most_once_every_5_minutes_and_is_refused()
    {
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        var stranger = TestGoogleIssuer.Stranger();

        await RejectedAsync(_google.Mint(TestGoogleIssuer.Claims(Now), stranger), "a key Google doesn't publish");
        await RejectedAsync(_google.Mint(TestGoogleIssuer.Claims(Now), stranger), "still unknown");
        _google.KeySetFetches.ShouldBe(2, "one refresh for the unknown kid, not one per token");

        _time.Advance(TimeSpan.FromMinutes(5));
        await RejectedAsync(_google.Mint(TestGoogleIssuer.Claims(Now), stranger), "still unknown after 5 minutes");
        _google.KeySetFetches.ShouldBe(3);
    }

    [Fact]
    public async Task With_Google_down_and_no_keys_since_start_the_answer_is_503_and_retries_are_spaced()
    {
        _google.Down = true;
        var token = _google.Mint(TestGoogleIssuer.Claims(Now));

        var error = await Should.ThrowAsync<ServiceUnavailableException>(() => ValidateAsync(token));
        error.Code.ShouldBe(AuthCodes.ProviderUnavailable);
        error.RetryAfter.ShouldBe(TimeSpan.FromSeconds(30));

        _google.Down = false;
        await Should.ThrowAsync<ServiceUnavailableException>(() => ValidateAsync(token)); // within 30 s: no new attempt
        _google.KeySetFetches.ShouldBe(0);

        _time.Advance(TimeSpan.FromSeconds(30));
        (await ValidateAsync(token)).Subject.ShouldNotBeEmpty();
        _google.KeySetFetches.ShouldBe(1);
    }

    [Fact]
    public async Task With_Google_down_after_a_good_fetch_the_last_good_keys_are_used()
    {
        await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)));
        _google.Down = true;
        _time.Advance(TimeSpan.FromHours(13));

        (await ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)))).Subject.ShouldNotBeEmpty();
    }

    [Fact]
    public async Task Without_client_IDs_Google_sign_in_is_unavailable_and_nothing_is_fetched()
    {
        var options = Options.Create(new GoogleOptions { MetadataAddress = TestGoogleIssuer.MetadataAddress });
        var validator = new GoogleIdTokenValidator(_keys, options, _time, new KitaabMetrics(), NullLogger<GoogleIdTokenValidator>.Instance);

        (await Should.ThrowAsync<ServiceUnavailableException>(() => validator.ValidateAsync(_google.Mint(TestGoogleIssuer.Claims(Now)), Cancel)))
            .Code.ShouldBe(AuthCodes.ProviderUnavailable);
        _google.KeySetFetches.ShouldBe(0);
    }

    public void Dispose()
    {
        _keys.Dispose();
        _google.Dispose();
    }
}
