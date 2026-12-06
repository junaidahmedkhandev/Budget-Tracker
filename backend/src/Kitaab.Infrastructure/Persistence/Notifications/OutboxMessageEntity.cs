namespace Kitaab.Infrastructure.Persistence.Notifications;

/// <summary>notifications.outbox_messages (PLAN §3.3, §7). The payload holds IDs only: never an address or a token.</summary>
public sealed class OutboxMessageEntity
{
    public Guid Id { get; set; }

    /// <summary>The message type's stored form, e.g. "verify_email".</summary>
    public required string Type { get; set; }

    /// <summary>JSON (jsonb).</summary>
    public required string Payload { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    /// <summary>Not sent before this time; moved later after each failed attempt.</summary>
    public DateTimeOffset AvailableAt { get; set; }

    public int Attempts { get; set; }

    /// <summary>The last failure's exception type only, never its message (no addresses in the database's log).</summary>
    public string? LastError { get; set; }

    public DateTimeOffset? ProcessedAt { get; set; }
}
