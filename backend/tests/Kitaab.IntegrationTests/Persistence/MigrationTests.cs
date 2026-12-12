using Kitaab.Infrastructure.Persistence;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql;

namespace Kitaab.IntegrationTests.Persistence;

/// <summary>
/// The migrations on PostgreSQL 18 (Phase 1 acceptance item 4), and each one over the schema before it
/// with data in it (CLAUDE.md Definition of Done). Phase 1 to 2A is in JobsAndScrubbingTests.
/// </summary>
public sealed class MigrationTests(PostgresServer postgres)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Migrations_apply_to_an_empty_database_and_create_every_module_schema()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewDatabaseAsync(Cancel));

        await db.Database.MigrateAsync(Cancel);

        (await db.Database.GetAppliedMigrationsAsync(Cancel)).ShouldBe(db.Database.GetMigrations());
        var schemas = await db.Database
            .SqlQuery<string>($"select schema_name as \"Value\" from information_schema.schemata")
            .ToListAsync(Cancel);
        KitaabDbContext.ModuleSchemas.ShouldBeSubsetOf(schemas);
    }

    [Fact]
    public async Task The_currency_table_holds_exactly_the_contracts_file()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));

        var rows = await db.Currencies.AsNoTracking().ToListAsync(Cancel);

        rows.Select(c => $"{c.Code}|{c.Exponent}|{c.Symbol}|{c.Name}").Order(StringComparer.Ordinal)
            .ShouldBe(ContractsFiles.CurrencyRows());
    }

    [Fact]
    public async Task The_database_rejects_a_currency_exponent_outside_0_to_4()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));

        var exception = await Should.ThrowAsync<PostgresException>(() => db.Database.ExecuteSqlAsync(
            $"insert into reference.currencies (code, exponent, symbol, name) values ('ZZZ', 5, 'Z', 'Test')", Cancel));

        exception.SqlState.ShouldBe(PostgresErrorCodes.CheckViolation);
        exception.ConstraintName.ShouldBe("ck_currencies_exponent");
    }

    [Fact]
    public async Task Reverting_every_migration_drops_the_tables_and_they_apply_again()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));

        await db.GetService<IMigrator>().MigrateAsync(Migration.InitialDatabase, Cancel);
        (await ModuleTablesAsync(db)).ShouldBeEmpty();

        await db.Database.MigrateAsync(Cancel);

        // Every table the model maps comes back (the list grows with each phase's migrations).
        var mapped = db.Model.GetEntityTypes()
            .Select(e => $"{e.GetSchema()}.{e.GetTableName()}")
            .Distinct(StringComparer.Ordinal)
            .Order(StringComparer.Ordinal)
            .ToList();
        (await ModuleTablesAsync(db)).ShouldBe(mapped);
        mapped.ShouldContain("identity.users");
        mapped.ShouldContain("identity.sessions");
        mapped.ShouldContain("identity.refresh_tokens");
        mapped.ShouldContain("identity.login_throttle");
        mapped.ShouldContain("identity.data_protection_keys");
        mapped.ShouldContain("notifications.outbox_messages");
        mapped.ShouldContain("entitlements.user_plans");
        mapped.ShouldContain("identity.email_change_requests");
    }

    [Fact]
    public async Task AccountAndEntitlements_applies_over_2As_schema_with_its_data_and_gives_every_account_the_free_plan()
    {
        var connectionString = await postgres.NewDatabaseAsync(Cancel);
        var userId = Guid.CreateVersion7();
        var sessionId = Guid.CreateVersion7();
        var createdAt = new DateTimeOffset(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);
        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.GetService<IMigrator>().MigrateAsync("20261206125727_IdentityAndOutbox", Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.users (id, email, normalized_email, email_confirmed, security_stamp, phone_number_confirmed,
                     two_factor_enabled, lockout_enabled, access_failed_count, locale, password_unconfirmed, created_at)
                 values ({userId}, 'ali@example.com', 'ALI@EXAMPLE.COM', true, 'stamp', false, false, false, 0, 'ur', false, {createdAt})
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.sessions (id, user_id, device_id, device_name, platform, app_version, created_at, last_seen_at)
                 values ({sessionId}, {userId}, {Guid.CreateVersion7()}, 'Redmi', 'android', '0.2.0', {createdAt}, {createdAt})
                 """,
                Cancel);
        }

        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.Database.MigrateAsync(Cancel);
            (await db.Database.GetPendingMigrationsAsync(Cancel)).ShouldBeEmpty();

            var plan = await db.UserPlans.AsNoTracking().SingleAsync(Cancel);
            plan.UserId.ShouldBe(userId);
            plan.PlanCode.ShouldBe("free");
            plan.Source.ShouldBe("default");
            plan.StartsAt.ShouldBe(createdAt);
            (await db.Plans.AsNoTracking().SingleAsync(p => p.IsDefault, Cancel)).Code.ShouldBe("free");
            (await db.PlanFeatures.CountAsync(Cancel)).ShouldBe(0, "v1 has no feature keys (owner, 2B plan Q5)");
            (await db.Sessions.AsNoTracking().SingleAsync(Cancel)).ReauthFailures.ShouldBe(0);
            (await db.Users.AsNoTracking().SingleAsync(Cancel)).Locale.ShouldBe("ur");
        }
    }

    /// <summary>2B2's AccountPurge adds only indexes: over 2B1's schema with a deleted account, its audit events and outbox rows in it.</summary>
    [Fact]
    public async Task AccountPurge_applies_over_2B1s_schema_with_its_data_and_reverts()
    {
        var connectionString = await postgres.NewDatabaseAsync(Cancel);
        var userId = Guid.CreateVersion7();
        var at = new DateTimeOffset(2026, 12, 8, 10, 0, 0, TimeSpan.Zero);
        var id = userId.ToString("D");
        var details = $$"""{"user_id":"{{id}}"}""";
        var payload = $$"""{"userId":"{{id}}","sessionId":null}""";
        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.GetService<IMigrator>().MigrateAsync("20261207190410_AccountAndEntitlements", Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.users (id, email, normalized_email, email_confirmed, security_stamp, phone_number_confirmed,
                     two_factor_enabled, lockout_enabled, access_failed_count, locale, password_unconfirmed, created_at, deactivated_at, purge_after)
                 values ({userId}, 'ali@example.com', 'ALI@EXAMPLE.COM', true, 'stamp', false, false, false, 0, 'en', false, {at}, {at}, {at.AddDays(30)})
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into identity.audit_events (occurred_at, actor_type, actor_id, event_type, target_type, target_id, details)
                 values ({at}, 'system', null, 'refresh_reuse_detected', 'session', {Guid.CreateVersion7()}, {details}::jsonb)
                 """,
                Cancel);
            await db.Database.ExecuteSqlAsync(
                $"""
                 insert into notifications.outbox_messages (id, type, payload, created_at, available_at, attempts, processed_at)
                 values ({Guid.CreateVersion7()}, 'account_deletion_scheduled', {payload}::jsonb, {at}, {at}, 0, {at})
                 """,
                Cancel);
        }

        string[] added = ["ix_users_purge_after", "ix_refresh_tokens_expires_at", "ix_outbox_processed", "ix_audit_occurred_at", "ix_audit_target", "ix_audit_details_user_id", "ix_outbox_user"];
        await using (var db = PostgresServer.CreateContext(connectionString))
        {
            await db.Database.MigrateAsync(Cancel);
            (await db.Database.GetPendingMigrationsAsync(Cancel)).ShouldBeEmpty();
            (await IndexesAsync(db, added)).ShouldBe(added.Order(StringComparer.Ordinal));

            // The purge's lookups find the rows by the new expression indexes' expressions.
            (await db.Database.SqlQuery<int>($"select count(*)::int as \"Value\" from identity.audit_events where details ->> 'user_id' = {id}").SingleAsync(Cancel)).ShouldBe(1);
            (await db.Database.SqlQuery<int>($"select count(*)::int as \"Value\" from notifications.outbox_messages where payload ->> 'userId' = {id}").SingleAsync(Cancel)).ShouldBe(1);
            (await db.Users.AsNoTracking().SingleAsync(Cancel)).PurgeAfter.ShouldBe(at.AddDays(30));

            await db.GetService<IMigrator>().MigrateAsync("20261207190410_AccountAndEntitlements", Cancel);
            (await IndexesAsync(db, added)).ShouldBeEmpty();
        }
    }

    private static async Task<List<string>> IndexesAsync(KitaabDbContext db, string[] names)
    {
        var found = await db.Database
            .SqlQuery<string>($"select indexname as \"Value\" from pg_indexes where indexname = any({names})")
            .ToListAsync(Cancel);
        return found.Order(StringComparer.Ordinal).ToList();
    }

    [Fact]
    public async Task Only_one_plan_can_be_the_default()
    {
        await using var db = PostgresServer.CreateContext(await postgres.NewMigratedDatabaseAsync(Cancel));

        var error = await Should.ThrowAsync<PostgresException>(() => db.Database.ExecuteSqlAsync(
            $"insert into entitlements.plans (code, name, is_default) values ('second', 'Second', true)", Cancel));
        error.ConstraintName.ShouldBe("ux_plans_default");
        await db.Database.ExecuteSqlAsync($"insert into entitlements.plans (code, name, is_default) values ('second', 'Second', false)", Cancel);
    }

    private static async Task<List<string>> ModuleTablesAsync(KitaabDbContext db)
    {
        var schemas = KitaabDbContext.ModuleSchemas.ToArray();
        var tables = await db.Database
            .SqlQuery<string>($"select table_schema || '.' || table_name as \"Value\" from information_schema.tables where table_schema = any({schemas})")
            .ToListAsync(Cancel);
        return tables.Order(StringComparer.Ordinal).ToList();
    }
}
