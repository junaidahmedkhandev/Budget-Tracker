using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

public sealed class EmailAddressesTests
{
    [Theory]
    [InlineData("ali@example.com")]
    [InlineData("Ali.Khan+budget@mail.example.pk")]
    [InlineData("ڈاک@example.com")]
    public void Plain_addresses_are_valid(string email) => EmailAddresses.IsValid(email).ShouldBeTrue();

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData(" ali@example.com")]
    [InlineData("ali@example.com ")]
    [InlineData("ali@example.com\n")]
    [InlineData("ali example@example.com")]
    [InlineData("aliexample.com")]
    [InlineData("@example.com")]
    [InlineData("ali@")]
    [InlineData("ali@example")]
    [InlineData("ali@.example.com")]
    [InlineData("ali@example.com.")]
    [InlineData("ali@example..com")]
    [InlineData("a@b@example.com")]
    [InlineData("ali\u0000@example.com")]
    public void Malformed_addresses_are_invalid(string? email) => EmailAddresses.IsValid(email).ShouldBeFalse();

    /// <summary>In code, not [InlineData]: attribute strings are stored as UTF-8, which can't hold a lone surrogate.</summary>
    [Fact]
    public void Addresses_that_are_not_valid_Unicode_are_invalid()
    {
        EmailAddresses.IsValid("ali" + (char)0xD800 + "@example.com").ShouldBeFalse();
        EmailAddresses.IsValid("ali" + (char)0xDC00 + "@example.com").ShouldBeFalse();
        EmailAddresses.IsValid("ali@example.com" + (char)0xD800).ShouldBeFalse();
        EmailAddresses.IsValid("ali\U0001F510@example.com").ShouldBeTrue();
    }

    [Fact]
    public void A_local_part_over_64_characters_is_invalid() =>
        EmailAddresses.IsValid(new string('a', 65) + "@example.com").ShouldBeFalse();

    [Fact]
    public void An_address_over_254_characters_is_invalid() =>
        EmailAddresses.IsValid("ali@" + new string('a', 247) + ".com").ShouldBeFalse();

    [Fact]
    public void Normalization_is_NFC_then_upper_invariant()
    {
        EmailAddresses.Normalize("Ali@Example.COM").ShouldBe("ALI@EXAMPLE.COM");
        EmailAddresses.Normalize("josé@example.com").ShouldBe(EmailAddresses.Normalize("josé@example.com"));
    }

    [Fact]
    public void Normalization_matches_what_Identity_stores_in_normalized_email()
    {
        // ASP.NET Core Identity's UpperInvariantLookupNormalizer: Normalize() (NFC), then ToUpperInvariant().
        const string email = "Zeynep.İnce@Example.com";
        EmailAddresses.Normalize(email).ShouldBe(email.Normalize().ToUpperInvariant());
    }
}
