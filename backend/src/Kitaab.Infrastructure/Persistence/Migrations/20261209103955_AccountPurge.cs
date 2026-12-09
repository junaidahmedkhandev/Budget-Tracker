using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kitaab.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AccountPurge : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateIndex(
                name: "ix_users_purge_after",
                schema: "identity",
                table: "users",
                columns: new[] { "purge_after", "id" },
                filter: "purge_after is not null");

            migrationBuilder.CreateIndex(
                name: "ix_refresh_tokens_expires_at",
                schema: "identity",
                table: "refresh_tokens",
                column: "expires_at");

            migrationBuilder.CreateIndex(
                name: "ix_outbox_processed",
                schema: "notifications",
                table: "outbox_messages",
                column: "processed_at",
                filter: "processed_at is not null");

            migrationBuilder.CreateIndex(
                name: "ix_audit_occurred_at",
                schema: "identity",
                table: "audit_events",
                column: "occurred_at");

            migrationBuilder.CreateIndex(
                name: "ix_audit_target",
                schema: "identity",
                table: "audit_events",
                column: "target_id");

            // Expression indexes EF Core's model can't describe (2B2): the purge finds an account's audit events by
            // details->>'user_id' (the one key a user ID may use in details: AuditEvent's rule) and its outbox rows by
            // payload->>'userId'. Partial, so rows without the key take no space.
            migrationBuilder.Sql(
                "create index ix_audit_details_user_id on identity.audit_events ((details ->> 'user_id')) where details ->> 'user_id' is not null;");
            migrationBuilder.Sql(
                "create index ix_outbox_user on notifications.outbox_messages ((payload ->> 'userId')) where payload ->> 'userId' is not null;");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("drop index if exists notifications.ix_outbox_user;");
            migrationBuilder.Sql("drop index if exists identity.ix_audit_details_user_id;");

            migrationBuilder.DropIndex(
                name: "ix_users_purge_after",
                schema: "identity",
                table: "users");

            migrationBuilder.DropIndex(
                name: "ix_refresh_tokens_expires_at",
                schema: "identity",
                table: "refresh_tokens");

            migrationBuilder.DropIndex(
                name: "ix_outbox_processed",
                schema: "notifications",
                table: "outbox_messages");

            migrationBuilder.DropIndex(
                name: "ix_audit_occurred_at",
                schema: "identity",
                table: "audit_events");

            migrationBuilder.DropIndex(
                name: "ix_audit_target",
                schema: "identity",
                table: "audit_events");
        }
    }
}
