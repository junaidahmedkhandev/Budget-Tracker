using System.Text.RegularExpressions;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// What must never reach logs, traces or crash reports (CLAUDE.md, SPEC §13): tokens, passwords,
/// amounts, notes, payees, custom names, notification or SMS text, and email addresses.
/// </summary>
public static partial class SensitiveData
{
    public const string Redacted = "[redacted]";

    // Compared after removing '_' and '-' and ignoring case, so "access_token" matches "AccessToken".
    private static readonly HashSet<string> DeniedNames = new(StringComparer.OrdinalIgnoreCase)
    {
        "password", "newpassword", "currentpassword", "passwordhash",
        "token", "accesstoken", "refreshtoken", "idtoken", "resettoken", "verificationtoken",
        "googleidtoken", "reauthtoken", "xreauthtoken",
        "authorization", "cookie", "setcookie", "secret", "clientsecret", "apikey",
        "email", "newemail",
        "amount", "amountminor", "balance", "balanceminor",
        "note", "notes", "payee", "name", "customname", "displayname",
        "text", "smstext", "notificationtext", "body", "message",
    };

    /// <summary>True when a property or key with this name must be dropped.</summary>
    public static bool IsDeniedName(string name)
    {
        ArgumentNullException.ThrowIfNull(name);
        return DeniedNames.Contains(name.Replace("_", string.Empty, StringComparison.Ordinal)
            .Replace("-", string.Empty, StringComparison.Ordinal));
    }

    /// <summary>Replaces email addresses, JWTs and bearer tokens inside free text.</summary>
    public static string ScrubText(string text)
    {
        ArgumentNullException.ThrowIfNull(text);
        var scrubbed = Email().Replace(text, Redacted);
        scrubbed = Jwt().Replace(scrubbed, Redacted);
        return Bearer().Replace(scrubbed, "Bearer " + Redacted);
    }

    [GeneratedRegex("[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+([.][A-Za-z0-9-]+)+")]
    private static partial Regex Email();

    [GeneratedRegex("eyJ[A-Za-z0-9_-]+[.][A-Za-z0-9_-]+[.][A-Za-z0-9_-]*")]
    private static partial Regex Jwt();

    [GeneratedRegex("Bearer +[A-Za-z0-9._~+/=-]+", RegexOptions.IgnoreCase)]
    private static partial Regex Bearer();
}
