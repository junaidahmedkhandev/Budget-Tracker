using System.Text;

namespace Kitaab.Domain.Identity;

/// <summary>
/// The bundled common-password list (SecLists <c>100k-most-used-passwords-NCSC.txt</c>, MIT, embedded
/// unmodified; provenance in docs/PROGRESS.md). Entries are compared after NFKC and invariant lower-casing,
/// so "QWERTYUIOP" counts as "qwertyuiop". Only entries long enough to pass the length rule are kept in
/// memory: shorter ones are rejected as too short anyway.
/// </summary>
public static class CommonPasswords
{
    private const string ResourceName = "Kitaab.Domain.common-passwords.txt";

    private static readonly Lazy<HashSet<string>> Entries = new(Load);

    /// <summary>How many list entries are long enough to matter (for tests).</summary>
    internal static int Count => Entries.Value.Count;

    /// <summary>True when the NFKC-normalized password is on the list, ignoring case.</summary>
    public static bool Contains(string normalizedPassword)
    {
        ArgumentNullException.ThrowIfNull(normalizedPassword);
        return Entries.Value.Contains(normalizedPassword.ToLowerInvariant());
    }

    private static HashSet<string> Load()
    {
        using var stream = typeof(CommonPasswords).Assembly.GetManifestResourceStream(ResourceName)
            ?? throw new InvalidOperationException($"The embedded resource {ResourceName} is missing.");
        using var reader = new StreamReader(stream, Encoding.UTF8);

        var entries = new HashSet<string>(StringComparer.Ordinal);
        while (reader.ReadLine() is { } line)
        {
            var entry = line.Normalize(NormalizationForm.FormKC).ToLowerInvariant();
            if (PasswordPolicy.CodePointLength(entry) >= PasswordPolicy.MinLength)
            {
                entries.Add(entry);
            }
        }

        return entries;
    }
}
