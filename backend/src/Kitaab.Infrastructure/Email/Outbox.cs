using System.Text.Json;
using Hangfire;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Persistence.Notifications;
using MailKit;
using MailKit.Net.Smtp;
using MailKit.Security;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using MimeKit;

namespace Kitaab.Infrastructure.Email;

/// <summary>Sends rendered emails over SMTP (MailKit), one connection per batch.</summary>
public interface IEmailTransport : IAsyncDisposable
{
    Task SendAsync(RenderedEmail email, CancellationToken cancellationToken);
}

/// <summary>Opens an SMTP connection on first send and closes it when disposed.</summary>
internal sealed class SmtpEmailTransport(IOptions<EmailOptions> options) : IEmailTransport
{
    private SmtpClient? _client;

    public async Task SendAsync(RenderedEmail email, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(email);
        var settings = options.Value;
        if (_client is null)
        {
            var client = new SmtpClient();
            await client.ConnectAsync(settings.Host, settings.Port, settings.UseStartTls ? SecureSocketOptions.StartTls : SecureSocketOptions.None, cancellationToken)
                .ConfigureAwait(false);
            if (!string.IsNullOrEmpty(settings.UserName))
            {
                await client.AuthenticateAsync(settings.UserName, settings.Password ?? string.Empty, cancellationToken).ConfigureAwait(false);
            }

            _client = client;
        }

        using var message = new MimeMessage();
        message.From.Add(MailboxAddress.Parse(settings.FromAddress));
        message.To.Add(MailboxAddress.Parse(email.To));
        message.Subject = email.Subject;
        message.Headers.Add("Content-Language", email.Language);
        // Postmark (PLAN §21.2): the transactional stream, and no link or open tracking.
        message.Headers.Add("X-PM-Message-Stream", settings.MessageStream);
        message.Headers.Add("X-PM-TrackLinks", "None");
        message.Headers.Add("X-PM-TrackOpens", "false");
        message.Body = new BodyBuilder { TextBody = email.Text, HtmlBody = email.Html }.ToMessageBody();

        // MailKit 5 sends a request object (checked in its XML docs: SendAsync(ISendRequest, CancellationToken)).
        await _client.SendAsync(new SendRequest(message), cancellationToken).ConfigureAwait(false);
    }

    public async ValueTask DisposeAsync()
    {
        if (_client is not null)
        {
            if (_client.IsConnected)
            {
                await _client.DisconnectAsync(quit: true).ConfigureAwait(false);
            }

            _client.Dispose();
        }
    }
}

/// <summary>Starts a dispatch right after a commit that wrote outbox rows.</summary>
public interface IOutboxDispatchTrigger
{
    void Trigger();
}

internal sealed partial class HangfireOutboxTrigger(IBackgroundJobClient jobs, ILogger<HangfireOutboxTrigger> logger) : IOutboxDispatchTrigger
{
    public void Trigger()
    {
        try
        {
            jobs.Enqueue<OutboxDispatchJob>(job => job.RunAsync(CancellationToken.None));
        }
        catch (Exception exception) when (exception is not OutOfMemoryException)
        {
            // The rows are committed; the minutely sweep sends them. The request must not fail for this.
            LogEnqueueFailed(logger, exception.GetType().Name);
        }
    }

    [LoggerMessage(EventId = 2201, Level = LogLevel.Warning, Message = "Couldn't enqueue the outbox dispatch ({ExceptionType}); the minutely sweep will send the messages.")]
    private static partial void LogEnqueueFailed(ILogger logger, string exceptionType);
}

/// <summary>
/// The outbox (PLAN §3.3): rows are added in the caller's transaction, and a dispatch is triggered after
/// it commits. The payload holds IDs only.
/// </summary>
internal sealed class EfOutbox(KitaabDbContext db, TimeProvider time, IOutboxDispatchTrigger trigger) : IOutbox, IAfterCommit
{
    private bool _added;

    public void Add(EmailMessage message)
    {
        ArgumentNullException.ThrowIfNull(message);
        var now = time.GetUtcNow();
        db.OutboxMessages.Add(new OutboxMessageEntity
        {
            Id = Guid.CreateVersion7(now),
            Type = EmailTemplates.StoredType(message.Type),
            Payload = JsonSerializer.Serialize(new OutboxPayload(message.UserId, message.SessionId, message.EmailChangeId), OutboxPayload.Json),
            CreatedAt = now,
            AvailableAt = now,
        });
        _added = true;
    }

    public void Run()
    {
        if (_added)
        {
            _added = false;
            trigger.Trigger();
        }
    }
}

/// <summary>IDs only, never an address or a token. Rows written before 2B1 push 4 lack the last one (null).</summary>
internal sealed record OutboxPayload(Guid UserId, Guid? SessionId, Guid? EmailChangeId = null)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
}

/// <summary>
/// Sends pending outbox messages (PLAN §3.3), at least once. Each batch locks its rows (FOR UPDATE SKIP
/// LOCKED), so two runs never send the same message at the same time. A failed message is retried with
/// a growing delay; after <see cref="MaxAttempts"/> it's given up and logged as an error. Link tokens are
/// created here, at send time. Nothing logged names an address.
/// </summary>
public sealed partial class OutboxDispatchJob(
    KitaabDbContext db,
    IIdentityEmailContent identity,
    Func<IEmailTransport> transports,
    IOptions<EmailOptions> options,
    TimeProvider time,
    ILogger<OutboxDispatchJob> logger)
{
    public const int BatchSize = 20;
    public const int MaxAttempts = 8;
    private const int MaxBatches = 10;

    private static readonly Dictionary<string, EmailMessageType> Types =
        Enum.GetValues<EmailMessageType>().ToDictionary(EmailTemplates.StoredType, t => t, StringComparer.Ordinal);

    /// <summary>Sends everything that's due, batch by batch. Returns how many were sent.</summary>
    [DisableConcurrentExecution(timeoutInSeconds: 60)]
    [AutomaticRetry(Attempts = 0)]
    public async Task<int> RunAsync(CancellationToken cancellationToken)
    {
        var sent = 0;
        for (var batch = 0; batch < MaxBatches; batch++)
        {
            var (claimed, ok) = await DispatchBatchAsync(cancellationToken).ConfigureAwait(false);
            sent += ok;
            if (claimed < BatchSize)
            {
                break;
            }
        }

        return sent;
    }

    private async Task<(int Claimed, int Sent)> DispatchBatchAsync(CancellationToken cancellationToken)
    {
        var now = time.GetUtcNow();
        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken).ConfigureAwait(false);
        var rows = await db.OutboxMessages
            .FromSql($"""
                select * from notifications.outbox_messages
                where processed_at is null and available_at <= {now}
                order by available_at
                limit {BatchSize}
                for update skip locked
                """)
            .ToListAsync(cancellationToken).ConfigureAwait(false);

        var sent = 0;
        await using (var transport = transports())
        {
            foreach (var row in rows)
            {
                try
                {
                    if (await SendAsync(row, transport, cancellationToken).ConfigureAwait(false))
                    {
                        sent++;
                    }

                    row.ProcessedAt = now;
                    row.LastError = null;
                }
                catch (Exception exception) when (exception is not OperationCanceledException and not OutOfMemoryException)
                {
                    Fail(row, exception, now);
                }
            }
        }

        await db.SaveChangesAsync(cancellationToken).ConfigureAwait(false);
        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return (rows.Count, sent);
    }

    /// <summary>Returns false when there was nothing to send (an unknown type, or an account that's gone).</summary>
    private async Task<bool> SendAsync(OutboxMessageEntity row, IEmailTransport transport, CancellationToken cancellationToken)
    {
        if (!Types.TryGetValue(row.Type, out var type))
        {
            LogUnknownType(logger, row.Id, row.Type);
            return false;
        }

        var payload = JsonSerializer.Deserialize<OutboxPayload>(row.Payload, OutboxPayload.Json)
            ?? throw new InvalidOperationException("An outbox payload is empty.");
        // Whether this type goes to an account in its state (IIdentityEmailContent.GetRecipientAsync): email_changed whatever
        // the state, the deletion email only while the account is still deactivated, everything else only while active.
        var recipient = await identity.GetRecipientAsync(payload.UserId, type, cancellationToken).ConfigureAwait(false);
        if (recipient is null)
        {
            LogSkipped(logger, row.Id, row.Type);
            return false;
        }

        // The email-change emails go to the NEW address (the confirm link) or the OLD one (the notice after
        // the change), in the account's language.
        if (type is EmailMessageType.EmailChangeVerify or EmailMessageType.EmailChanged)
        {
            var (address, changeValues) = type == EmailMessageType.EmailChangeVerify
                ? await EmailChangeVerifyAsync(payload, cancellationToken).ConfigureAwait(false)
                : await EmailChangedAsync(payload, cancellationToken).ConfigureAwait(false);
            if (address is null || changeValues is null)
            {
                LogSkipped(logger, row.Id, row.Type);
                return false;
            }

            await transport.SendAsync(EmailTemplates.Render(type, recipient.Locale, address, changeValues), cancellationToken).ConfigureAwait(false);
            LogSent(logger, row.Id, row.Type);
            return true;
        }

        var values = type switch
        {
            EmailMessageType.EmailChangeRequested => await RequestedAsync(payload, row.CreatedAt, cancellationToken).ConfigureAwait(false),
            EmailMessageType.EmailChangeAddressTaken => new EmailValues(Time: row.CreatedAt),
            EmailMessageType.VerifyEmail or EmailMessageType.VerifyEmailInApp =>
                await LinkAsync(EmailLinkKind.VerifyEmail, "verify-email", payload.UserId, cancellationToken).ConfigureAwait(false),
            EmailMessageType.PasswordResetLink or EmailMessageType.FinishSignUp or EmailMessageType.GoogleLinkReset
                or EmailMessageType.AccountDeletionCancelled =>
                await LinkAsync(EmailLinkKind.ResetPassword, "reset-password", payload.UserId, cancellationToken).ConfigureAwait(false),
            EmailMessageType.NewSignIn => await DeviceAsync(payload.SessionId, cancellationToken).ConfigureAwait(false),
            EmailMessageType.PasswordWasReset or EmailMessageType.GoogleLinked or EmailMessageType.PasswordChanged
                or EmailMessageType.PasswordAdded or EmailMessageType.GoogleUnlinked or EmailMessageType.AccountRestored => new EmailValues(Time: row.CreatedAt),
            EmailMessageType.AccountDeletionScheduled => await DeletionAsync(payload, row.CreatedAt, cancellationToken).ConfigureAwait(false),
            _ => new EmailValues(),
        };
        if (values is null)
        {
            LogSkipped(logger, row.Id, row.Type);
            return false;
        }

        await transport.SendAsync(EmailTemplates.Render(type, recipient.Locale, recipient.Address, values), cancellationToken).ConfigureAwait(false);
        LogSent(logger, row.Id, row.Type);
        return true;
    }

    private async Task<EmailValues?> LinkAsync(EmailLinkKind kind, string page, Guid userId, CancellationToken cancellationToken)
    {
        var token = await identity.CreateLinkTokenAsync(kind, userId, cancellationToken).ConfigureAwait(false);
        // The token goes after '#': browsers never send the fragment to a server (PLAN §10.2).
        return token is null
            ? null
            : new EmailValues(Link: $"{options.Value.LinkBaseUrl.TrimEnd('/')}/{page}#u={userId:D}&t={token}");
    }

    private string LinkTo(string page, Guid userId, string token) =>
        // The token goes after '#': browsers never send the fragment to a server (PLAN §10.2).
        $"{options.Value.LinkBaseUrl.TrimEnd('/')}/{page}#u={userId:D}&t={token}";

    private async Task<(string? Address, EmailValues? Values)> EmailChangeVerifyAsync(OutboxPayload payload, CancellationToken cancellationToken)
    {
        var link = payload.EmailChangeId is { } requestId
            ? await identity.GetEmailChangeLinkAsync(payload.UserId, requestId, cancellationToken).ConfigureAwait(false)
            : null;
        return link is null ? (null, null) : (link.NewAddress, new EmailValues(Link: LinkTo("confirm-email", payload.UserId, link.Token)));
    }

    private async Task<(string? Address, EmailValues? Values)> EmailChangedAsync(OutboxPayload payload, CancellationToken cancellationToken)
    {
        var notice = payload.EmailChangeId is { } changeId
            ? await identity.GetEmailChangedNoticeAsync(payload.UserId, changeId, cancellationToken).ConfigureAwait(false)
            : null;
        return notice is null
            ? (null, null)
            : (notice.OldAddress, new EmailValues(Link: LinkTo("revert-email", payload.UserId, notice.RevertToken), Address: notice.NewAddress));
    }

    /// <summary>The notice to the current address names the address typed (the request's), whether or not it's taken.</summary>
    private async Task<EmailValues?> RequestedAsync(OutboxPayload payload, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var address = payload.EmailChangeId is { } requestId
            ? await identity.GetPendingAddressAsync(payload.UserId, requestId, cancellationToken).ConfigureAwait(false)
            : null;
        return address is null ? null : new EmailValues(Time: at, Address: address);
    }

    /// <summary>
    /// The deletion email: the purge time, the "Keep my account" link (page /restore-account, valid until the purge),
    /// and the device that deleted the account, which a resend from register or forgot doesn't have.
    /// </summary>
    private async Task<EmailValues?> DeletionAsync(OutboxPayload payload, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var notice = await identity.GetDeletionNoticeAsync(payload.UserId, payload.SessionId, cancellationToken).ConfigureAwait(false);
        return notice is null
            ? null
            : new EmailValues(
                Link: LinkTo("restore-account", payload.UserId, notice.RestoreToken),
                Device: notice.DeletedFrom?.DeviceName,
                Platform: notice.DeletedFrom?.Platform,
                Time: at,
                Until: notice.PurgeAfter);
    }

    private async Task<EmailValues?> DeviceAsync(Guid? sessionId, CancellationToken cancellationToken)
    {
        var device = sessionId is { } id ? await identity.GetSignInDeviceAsync(id, cancellationToken).ConfigureAwait(false) : null;
        return device is null ? null : new EmailValues(Device: device.DeviceName, Platform: device.Platform, Time: device.SignedInAt);
    }

    private void Fail(OutboxMessageEntity row, Exception exception, DateTimeOffset now)
    {
        row.Attempts++;
        row.LastError = exception.GetType().Name;
        if (row.Attempts >= MaxAttempts)
        {
            row.ProcessedAt = now;
            LogAbandoned(logger, row.Id, row.Type, row.Attempts, row.LastError);
            return;
        }

        // 1, 2, 4 … minutes, at most an hour.
        row.AvailableAt = now + TimeSpan.FromMinutes(Math.Min(1 << (row.Attempts - 1), 60));
        LogRetry(logger, row.Id, row.Type, row.Attempts, row.LastError);
    }

    [LoggerMessage(EventId = 2202, Level = LogLevel.Information, Message = "Sent outbox message {OutboxId} ({MessageType})")]
    private static partial void LogSent(ILogger logger, Guid outboxId, string messageType);

    [LoggerMessage(EventId = 2203, Level = LogLevel.Information, Message = "Skipped outbox message {OutboxId} ({MessageType}): the account or session is gone")]
    private static partial void LogSkipped(ILogger logger, Guid outboxId, string messageType);

    [LoggerMessage(EventId = 2204, Level = LogLevel.Warning, Message = "Outbox message {OutboxId} ({MessageType}) failed, attempt {Attempts} ({ExceptionType}); retrying later")]
    private static partial void LogRetry(ILogger logger, Guid outboxId, string messageType, int attempts, string exceptionType);

    [LoggerMessage(EventId = 2205, Level = LogLevel.Error, Message = "Outbox message {OutboxId} ({MessageType}) given up after {Attempts} attempts ({ExceptionType})")]
    private static partial void LogAbandoned(ILogger logger, Guid outboxId, string messageType, int attempts, string exceptionType);

    [LoggerMessage(EventId = 2206, Level = LogLevel.Error, Message = "Outbox message {OutboxId} has an unknown type {MessageType}")]
    private static partial void LogUnknownType(ILogger logger, Guid outboxId, string messageType);
}
