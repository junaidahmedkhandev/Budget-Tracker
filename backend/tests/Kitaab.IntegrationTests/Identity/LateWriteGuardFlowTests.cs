using System.Net;
using System.Net.Http.Json;
using Kitaab.IntegrationTests.TestServices;
using Npgsql;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>
/// The late-write guard on PostgreSQL (owner's review of 2B2 push 3, ADR-0020): register, forgot and a failed login
/// read a deactivated account without a lock. While another transaction holds its row FOR UPDATE, as the purge does,
/// the request blocks on its FOR KEY SHARE; the holder deletes the row and commits; the request answers as usual and
/// adds no audit or outbox row naming the ID.
/// </summary>
public sealed class LateWriteGuardFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    public static TheoryData<string> Requests() => ["register", "forgot", "login"];

    [Theory]
    [MemberData(nameof(Requests))]
    public async Task A_request_that_meets_a_purge_in_progress_answers_as_usual_and_leaves_no_row_naming_the_ID(string request)
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var (id, email) = await PurgeFlowTests.DeletedAccountAsync(host);
        await using var npgsql = new NpgsqlConnection(host.ConnectionString);
        await npgsql.OpenAsync(Cancel);
        var before = await RowsNamingAsync(npgsql, id);
        before.ShouldBeGreaterThan(0, "the setup's own rows (account_deletion_requested, for one) name the ID");

        // The purge: it holds the account's row FOR UPDATE on its own connection.
        await using var purge = new NpgsqlConnection(host.ConnectionString);
        await purge.OpenAsync(Cancel);
        await using var transaction = await purge.BeginTransactionAsync(Cancel);
        await using (var lockRow = new NpgsqlCommand("select id from identity.users where id = @id for update", purge, transaction))
        {
            lockRow.Parameters.AddWithValue("id", id);
            (await lockRow.ExecuteScalarAsync(Cancel)).ShouldBe(id);
        }

        var sent = Task.Run(
            () => request switch
            {
                "register" => host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password = IdentityHost.Password, locale = "en" }, Cancel),
                "forgot" => host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel),
                _ => host.LoginResponseAsync(Guid.CreateVersion7(), email, "a wrong guess pass 5858"),
            },
            Cancel);

        // Blocked on the row lock: seen in pg_stat_activity, not guessed with a sleep.
        var until = DateTime.UtcNow.AddSeconds(60);
        while (await LockWaitersAsync(npgsql) == 0)
        {
            sent.IsCompleted.ShouldBeFalse($"{request} finished without waiting for the account's row: no guard");
            DateTime.UtcNow.ShouldBeLessThan(until, $"{request} never blocked on the account's row");
            await Task.Delay(100, Cancel);
        }

        await using (var delete = new NpgsqlCommand("delete from identity.users where id = @id", purge, transaction))
        {
            delete.Parameters.AddWithValue("id", id);
            (await delete.ExecuteNonQueryAsync(Cancel)).ShouldBe(1);
        }

        await transaction.CommitAsync(Cancel);
        var response = await sent;

        if (request == "login")
        {
            await IdentityFlowTests.ShouldBeProblemAsync(response, HttpStatusCode.Unauthorized, "auth_invalid_credentials");
        }
        else
        {
            response.StatusCode.ShouldBe(HttpStatusCode.Accepted, await response.Content.ReadAsStringAsync(Cancel));
        }

        (await RowsNamingAsync(npgsql, id)).ShouldBe(before, $"{request} wrote a row naming the purged account's ID");
    }

    /// <summary>The audit events and outbox rows naming the ID, by the purge's own lookups.</summary>
    private static async Task<long> RowsNamingAsync(NpgsqlConnection connection, Guid id)
    {
        await using var command = new NpgsqlCommand(
            """
            select (select count(*) from identity.audit_events where actor_id = @user or target_id = @user or details ->> 'user_id' = @id)
                 + (select count(*) from notifications.outbox_messages where payload ->> 'userId' = @id)
            """,
            connection);
        command.Parameters.AddWithValue("user", id);
        command.Parameters.AddWithValue("id", id.ToString("D"));
        return (long)(await command.ExecuteScalarAsync(Cancel))!;
    }

    private static async Task<long> LockWaitersAsync(NpgsqlConnection connection)
    {
        await using var command = new NpgsqlCommand(
            "select count(*) from pg_stat_activity where datname = current_database() and wait_event_type = 'Lock' and pid <> pg_backend_pid()",
            connection);
        return (long)(await command.ExecuteScalarAsync(Cancel))!;
    }
}
