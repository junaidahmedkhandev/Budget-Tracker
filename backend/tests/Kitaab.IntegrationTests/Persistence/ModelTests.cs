using System.Text.Json;
using Kitaab.Domain.SharedKernel.Monetary;
using Kitaab.Infrastructure.Admin;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Persistence.Admin;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Metadata;

namespace Kitaab.IntegrationTests.Persistence;

/// <summary>Model checks that need no database (the migration tests against PostgreSQL are in step 7).</summary>
public sealed class ModelTests
{
    [Fact]
    public void Every_model_change_has_a_migration()
    {
        using var db = new KitaabDbContextFactory().CreateDbContext([]);

        db.Database.HasPendingModelChanges().ShouldBeFalse("Run 'dotnet ef migrations add <Name>' (see CLAUDE.md Commands).");
    }

    [Fact]
    public void Tables_live_in_their_module_schemas_with_snake_case_names()
    {
        using var db = new KitaabDbContextFactory().CreateDbContext([]);

        var currencies = db.Model.FindEntityType(typeof(CurrencyInfo))!;
        currencies.GetSchema().ShouldBe("reference");
        currencies.GetTableName().ShouldBe("currencies");

        var remoteConfig = db.Model.FindEntityType(typeof(RemoteConfigEntry))!;
        remoteConfig.GetSchema().ShouldBe("admin");
        remoteConfig.GetTableName().ShouldBe("remote_config");
        remoteConfig.FindProperty(nameof(RemoteConfigEntry.UpdatedAt))!.GetColumnName().ShouldBe("updated_at");
    }

    [Fact]
    public void The_currency_seed_is_exactly_the_contracts_file()
    {
        using var db = new KitaabDbContextFactory().CreateDbContext([]);
        var seeded = db.GetService<IDesignTimeModel>().Model.FindEntityType(typeof(CurrencyInfo))!.GetSeedData()
            .Select(row => $"{row["Code"]}|{row["Exponent"]}|{row["Symbol"]}|{row["Name"]}")
            .Order(StringComparer.Ordinal)
            .ToArray();

        using var file = JsonDocument.Parse(File.ReadAllText(Path.Combine(RepositoryRoot(), "contracts", "reference", "currencies.json")));
        var expected = file.RootElement.GetProperty("currencies").EnumerateArray()
            .Select(c => $"{c.GetProperty("code").GetString()}|{c.GetProperty("exponent").GetInt32()}|{c.GetProperty("symbol").GetString()}|{c.GetProperty("name").GetString()}")
            .Order(StringComparer.Ordinal)
            .ToArray();

        seeded.ShouldBe(expected);
    }

    [Fact]
    public void The_remote_config_seed_parses_and_requires_nothing()
    {
        using var db = new KitaabDbContextFactory().CreateDbContext([]);
        var rows = db.GetService<IDesignTimeModel>().Model.FindEntityType(typeof(RemoteConfigEntry))!.GetSeedData()
            .ToDictionary(row => (string)row["Key"]!, row => (string)row["Value"]!, StringComparer.Ordinal);

        var snapshot = RemoteConfigParser.Parse(rows);

        snapshot.Platforms[Kitaab.Application.Admin.RemoteConfig.ClientPlatform.Android].MinSupported.ToString().ShouldBe("0.1.0");
        snapshot.Flags.ShouldBeEmpty();
        snapshot.Notices.ShouldBeEmpty();
        snapshot.Maintenance.Active.ShouldBeFalse();
    }

    private static string RepositoryRoot()
    {
        for (var directory = new DirectoryInfo(AppContext.BaseDirectory); directory is not null; directory = directory.Parent)
        {
            if (Directory.Exists(Path.Combine(directory.FullName, "contracts", "reference")))
            {
                return directory.FullName;
            }
        }

        throw new InvalidOperationException("The repository root was not found.");
    }
}
