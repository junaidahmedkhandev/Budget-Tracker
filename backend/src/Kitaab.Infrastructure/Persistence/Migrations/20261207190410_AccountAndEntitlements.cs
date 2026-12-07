using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kitaab.Infrastructure.Persistence.Migrations
{
    /// <inheritdoc />
    public partial class AccountAndEntitlements : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropCheckConstraint(
                name: "ck_sessions_revoke_reason",
                schema: "identity",
                table: "sessions");

            migrationBuilder.EnsureSchema(
                name: "entitlements");

            migrationBuilder.AddColumn<bool>(
                name: "inbox_proven",
                schema: "identity",
                table: "user_logins",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<int>(
                name: "reauth_failures",
                schema: "identity",
                table: "sessions",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.CreateTable(
                name: "email_change_requests",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    new_email = table.Column<string>(type: "character varying(254)", maxLength: 254, nullable: false),
                    new_normalized_email = table.Column<string>(type: "character varying(254)", maxLength: 254, nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_email_change_requests", x => x.id);
                    table.ForeignKey(
                        name: "fk_email_change_requests_users_user_id",
                        column: x => x.user_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "email_changes",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    old_email = table.Column<string>(type: "character varying(254)", maxLength: 254, nullable: false),
                    old_normalized_email = table.Column<string>(type: "character varying(254)", maxLength: 254, nullable: false),
                    revert_stamp = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_email_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_email_changes_users_user_id",
                        column: x => x.user_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "plans",
                schema: "entitlements",
                columns: table => new
                {
                    code = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                    name = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    is_default = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_plans", x => x.code);
                });

            migrationBuilder.CreateTable(
                name: "used_reauth_tokens",
                schema: "identity",
                columns: table => new
                {
                    jti = table.Column<Guid>(type: "uuid", nullable: false),
                    session_id = table.Column<Guid>(type: "uuid", nullable: false),
                    used_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_used_reauth_tokens", x => x.jti);
                    table.ForeignKey(
                        name: "fk_used_reauth_tokens_sessions_session_id",
                        column: x => x.session_id,
                        principalSchema: "identity",
                        principalTable: "sessions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "plan_features",
                schema: "entitlements",
                columns: table => new
                {
                    plan_code = table.Column<string>(type: "character varying(40)", nullable: false),
                    feature_key = table.Column<string>(type: "character varying(60)", maxLength: 60, nullable: false),
                    enabled = table.Column<bool>(type: "boolean", nullable: false),
                    quota = table.Column<int>(type: "integer", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_plan_features", x => new { x.plan_code, x.feature_key });
                    table.ForeignKey(
                        name: "fk_plan_features_plans_plan_code",
                        column: x => x.plan_code,
                        principalSchema: "entitlements",
                        principalTable: "plans",
                        principalColumn: "code",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "user_plans",
                schema: "entitlements",
                columns: table => new
                {
                    user_id = table.Column<Guid>(type: "uuid", nullable: false),
                    plan_code = table.Column<string>(type: "character varying(40)", nullable: false),
                    source = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    starts_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    ends_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_user_plans", x => x.user_id);
                    table.CheckConstraint("ck_user_plans_source", "source in ('default','grant','subscription')");
                    table.ForeignKey(
                        name: "fk_user_plans_plans_plan_code",
                        column: x => x.plan_code,
                        principalSchema: "entitlements",
                        principalTable: "plans",
                        principalColumn: "code",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "fk_user_plans_users_user_id",
                        column: x => x.user_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.InsertData(
                schema: "entitlements",
                table: "plans",
                columns: new[] { "code", "is_default", "name" },
                values: new object[] { "free", true, "Free" });

            // Every account that exists before this migration gets the default plan, from its creation time
            // (new accounts get theirs in the transaction that creates them).
            migrationBuilder.Sql("""
                insert into entitlements.user_plans (user_id, plan_code, source, starts_at)
                select id, 'free', 'default', created_at from identity.users
                on conflict (user_id) do nothing;
                """);

            migrationBuilder.AddCheckConstraint(
                name: "ck_sessions_revoke_reason",
                schema: "identity",
                table: "sessions",
                sql: "revoke_reason in ('signed_out','replaced','expired','user_revoked','refresh_reuse','password_reset','account_deactivated','password_changed','reauth_failed','email_reverted')");

            migrationBuilder.CreateIndex(
                name: "ix_email_change_requests_expires_at",
                schema: "identity",
                table: "email_change_requests",
                column: "expires_at");

            migrationBuilder.CreateIndex(
                name: "ux_email_change_requests_user",
                schema: "identity",
                table: "email_change_requests",
                column: "user_id",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_email_changes_expires_at",
                schema: "identity",
                table: "email_changes",
                column: "expires_at");

            migrationBuilder.CreateIndex(
                name: "ix_email_changes_old_normalized_email",
                schema: "identity",
                table: "email_changes",
                column: "old_normalized_email");

            migrationBuilder.CreateIndex(
                name: "ix_email_changes_user_id",
                schema: "identity",
                table: "email_changes",
                column: "user_id");

            migrationBuilder.CreateIndex(
                name: "ux_plans_default",
                schema: "entitlements",
                table: "plans",
                column: "is_default",
                unique: true,
                filter: "is_default");

            migrationBuilder.CreateIndex(
                name: "ix_used_reauth_tokens_expires_at",
                schema: "identity",
                table: "used_reauth_tokens",
                column: "expires_at");

            migrationBuilder.CreateIndex(
                name: "ix_used_reauth_tokens_session_id",
                schema: "identity",
                table: "used_reauth_tokens",
                column: "session_id");

            migrationBuilder.CreateIndex(
                name: "ix_user_plans_plan_code",
                schema: "entitlements",
                table: "user_plans",
                column: "plan_code");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "email_change_requests",
                schema: "identity");

            migrationBuilder.DropTable(
                name: "email_changes",
                schema: "identity");

            migrationBuilder.DropTable(
                name: "plan_features",
                schema: "entitlements");

            migrationBuilder.DropTable(
                name: "used_reauth_tokens",
                schema: "identity");

            migrationBuilder.DropTable(
                name: "user_plans",
                schema: "entitlements");

            migrationBuilder.DropTable(
                name: "plans",
                schema: "entitlements");

            migrationBuilder.DropCheckConstraint(
                name: "ck_sessions_revoke_reason",
                schema: "identity",
                table: "sessions");

            migrationBuilder.DropColumn(
                name: "inbox_proven",
                schema: "identity",
                table: "user_logins");

            migrationBuilder.DropColumn(
                name: "reauth_failures",
                schema: "identity",
                table: "sessions");

            migrationBuilder.AddCheckConstraint(
                name: "ck_sessions_revoke_reason",
                schema: "identity",
                table: "sessions",
                sql: "revoke_reason in ('signed_out','replaced','expired','user_revoked','refresh_reuse','password_reset','account_deactivated')");
        }
    }
}
