using System.ComponentModel.DataAnnotations;
using System.Net;
using System.Text;
using System.Text.Json;
using Kitaab.Application.Notifications.Contracts;

namespace Kitaab.Infrastructure.Email;

/// <summary>Settings section "Email" (PLAN §3.3): SMTP to Mailpit locally and Postmark in the cloud. The password is a secret.</summary>
public sealed class EmailOptions
{
    public const string Section = "Email";

    [Required]
    public string Host { get; set; } = string.Empty;

    [Range(1, 65535)]
    public int Port { get; set; } = 1025;

    /// <summary>STARTTLS, required for Postmark; off for Mailpit.</summary>
    public bool UseStartTls { get; set; }

    public string? UserName { get; set; }

    public string? Password { get; set; }

    [Required]
    [EmailAddress]
    public string FromAddress { get; set; } = string.Empty;

    /// <summary>The website's origin; links are {LinkBaseUrl}/verify-email#… and /reset-password#….</summary>
    [Required]
    [Url]
    public string LinkBaseUrl { get; set; } = string.Empty;

    /// <summary>Postmark's transactional stream (PLAN §21.2); ignored by Mailpit.</summary>
    [Required]
    public string MessageStream { get; set; } = "outbound";
}

/// <summary>A rendered email, ready to send.</summary>
public sealed record RenderedEmail(string To, string Subject, string Text, string Html, string Language);

/// <summary>What goes into a template's placeholders. Everything is HTML-encoded in the HTML part.</summary>
/// <param name="Address">An email address named in the text (the new address of a change), shown isolated in the HTML.</param>
/// <param name="Until">A second time (the deletion email's purge time, <c>{{until}}</c>), shown like <paramref name="Time"/>.</param>
public sealed record EmailValues(
    string? Link = null, string? Device = null, string? Platform = null, DateTimeOffset? Time = null, string? Address = null, DateTimeOffset? Until = null);

/// <summary>
/// The email templates, English and Urdu (Email/Templates/*.json, embedded). The text part is the
/// template; the HTML part is built from it: paragraphs, the link as a link, device names and times
/// isolated so they read correctly inside Urdu, <c>dir="rtl"</c> for Urdu. Link tracking is off
/// (<c>data-pm-no-track</c>, and the X-PM-TrackLinks header).
/// </summary>
public static class EmailTemplates
{
    private static readonly Lazy<Dictionary<string, TemplateSet>> Sets = new(Load);

    /// <summary>Pakistan time (UTC+5, no daylight saving), the time users know.</summary>
    private static readonly TimeSpan PakistanOffset = TimeSpan.FromHours(5);

    public static string StoredType(EmailMessageType type) => type switch
    {
        EmailMessageType.VerifyEmail => "verify_email",
        EmailMessageType.AlreadyRegistered => "already_registered",
        EmailMessageType.PasswordResetLink => "password_reset_link",
        EmailMessageType.FinishSignUp => "finish_sign_up",
        EmailMessageType.NewSignIn => "new_sign_in",
        EmailMessageType.PasswordWasReset => "password_was_reset",
        EmailMessageType.GoogleLinkReset => "google_link_reset",
        EmailMessageType.GoogleLinked => "google_linked",
        EmailMessageType.VerifyEmailInApp => "verify_email_in_app",
        EmailMessageType.PasswordChanged => "password_changed",
        EmailMessageType.PasswordAdded => "password_added",
        EmailMessageType.GoogleUnlinked => "google_unlinked",
        EmailMessageType.EmailChangeVerify => "email_change_verify",
        EmailMessageType.EmailChangeRequested => "email_change_requested",
        EmailMessageType.EmailChangeAddressTaken => "email_change_address_taken",
        EmailMessageType.EmailChanged => "email_changed",
        EmailMessageType.AccountDeletionScheduled => "account_deletion_scheduled",
        EmailMessageType.AccountRestored => "account_restored",
        EmailMessageType.AccountDeletionCancelled => "account_deletion_cancelled",
        _ => throw new ArgumentOutOfRangeException(nameof(type), type, null),
    };

    public static IReadOnlyCollection<string> Languages => Sets.Value.Keys;

    public static RenderedEmail Render(EmailMessageType type, string language, string to, EmailValues values)
    {
        ArgumentNullException.ThrowIfNull(values);
        var set = Sets.Value.TryGetValue(language, out var found) ? found : Sets.Value["en"];
        var template = set.Messages[StoredType(type)];
        var body = WithDeviceParagraphs(template.Text, !string.IsNullOrEmpty(values.Device));

        var time = Format(values.Time);
        var until = Format(values.Until);
        string Fill(string text, Func<string, string> encode, Func<string, string> isolate) => text
            .Replace("{{product}}", encode(set.Product), StringComparison.Ordinal)
            .Replace("{{device}}", isolate(encode(values.Device ?? string.Empty)), StringComparison.Ordinal)
            .Replace("{{platform}}", isolate(encode(PlatformName(values.Platform))), StringComparison.Ordinal)
            .Replace("{{time}}", isolate(encode(time)), StringComparison.Ordinal)
            .Replace("{{until}}", isolate(encode(until)), StringComparison.Ordinal)
            .Replace("{{address}}", isolate(encode(values.Address ?? string.Empty)), StringComparison.Ordinal);

        var subject = Fill(template.Subject, s => s, s => s);
        var text = Fill(body, s => s, s => s).Replace("{{link}}", values.Link ?? string.Empty, StringComparison.Ordinal);

        var html = new StringBuilder()
            .Append(CultureInvariant($"<!doctype html><html lang=\"{set.Language}\" dir=\"{set.Direction}\"><head><meta charset=\"utf-8\"><title>"))
            .Append(WebUtility.HtmlEncode(subject))
            .Append("</title></head><body style=\"font-family:Arial,Helvetica,sans-serif;line-height:1.6;\">");
        foreach (var paragraph in Fill(body, WebUtility.HtmlEncode, s => "<bdi>" + s + "</bdi>").Split("\n\n"))
        {
            var content = paragraph == "{{link}}" && values.Link is { } link
                ? $"<a href=\"{WebUtility.HtmlEncode(link)}\" data-pm-no-track dir=\"ltr\">{WebUtility.HtmlEncode(link)}</a>"
                : paragraph.Replace("\n", "<br>", StringComparison.Ordinal);
            html.Append("<p>").Append(content).Append("</p>");
        }

        html.Append("</body></html>");
        return new RenderedEmail(to, subject, text, html.ToString(), set.Language);
    }

    /// <summary>The marker that starts a paragraph shown only when the email names a device.</summary>
    private const string IfDevice = "{{if_device}}";

    /// <summary>
    /// Keeps the paragraphs that start with <see cref="IfDevice"/> (without the marker) when there's a device to
    /// name, and drops them when there isn't: the deletion email resent from register or forgot has no session
    /// behind it, so it leaves out "deleted from this device".
    /// </summary>
    private static string WithDeviceParagraphs(string text, bool hasDevice) =>
        string.Join(
            "\n\n",
            text.Split("\n\n")
                .Where(p => hasDevice || !p.StartsWith(IfDevice, StringComparison.Ordinal))
                .Select(p => p.StartsWith(IfDevice, StringComparison.Ordinal) ? p[IfDevice.Length..] : p));

    private static string Format(DateTimeOffset? at) =>
        at is { } value ? value.ToOffset(PakistanOffset).ToString("yyyy-MM-dd HH:mm 'PKT'", System.Globalization.CultureInfo.InvariantCulture) : string.Empty;

    /// <summary>
    /// The platform as users know it, the same in both languages. Only the display changes: the stored
    /// and API values stay "android" and "ios". Any other value is shown as it is.
    /// </summary>
    private static string PlatformName(string? platform) => platform switch
    {
        "android" => "Android",
        "ios" => "iOS",
        null => string.Empty,
        _ => platform,
    };

    private static string CultureInvariant(FormattableString text) => FormattableString.Invariant(text);

    private static Dictionary<string, TemplateSet> Load()
    {
        var sets = new Dictionary<string, TemplateSet>(StringComparer.Ordinal);
        foreach (var language in new[] { "en", "ur" })
        {
            using var stream = typeof(EmailTemplates).Assembly.GetManifestResourceStream($"Kitaab.Infrastructure.Email.Templates.{language}.json")
                ?? throw new InvalidOperationException($"The {language} email templates are missing.");
            sets[language] = JsonSerializer.Deserialize<TemplateSet>(stream, JsonOptions)
                ?? throw new InvalidOperationException($"The {language} email templates are empty.");
        }

        return sets;
    }

    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    private sealed record TemplateSet(string Language, string Direction, string Product, Dictionary<string, Template> Messages);

    private sealed record Template(string Subject, string Text);
}
