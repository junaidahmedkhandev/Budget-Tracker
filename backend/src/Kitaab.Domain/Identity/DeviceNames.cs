using System.Buffers;
using System.Globalization;
using System.Text;

namespace Kitaab.Domain.Identity;

/// <summary>
/// The device name a user sees in the sessions list and the new-sign-in email (owner's 2A review item 5,
/// contracts/test-vectors/auth/device_name.json and device_name_chars.json): 1–100 UTF-16 units after the
/// caller trims it, with no control characters (Cc), no format characters (Cf: zero-width and bidirectional
/// marks, which can disguise text), no line or paragraph separators (Zl, Zp), no lone surrogates and no
/// unassigned code points. The app strips the same categories before sending (2C), so a phone named with
/// them still signs in.
/// </summary>
public static class DeviceNames
{
    /// <summary>The longest name, in UTF-16 units.</summary>
    public const int MaxLength = 100;

    /// <summary>The categories a name may not contain (a lone surrogate is refused by <see cref="IsValid"/> itself).</summary>
    public static bool IsRefused(UnicodeCategory category) =>
        category is UnicodeCategory.Control or UnicodeCategory.Format or UnicodeCategory.LineSeparator
            or UnicodeCategory.ParagraphSeparator or UnicodeCategory.Surrogate or UnicodeCategory.OtherNotAssigned;

    /// <summary>Whether <paramref name="name"/> (already trimmed) is an acceptable device name.</summary>
    public static bool IsValid(string name)
    {
        ArgumentNullException.ThrowIfNull(name);
        if (name.Length == 0 || name.Length > MaxLength)
        {
            return false;
        }

        for (var i = 0; i < name.Length;)
        {
            if (Rune.DecodeFromUtf16(name.AsSpan(i), out var rune, out var consumed) != OperationStatus.Done)
            {
                // A lone surrogate.
                return false;
            }

            if (IsRefused(Rune.GetUnicodeCategory(rune)))
            {
                return false;
            }

            i += consumed;
        }

        return true;
    }
}
