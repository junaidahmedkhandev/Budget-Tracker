using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace Kitaab.Infrastructure.Persistence;

/// <summary>
/// Used only by the EF Core tools to create migrations and the migration bundle, which never connect.
/// The bundle receives the real connection string when it runs (--connection), and the API reads its
/// own from configuration.
/// </summary>
public sealed class KitaabDbContextFactory : IDesignTimeDbContextFactory<KitaabDbContext>
{
    private const string DesignTimeConnectionString = "Host=localhost;Database=kitaab_design_time";

    public KitaabDbContext CreateDbContext(string[] args)
    {
        var options = new DbContextOptionsBuilder<KitaabDbContext>();
        KitaabDbContext.Configure(options, DesignTimeConnectionString);
        return new KitaabDbContext(options.Options);
    }
}
