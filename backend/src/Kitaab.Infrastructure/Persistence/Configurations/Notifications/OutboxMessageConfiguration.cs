using Kitaab.Infrastructure.Persistence.Notifications;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Kitaab.Infrastructure.Persistence.Configurations.Notifications;

internal sealed class OutboxMessageConfiguration : IEntityTypeConfiguration<OutboxMessageEntity>
{
    public void Configure(EntityTypeBuilder<OutboxMessageEntity> builder)
    {
        builder.ToTable("outbox_messages", "notifications");
        builder.HasKey(m => m.Id);
        builder.Property(m => m.Type).HasMaxLength(64);
        builder.Property(m => m.Payload).HasColumnType("jsonb");
        builder.Property(m => m.LastError).HasMaxLength(256);
        builder.HasIndex(m => m.AvailableAt).HasFilter("processed_at is null").HasDatabaseName("ix_outbox_pending");

        // Retention deletes processed rows after 7 days (2B2). The purge finds an account's rows by
        // payload->>'userId', an expression index created in the AccountPurge migration's SQL.
        builder.HasIndex(m => m.ProcessedAt).HasFilter("processed_at is not null").HasDatabaseName("ix_outbox_processed");
    }
}
