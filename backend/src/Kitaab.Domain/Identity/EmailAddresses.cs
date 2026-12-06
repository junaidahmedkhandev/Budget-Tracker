using System.Text;

namespace Kitaab.Domain.Identity;

/// <summary>
/// The one email normalization (PLAN §10.2): the account lookup, the login-throttle hash and the
/// per-email rate limit all use <see cref="Normalize"/>, so they always agree. NFC, then upper-case
/// invariant, which is what ASP.NET Core Identity's default lookup normalizer does.
/// </summary>
public static class EmailAddresses
{
    /// <summary>RFC 5321's limit on a forward path.</summary>
    public const int MaxLength = 254;

    private const int MaxLocalPartLength = 64;

    /// <summary>
    /// A deliberately plain check: one '@', a non-empty local part of at most 64 characters, a domain with
    /// a dot that isn't at either end, no whitespace or control characters, nothing to trim. Anything
    /// stricter is left to the verification email.
    /// </summary>
    public static bool IsValid(string? email)
    {
        if (string.IsNullOrEmpty(email) || email.Length > MaxLength || !IsWellFormedUnicode(email))
        {
            return false;
        }

        var at = email.IndexOf('@', StringComparison.Ordinal);
        if (at <= 0 || at > MaxLocalPartLength || at != email.LastIndexOf('@'))
        {
            return false;
        }

        var domain = email.AsSpan(at + 1);
        var dot = domain.IndexOf('.');
        if (dot <= 0 || domain[^1] == '.' || domain.Contains("..", StringComparison.Ordinal))
        {
            return false;
        }

        foreach (var c in email)
        {
            if (char.IsWhiteSpace(c) || char.IsControl(c))
            {
                return false;
            }
        }

        return true;
    }

    /// <summary>The normalized form of a valid address (check <see cref="IsValid"/> first).</summary>
    public static string Normalize(string email)
    {
        ArgumentNullException.ThrowIfNull(email);
        return email.Normalize(NormalizationForm.FormC).ToUpperInvariant();
    }

    private static bool IsWellFormedUnicode(string text)
    {
        for (var i = 0; i < text.Length; i++)
        {
            if (char.IsHighSurrogate(text[i]))
            {
                if (i + 1 >= text.Length || !char.IsLowSurrogate(text[i + 1]))
                {
                    return false;
                }

                i++;
            }
            else if (char.IsLowSurrogate(text[i]))
            {
                return false;
            }
        }

        return true;
    }
}
