using Kitaab.Infrastructure.Persistence;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql;

namespace Kitaab.IntegrationTests.Persistence;

/// <summary>
/// The migrations on PostgreSQL 18 (Phase 1 acceptance item 4). There's no previous phase's schema yet;
/// from Phase 2 on, the upgrade from it is tested here too.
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
