using Kitaab.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using Testcontainers.PostgreSql;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// PostgreSQL 18 for the tests: the compose image in a container, started on first use and shared by
/// the test run. Every caller gets its own database, so tests never see each other's data.
/// </summary>
public sealed class PostgresServer : IAsyncLifetime
{
    private readonly SemaphoreSlim _startLock = new(1, 1);
    private PostgreSqlContainer? _container;
    private int _databaseCount;

    /// <summary>
    /// A connection string for a database that doesn't exist yet; migrating creates it.
    /// <para>
    /// Idle pooled connections are closed after 5 s (Npgsql's default is 300 s). Every test has its own
    /// database and so its own pool (the API's, Hangfire's, the test's own contexts), and the idle connections
    /// that finished tests left behind exhausted the server's 100 connections on PR #10 (CI #18, "53300:
    /// sorry, too many clients already", 2B1 push 4).
    /// </para>
    /// </summary>
    public async Task<string> NewDatabaseAsync(CancellationToken cancellationToken)
    {
        var container = await StartAsync(cancellationToken);
        var name = $"kitaab_test_{Interlocked.Increment(ref _databaseCount)}";
        return new NpgsqlConnectionStringBuilder(container.GetConnectionString())
        {
            Database = name,
            ConnectionIdleLifetime = 5,
            ConnectionPruningInterval = 2,
        }.ConnectionString;
    }

    /// <summary>A new database with every migration applied.</summary>
    public async Task<string> NewMigratedDatabaseAsync(CancellationToken cancellationToken)
    {
        var connectionString = await NewDatabaseAsync(cancellationToken);
        await using var db = CreateContext(connectionString);
        await db.Database.MigrateAsync(cancellationToken);
        return connectionString;
    }

    public static KitaabDbContext CreateContext(string connectionString)
    {
        var options = new DbContextOptionsBuilder<KitaabDbContext>();
        KitaabDbContext.Configure(options, connectionString);
        return new KitaabDbContext(options.Options);
    }

    public ValueTask InitializeAsync() => ValueTask.CompletedTask;

    public async ValueTask DisposeAsync()
    {
        if (_container is not null)
        {
            await _container.DisposeAsync();
        }

        _startLock.Dispose();
    }

    private async Task<PostgreSqlContainer> StartAsync(CancellationToken cancellationToken)
    {
        DockerGate.RequireDocker();
        await _startLock.WaitAsync(cancellationToken);
        try
        {
            if (_container is null)
            {
                var container = new PostgreSqlBuilder(ComposeImages.For("postgres")).Build();
                try
                {
                    await container.StartAsync(cancellationToken);
                }
                catch
                {
                    await container.DisposeAsync();
                    throw;
                }

                _container = container;
            }

            return _container;
        }
        finally
        {
            _startLock.Release();
        }
    }
}
