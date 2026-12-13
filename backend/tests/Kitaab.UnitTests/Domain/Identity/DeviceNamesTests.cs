using System.Globalization;
using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Domain.Identity;

/// <summary>
/// The device-name rule beyond the shared vectors (auth/device_name.json): what JSON can't carry (lone
/// surrogates) and the server-only refusals (unassigned code points).
/// </summary>
public sealed class DeviceNamesTests
{
    [Theory]
    [InlineData("Redmi Note 11")]
    [InlineData("علی کا فون")]
    [InlineData("Ali’s phone 📱")]
    public void Ordinary_names_are_valid(string name) => DeviceNames.IsValid(name).ShouldBeTrue();

    [Fact]
    public void One_to_a_hundred_UTF16_units_are_valid()
    {
        DeviceNames.IsValid("a").ShouldBeTrue();
        DeviceNames.IsValid(new string('a', DeviceNames.MaxLength)).ShouldBeTrue();
        DeviceNames.IsValid(new string('a', DeviceNames.MaxLength + 1)).ShouldBeFalse();
        DeviceNames.IsValid(string.Empty).ShouldBeFalse();
    }

    [Fact]
    public void The_length_counts_UTF16_units_so_fifty_one_emoji_are_too_long()
    {
        DeviceNames.IsValid(string.Concat(Enumerable.Repeat("📱", 50))).ShouldBeTrue();
        DeviceNames.IsValid(string.Concat(Enumerable.Repeat("📱", 51))).ShouldBeFalse();
    }

    /// <summary>A fact, not a theory: xUnit's theory data turns a lone surrogate into U+FFFD.</summary>
    [Fact]
    public void A_lone_surrogate_is_refused()
    {
        DeviceNames.IsValid("Phone\ud800").ShouldBeFalse();
        DeviceNames.IsValid("\udc00Phone").ShouldBeFalse();
        DeviceNames.IsValid("Ph\udc00\ud800one").ShouldBeFalse();
    }

    [Fact]
    public void An_unassigned_code_point_is_refused()
    {
        // U+0378 has been unassigned since Unicode 1.1 and is reserved in the Greek block.
        CharUnicodeInfo.GetUnicodeCategory(0x0378).ShouldBe(UnicodeCategory.OtherNotAssigned);
        DeviceNames.IsValid("Phone\u0378").ShouldBeFalse();
    }

    [Theory]
    [InlineData(0x0007)]
    [InlineData(0x200D)]
    [InlineData(0x202E)]
    [InlineData(0x2028)]
    [InlineData(0x2029)]
    [InlineData(0xE0067)]
    public void Each_refused_category_is_refused_inside_a_name(int codePoint) =>
        DeviceNames.IsValid("Phone" + char.ConvertFromUtf32(codePoint) + "x").ShouldBeFalse();

    [Theory]
    [InlineData(UnicodeCategory.Control, true)]
    [InlineData(UnicodeCategory.Format, true)]
    [InlineData(UnicodeCategory.LineSeparator, true)]
    [InlineData(UnicodeCategory.ParagraphSeparator, true)]
    [InlineData(UnicodeCategory.Surrogate, true)]
    [InlineData(UnicodeCategory.OtherNotAssigned, true)]
    [InlineData(UnicodeCategory.SpaceSeparator, false)]
    [InlineData(UnicodeCategory.NonSpacingMark, false)]
    [InlineData(UnicodeCategory.OtherSymbol, false)]
    public void Only_the_listed_categories_are_refused(UnicodeCategory category, bool refused) =>
        DeviceNames.IsRefused(category).ShouldBe(refused);

    [Fact]
    public void A_null_name_is_a_programming_error() =>
        Should.Throw<ArgumentNullException>(() => DeviceNames.IsValid(null!));
}
