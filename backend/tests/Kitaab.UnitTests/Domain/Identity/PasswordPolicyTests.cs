using System.Security.Cryptography;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;
using Kitaab.UnitTests.TestVectors;

namespace Kitaab.UnitTests.Domain.Identity;

/// <summary>
/// The password rules beyond the shared vectors (PLAN §10.2; the owner's 2A review asked for Urdu, emoji,
/// composed vs decomposed and U+FDFA, which are in auth/password_policy.json).
/// </summary>
public sealed class PasswordPolicyTests
{
    [Fact]
    public void A_lone_surrogate_is_password_invalid_for_the_given_field()
    {
        var exception = Should.Throw<DomainRuleException>(() => PasswordPolicy.Validate("abcdefghij\ud800", "newPassword"));

        exception.Code.ShouldBe(IdentityErrorCodes.PasswordInvalid);
        exception.Field.ShouldBe("newPassword");
    }

    [Fact]
    public void A_lone_low_surrogate_is_password_invalid_too()
    {
        Should.Throw<DomainRuleException>(() => PasswordPolicy.Validate("\udc00abcdefghij"))
            .Code.ShouldBe(IdentityErrorCodes.PasswordInvalid);
    }

    [Fact]
    public void Composed_and_decomposed_forms_validate_to_the_same_string_so_they_hash_the_same()
    {
        var composed = PasswordPolicy.Validate("café crème 42");
        var decomposed = PasswordPolicy.Validate("café crème 42");

        decomposed.ShouldBe(composed);
    }

    [Fact]
    public void Validate_returns_the_NFKC_form_that_is_hashed()
    {
        PasswordPolicy.Validate("ﷺ").ShouldBe("صلى الله عليه وسلم");
    }

    [Fact]
    public void The_field_defaults_to_password()
    {
        Should.Throw<DomainRuleException>(() => PasswordPolicy.Validate("short")).Field.ShouldBe("password");
    }

    [Fact]
    public void Only_list_entries_long_enough_to_pass_the_length_rule_are_kept()
    {
        // 9,307 of the 99,840 lines have 10 or more characters; a few collapse to the same entry after
        // NFKC and lower-casing.
        CommonPasswords.Count.ShouldBeInRange(9_000, 9_307);
    }

    [Fact]
    public void The_bundled_list_is_the_recorded_SecLists_file()
    {
        // The hash recorded in docs/PROGRESS.md "Dependencies added": the file is embedded unmodified.
        var path = Path.Combine(Vectors.Root, "..", "..", "backend", "src", "Kitaab.Domain", "Identity", "Resources", "common-passwords-ncsc-100k.txt");

        Convert.ToHexStringLower(SHA256.HashData(File.ReadAllBytes(path)))
            .ShouldBe("c2e5696882c603b76bb67a47ee970897e5a76fc4c3f5547abe3d0ca340c576e0");
    }

    [Theory]
    [InlineData("abc", 3)]
    [InlineData("🔐", 1)]
    [InlineData("", 0)]
    public void Length_counts_code_points(string text, int expected) =>
        PasswordPolicy.CodePointLength(text).ShouldBe(expected);
}
