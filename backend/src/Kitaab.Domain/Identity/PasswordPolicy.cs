using System.Text;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Domain.Identity;

/// <summary>
/// The password rules (SPEC F2, PLAN §10.2, contracts/test-vectors/auth/password_policy.json). The
/// password is NFKC-normalized first, and that normalized form is what is length-checked, compared with
/// the common list, sent (hashed) to the breach check and hashed: so a password typed with composed or
/// decomposed characters is the same password. Length is counted in code points, never UTF-16 units;
/// nothing is trimmed; there are no composition rules. The breach check is a port in Application.
/// </summary>
public static class PasswordPolicy
{
    public const int MinLength = 10;
    public const int MaxLength = 128;

    /// <summary>Upper bound on the raw input, so a huge body can't make normalization expensive.</summary>
    private const int MaxRawLength = 4 * MaxLength;

    /// <summary>
    /// Normalizes and checks a password. Returns the normalized password, or throws a
    /// <see cref="DomainRuleException"/> with one of the <c>password_*</c> codes for the given field.
    /// </summary>
    public static string Validate(string password, string field = "password")
    {
        ArgumentNullException.ThrowIfNull(password);

        var normalized = Normalize(password, field);
        var length = CodePointLength(normalized);
        if (length < MinLength)
        {
            throw Broken(IdentityErrorCodes.PasswordTooShort, field, "The password is too short.");
        }

        if (length > MaxLength)
        {
            throw Broken(IdentityErrorCodes.PasswordTooLong, field, "The password is too long.");
        }

        if (CommonPasswords.Contains(normalized))
        {
            throw Broken(IdentityErrorCodes.PasswordCommon, field, "The password is on the common-password list.");
        }

        return normalized;
    }

    /// <summary>NFKC, as used before hashing. Throws <c>password_invalid</c> for text that isn't valid Unicode.</summary>
    public static string Normalize(string password, string field = "password")
    {
        ArgumentNullException.ThrowIfNull(password);

        if (password.Length > MaxRawLength)
        {
            // 512 UTF-16 units. NFKC composes at most a few code points into one (a Hangul L+V+T jamo
            // sequence, 3 → 1), so input this long can't normalize to 128 code points or fewer; it's
            // rejected before normalizing, so a huge body costs nothing.
            throw Broken(IdentityErrorCodes.PasswordTooLong, field, "The password is too long.");
        }

        try
        {
            return password.Normalize(NormalizationForm.FormKC);
        }
        catch (ArgumentException)
        {
            throw Broken(IdentityErrorCodes.PasswordInvalid, field, "The password isn't valid Unicode.");
        }
    }

    /// <summary>The number of Unicode code points (runes).</summary>
    public static int CodePointLength(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        var count = 0;
        foreach (var _ in text.EnumerateRunes())
        {
            count++;
        }

        return count;
    }

    private static DomainRuleException Broken(string code, string field, string message) =>
        new(code, message) { Field = field };
}
