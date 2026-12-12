using System.Diagnostics;
using System.Globalization;
using System.Text.Json.Nodes;
using Kitaab.Api.Admin.Cli;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Infrastructure.Email;
using Kitaab.Infrastructure.Identity;
using Microsoft.Extensions.Options;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The email templates (English and Urdu), the CI timing of one password hash (owner's 2A review item 8)
/// and the admin secret verbs (item 7). No Docker needed.
/// </summary>
public sealed class EmailAndSecretsTests
{
    private static readonly DateTimeOffset At = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);
    private const string LinkQuery = "#u=0193b2d0-0000-7000-8000-000000000001&t=TOKEN";

    /// <summary>When the account in the deletion email is purged: 30 days after <see cref="At"/>.</summary>
    private static readonly DateTimeOffset PurgeAt = At.AddDays(30);

    /// <summary>The address an email names (the new address of a change), realistic so the Urdu previews show how it sits in RTL text.</summary>
    private const string NamedAddress = "ali.new@example.com";

    /// <summary>The page each email really links to (Outbox), so the previews show what users get.</summary>
    private static string? LinkFor(EmailMessageType type) => type switch
    {
        EmailMessageType.VerifyEmail or EmailMessageType.VerifyEmailInApp => "https://site.example.test/verify-email" + LinkQuery,
        EmailMessageType.PasswordResetLink or EmailMessageType.FinishSignUp or EmailMessageType.GoogleLinkReset or EmailMessageType.AccountDeletionCancelled =>
            "https://site.example.test/reset-password" + LinkQuery,
        EmailMessageType.EmailChangeVerify => "https://site.example.test/confirm-email" + LinkQuery,
        EmailMessageType.EmailChanged => "https://site.example.test/revert-email" + LinkQuery,
        EmailMessageType.AccountDeletionScheduled => "https://site.example.test/restore-account" + LinkQuery,
        _ => null,
    };

    /// <summary>A new email with a link must get its page above, or its preview would show no link at all.</summary>
    [Theory]
    [MemberData(nameof(Every))]
    public void Every_email_with_a_link_has_its_page_in_the_previews(EmailMessageType type, string language)
    {
        var withLink = EmailTemplates.Render(type, language, "ali@example.com", new EmailValues(Link: "LINK-PLACEHOLDER-CHECK"));

        (LinkFor(type) is not null).ShouldBe(withLink.Text.Contains("LINK-PLACEHOLDER-CHECK", StringComparison.Ordinal), type.ToString());
    }

    public static TheoryData<EmailMessageType, string> Every()
    {
        var data = new TheoryData<EmailMessageType, string>();
        foreach (var type in Enum.GetValues<EmailMessageType>())
        {
            data.Add(type, "en");
            data.Add(type, "ur");
        }

        return data;
    }

    /// <summary>
    /// Every email renders in both languages with no placeholder left. With EMAIL_PREVIEW_DIR set (CI), each
    /// is also saved as HTML for the owner to look at (the Urdu ones especially): the "emails" artifact.
    /// </summary>
    [Theory]
    [MemberData(nameof(Every))]
    public void Every_email_renders_in_both_languages(EmailMessageType type, string language)
    {
        var link = LinkFor(type);
        var email = EmailTemplates.Render(type, language, "ali@example.com", new EmailValues(link, "Redmi Note 11", "android", At, NamedAddress, PurgeAt));

        email.Subject.ShouldNotBeNullOrWhiteSpace();
        foreach (var part in new[] { email.Subject, email.Text, email.Html })
        {
            part.ShouldNotContain("{{");
        }

        email.Html.ShouldContain(language == "ur" ? "<html lang=\"ur\" dir=\"rtl\">" : "<html lang=\"en\" dir=\"ltr\">");
        if (link is not null)
        {
            email.Text.ShouldContain(link);
            email.Html.ShouldContain("data-pm-no-track");
        }

        if (type is EmailMessageType.NewSignIn or EmailMessageType.AccountDeletionScheduled)
        {
            email.Html.ShouldContain("<bdi>Redmi Note 11</bdi>");
            email.Text.ShouldContain("2026-12-06 15:00 PKT");
        }

        if (type is EmailMessageType.AccountDeletionScheduled)
        {
            email.Html.ShouldContain("<bdi>2027-01-05 15:00 PKT</bdi>", customMessage: "the purge time, isolated like the device");
        }

        // The emails that name the new address of a change show it, isolated in the HTML like the device name, so
        // an English address keeps its order inside Urdu text.
        if (type is EmailMessageType.EmailChangeRequested or EmailMessageType.EmailChanged)
        {
            email.Text.ShouldContain(NamedAddress);
            email.Html.ShouldContain($"<bdi>{NamedAddress}</bdi>");
        }
        else
        {
            email.Text.ShouldNotContain(NamedAddress, customMessage: "a new email that names an address belongs in the branch above");
        }

        var previews = Environment.GetEnvironmentVariable("EMAIL_PREVIEW_DIR");
        if (!string.IsNullOrEmpty(previews))
        {
            Directory.CreateDirectory(previews);
            File.WriteAllText(Path.Combine(previews, $"{EmailTemplates.StoredType(type)}.{language}.html"), email.Html);
        }
    }

    /// <summary>
    /// The deletion email resent from register or forgot (2B2 item 7) has no session behind it, so it leaves out the
    /// "deleted from this device" paragraph in both languages and still has the purge time and the link. Its preview
    /// is saved as account_deletion_scheduled.resent.{language}.html.
    /// </summary>
    [Theory]
    [InlineData("en", "deleted at", "If you never made a Budget Tracker account")]
    [InlineData("ur", "حذف کیا گیا:", "اگر آپ نے کبھی بجٹ ٹریکر اکاؤنٹ نہیں بنایا")]
    public void The_resent_deletion_email_has_no_device_line(string language, string deviceLineMarker, string neverMadeOne)
    {
        var link = LinkFor(EmailMessageType.AccountDeletionScheduled)!;
        var withDevice = EmailTemplates.Render(
            EmailMessageType.AccountDeletionScheduled, language, "ali@example.com", new EmailValues(link, "Redmi Note 11", "android", At, Until: PurgeAt));
        var resent = EmailTemplates.Render(
            EmailMessageType.AccountDeletionScheduled, language, "ali@example.com", new EmailValues(link, Time: At, Until: PurgeAt));

        withDevice.Text.ShouldContain(deviceLineMarker);

        // The paragraph for someone who never made an account (owner, 2B2 item 7: the resend reaches them) is in both.
        withDevice.Text.ShouldContain(neverMadeOne);
        resent.Text.ShouldContain(neverMadeOne);
        resent.Text.ShouldNotContain(deviceLineMarker);
        foreach (var part in new[] { resent.Text, resent.Html })
        {
            part.ShouldNotContain("Redmi");
            part.ShouldNotContain("Android");
            part.ShouldNotContain("{{");
            part.ShouldNotContain("2026-12-06", customMessage: "the time belongs to the device line");
            part.ShouldContain("2027-01-05 15:00 PKT");
        }

        resent.Text.ShouldContain(link);
        resent.Html.ShouldNotContain("<p></p>");
        withDevice.Text.Split("\n\n").Length.ShouldBe(resent.Text.Split("\n\n").Length + 1, "exactly the device paragraph goes");

        var previews = Environment.GetEnvironmentVariable("EMAIL_PREVIEW_DIR");
        if (!string.IsNullOrEmpty(previews))
        {
            Directory.CreateDirectory(previews);
            File.WriteAllText(Path.Combine(previews, $"account_deletion_scheduled.resent.{language}.html"), resent.Html);
        }
    }

    [Fact]
    public void Device_names_are_HTML_encoded()
    {
        var email = EmailTemplates.Render(EmailMessageType.NewSignIn, "en", "ali@example.com", new EmailValues(Device: "<script>x</script>", Platform: "android", Time: At));

        email.Html.ShouldNotContain("<script>");
        email.Html.ShouldContain("&lt;script&gt;");
    }

    /// <summary>The new sign-in email names the platform as users know it; the stored value is unchanged.</summary>
    [Theory]
    [InlineData("en", "android", "Android")]
    [InlineData("en", "ios", "iOS")]
    [InlineData("ur", "android", "Android")]
    [InlineData("ur", "ios", "iOS")]
    [InlineData("en", "web", "web")]
    [InlineData("ur", "web", "web")]
    public void The_new_sign_in_email_shows_the_platform_name(string language, string platform, string shown)
    {
        var email = EmailTemplates.Render(EmailMessageType.NewSignIn, language, "ali@example.com", new EmailValues(Device: "Redmi Note 11", Platform: platform, Time: At));

        email.Text.ShouldContain("(" + shown + ")");
        email.Html.ShouldContain("(<bdi>" + shown + "</bdi>)");
        if (shown != platform)
        {
            email.Text.ShouldNotContain(platform, Case.Sensitive);
            email.Html.ShouldNotContain(platform, Case.Sensitive);
        }
    }

    [Fact]
    public void An_unknown_language_falls_back_to_English() =>
        EmailTemplates.Render(EmailMessageType.AlreadyRegistered, "fr", "ali@example.com", new EmailValues()).Html.ShouldContain("lang=\"en\"");

    /// <summary>
    /// One hash at 210,000 iterations, timed here and written to the GitHub run summary in CI, for
    /// PROGRESS. CI's CPU isn't staging's: Phase 4 measures again there (PLAN §19 Phase 4).
    /// </summary>
    [Fact]
    public async Task One_password_hash_is_timed_for_the_record()
    {
        using var hashing = new PasswordHashing(Options.Create(new IdentitySecurityOptions { MaxConcurrentHashes = 1 }));
        await hashing.HashAsync("warm up the JIT 42", TestContext.Current.CancellationToken);

        var times = new List<TimeSpan>();
        for (var i = 0; i < 5; i++)
        {
            var stopwatch = Stopwatch.StartNew();
            await hashing.HashAsync("correct horse battery 42", TestContext.Current.CancellationToken);
            times.Add(stopwatch.Elapsed);
        }

        var median = times.Order().ElementAt(2);
        var line = string.Create(CultureInfo.InvariantCulture,
            $"One PBKDF2-HMAC-SHA512 hash at {PasswordHashing.Iterations:N0} iterations: median {median.TotalMilliseconds:F0} ms of 5 ({Environment.ProcessorCount} processors, {Environment.OSVersion.Platform})");
        TestContext.Current.SendDiagnosticMessage(line);
        var summary = Environment.GetEnvironmentVariable("GITHUB_STEP_SUMMARY");
        if (!string.IsNullOrEmpty(summary))
        {
            await File.AppendAllTextAsync(summary, "### Password hashing\n\n" + line + "\n", TestContext.Current.CancellationToken);
        }

        median.ShouldBeLessThan(TimeSpan.FromSeconds(5));
    }

    [Fact]
    public void The_secret_verbs_write_user_secrets_and_print_only_ids()
    {
        var path = Path.Combine(Path.GetTempPath(), "kitaab-secrets-" + Guid.CreateVersion7().ToString("N"), "secrets.json");
        try
        {
            var output = new StringWriter();
            var time = TimeProvider.System;

            AdminCli.Run(["generate-signing-key", "--kid", "dev-1"], output, time, path).ShouldBe(0);
            AdminCli.Run(["generate-signing-key", "--kid", "dev-2"], output, time, path).ShouldBe(0);
            AdminCli.Run(["generate-signing-key", "--kid", "dev-2"], output, time, path).ShouldBe(1);
            AdminCli.Run(["generate-dp-certificate"], output, time, path).ShouldBe(0);
            AdminCli.Run(["generate-dp-certificate"], output, time, path).ShouldBe(0);
            AdminCli.Run(["generate-email-hash-key"], output, time, path).ShouldBe(0);
            AdminCli.Run(["generate-email-hash-key"], output, time, path).ShouldBe(1);
            AdminCli.Run(["no-such-verb"], output, time, path).ShouldBe(2);

            var secrets = JsonNode.Parse(File.ReadAllText(path))!.AsObject();
            secrets["Jwt:ActiveKid"]!.GetValue<string>().ShouldBe("dev-1", "a later key isn't activated without --activate");
            secrets["Jwt:SigningKeys:1:Kid"]!.GetValue<string>().ShouldBe("dev-2");
            secrets.ContainsKey("DataProtection:PreviousCertificates:0:Pfx").ShouldBeTrue("the first certificate is kept after a rotation");
            Convert.FromBase64String(secrets["Identity:EmailHashKey"]!.GetValue<string>()).Length.ShouldBe(32);

            var printed = output.ToString();
            printed.ShouldNotContain("PRIVATE KEY");
            foreach (var (_, value) in secrets)
            {
                var text = value!.GetValue<string>();
                if (text.Length > 20)
                {
                    printed.ShouldNotContain(text, customMessage: "a secret was printed");
                }
            }

            printed.ShouldContain("dev-1");
        }
        finally
        {
            Directory.Delete(Path.GetDirectoryName(path)!, recursive: true);
        }
    }

    [Fact]
    public void No_private_key_is_committed_anywhere_in_the_repository()
    {
        // Tracked files only (what a commit can hold); a developer's untracked infra/.env is meant to hold keys.
        var root = TestServices.RepositoryPaths.Root;
        using var git = Process.Start(new ProcessStartInfo("git", "ls-files -z")
        {
            WorkingDirectory = root,
            RedirectStandardOutput = true,
            UseShellExecute = false,
        })!;
        var tracked = git.StandardOutput.ReadToEnd().Split('\0', StringSplitOptions.RemoveEmptyEntries);
        git.WaitForExit();
        git.ExitCode.ShouldBe(0);

        string[] headers = ["-----BEGIN " + "PRIVATE KEY-----", "-----BEGIN EC " + "PRIVATE KEY-----", "-----BEGIN RSA " + "PRIVATE KEY-----"];
        var offenders = tracked
            .Select(f => Path.Combine(root, f))
            .Where(f => File.Exists(f) && new FileInfo(f).Length < 5_000_000)
            .Where(f => headers.Any(h => File.ReadAllText(f).Contains(h, StringComparison.Ordinal)))
            .ToList();

        tracked.Length.ShouldBeGreaterThan(100);
        offenders.ShouldBeEmpty();
    }
}
