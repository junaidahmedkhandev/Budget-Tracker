namespace Kitaab.Api.Hosting;

/// <summary>
/// Fails fast if text normalization doesn't work in this runtime (PLAN §4.4). norm-v1 needs ICU for
/// NFKC; the plain chiseled image runs without ICU, and deterministic IDs would silently change.
/// </summary>
public static class NormalizationSelfTest
{
    private static readonly (string Input, string Expected, string What)[] Checks =
    [
        (new string((char)0xFB01, 1), "fi", "NFKC: the fi ligature becomes 'fi'"),
        (new string((char)0xFEFB, 1), new string([(char)0x0644, (char)0x0627]), "NFKC: the lam-alef ligature becomes lam + alef"),
        (new string((char)0x064A, 1), new string((char)0x06CC, 1), "norm-v1: Arabic yeh becomes Urdu yeh"),
    ];

    /// <summary>Runs every check; returns null when all pass, otherwise a description of the first failure.</summary>
    public static string? FindFailure(Func<string, string> normalize)
    {
        ArgumentNullException.ThrowIfNull(normalize);

        foreach (var (input, expected, what) in Checks)
        {
            string actual;
            try
            {
                actual = normalize(input);
            }
            catch (PlatformNotSupportedException exception)
            {
                return $"{what}: {exception.Message}";
            }

            if (!string.Equals(actual, expected, StringComparison.Ordinal))
            {
                return $"{what}: got U+{string.Join(" U+", actual.Select(c => ((int)c).ToString("X4", System.Globalization.CultureInfo.InvariantCulture)))}";
            }
        }

        return null;
    }
}
