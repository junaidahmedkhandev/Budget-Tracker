using System.Text;

namespace Kitaab.Domain.SharedKernel.Text;

/// <summary>
/// norm-v1 (PLAN §6.12), used for tag names, keywords and payees. It is FROZEN: deterministic IDs depend
/// on it, so any change needs a new version and an ADR. Characters are written as code points because
/// several of them are invisible.
/// </summary>
public static class TextNormalizer
{
    private const char ZeroWidthSpace = (char)0x200B;
    private const char ByteOrderMark = (char)0xFEFF;
    private const char SoftHyphen = (char)0x00AD;
    private const char ArabicYeh = (char)0x064A;
    private const char AlefMaksura = (char)0x0649;
    private const char FarsiYeh = (char)0x06CC;
    private const char ArabicKaf = (char)0x0643;
    private const char Keheh = (char)0x06A9;
    private const char ArabicHeh = (char)0x0647;
    private const char HehGoal = (char)0x06C1;
    private const char FirstDiacritic = (char)0x064B;
    private const char LastDiacritic = (char)0x065F;
    private const char SuperscriptAlef = (char)0x0670;
    private const char CapitalIWithDot = (char)0x0130;

    /// <summary>norm-v1 for keywords and payees.</summary>
    public static string Normalize(string text)
    {
        ArgumentNullException.ThrowIfNull(text);

        // 1. NFKC (needs ICU; the API checks this at startup).
        var composed = text.Normalize(NormalizationForm.FormKC);

        // 2–4. Remove invisible characters, map Arabic letters to Urdu forms, remove diacritics.
        var mapped = new StringBuilder(composed.Length);
        foreach (var c in composed)
        {
            switch (c)
            {
                case ZeroWidthSpace or ByteOrderMark or SoftHyphen:
                    continue;
                case ArabicYeh or AlefMaksura:
                    mapped.Append(FarsiYeh);
                    continue;
                case ArabicKaf:
                    mapped.Append(Keheh);
                    continue;
                case ArabicHeh:
                    mapped.Append(HehGoal);
                    continue;
                case (>= FirstDiacritic and <= LastDiacritic) or SuperscriptAlef:
                    continue;
                default:
                    mapped.Append(c);
                    break;
            }
        }

        // 5. Unicode simple case mapping, independent of the current culture. .NET's invariant casing
        //    deliberately leaves U+0130 (capital I with dot) unchanged; Unicode maps it to 'i'.
        var lowered = mapped.ToString().ToLowerInvariant().Replace(CapitalIWithDot, 'i');

        // 6. Trim and collapse runs of Unicode White_Space to one space.
        var result = new StringBuilder(lowered.Length);
        var pendingSpace = false;
        foreach (var c in lowered)
        {
            if (char.IsWhiteSpace(c))
            {
                pendingSpace = result.Length > 0;
                continue;
            }

            if (pendingSpace)
            {
                result.Append(' ');
                pendingSpace = false;
            }

            result.Append(c);
        }

        return result.ToString();
    }

    /// <summary>norm-v1 for tag names: step 7 drops one leading '#' and trims again.</summary>
    public static string NormalizeTag(string text)
    {
        var normalized = Normalize(text);
        return normalized.StartsWith('#') ? normalized[1..].TrimStart(' ') : normalized;
    }
}
