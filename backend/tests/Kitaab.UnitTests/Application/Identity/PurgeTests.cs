using System.Data.Common;
using Kitaab.Application.Identity;
using Kitaab.Application.Identity.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// The daily purge and retention on the in-memory fakes (F37, ADR-0020, the 2B2 plan): the 30-day edge, what goes
/// and what's pseudonymized, other users, the order and a failing account. The SQL, the cascade and the leftover
/// scan run end to end in the integration tests.
/// </summary>
public sealed class PurgeTests
{
    private static readonly DateTimeOffset DeletedAt = IdentityFakes.Start;
    private static readonly DateTimeOffset PurgeAfter = DeletedAt + AccountDeletion.PurgeDelay;

    private readonly IdentityFakes _db = new();

    private Account Deleted(string email, DateTimeOffset? deletedAt = null)
    {
        var at = deletedAt ?? DeletedAt;
        var account = _db.AddAccount(email) with { DeactivatedAt = at, PurgeAfter = AccountDeletion.PurgeAfter(at) };
        _db.Accounts.Rows[account.Id] = account;
        return account;
    }

    private Task<PurgeAccountsResult> PurgeAsync(params IAccountPurgeStep[] steps) =>
        _db.PurgeAccounts(steps).HandleAsync(new PurgeAccountsCommand(), CancellationToken.None);

    private void AtPurgeTime(TimeSpan offset = default) => _db.Time.SetUtcNow(PurgeAfter + offset);

    [Fact]
    public async Task An_account_is_purged_at_purge_after_and_not_a_tick_before()
    {
        var account = Deleted("ali@example.com");

        AtPurgeTime(-TimeSpan.FromTicks(1));
        (await PurgeAsync()).Purged.ShouldBe(0);
        _db.Accounts.Rows.ShouldContainKey(account.Id);

        AtPurgeTime();
        (await PurgeAsync()).ShouldSatisfyAllConditions(r => r.Purged.ShouldBe(1), r => r.Failures.ShouldBeEmpty());
        _db.Accounts.Rows.ShouldNotContainKey(account.Id);
    }

    [Fact]
    public async Task Everything_of_the_account_goes_and_its_audit_events_keep_only_a_pseudonym()
    {
        var account = Deleted("ali@example.com");
        var id = account.Id.ToString("D");
        _db.Audit.Add(new AuditEvent(AuditEvents.PasswordChanged, AuditEvents.ActorUser, account.Id, AuditEvents.TargetUser, account.Id, new Dictionary<string, string>()), DeletedAt);
        _db.Audit.Add(
            new AuditEvent(AuditEvents.RefreshReuseDetected, AuditEvents.ActorSystem, null, AuditEvents.TargetSession, Guid.CreateVersion7(),
                new Dictionary<string, string>(StringComparer.Ordinal) { ["user_id"] = id }),
            DeletedAt);
        _db.Outbox.Add(new EmailMessage(EmailMessageType.AccountDeletionScheduled, account.Id));
        _db.Logins.Add(account.Id, GoogleLinking.Provider, "sub", inboxProven: true, "ali@gmail.com");
        _db.Entitlements.AssignDefault(account.Id, DeletedAt);
        _db.EmailChanges.AddChange(new EmailChangeRecord(
            Guid.CreateVersion7(), account.Id, "old@example.com", "OLD@EXAMPLE.COM", SecurityStamps.Create(), DeletedAt, PurgeAfter.AddDays(1)));
        _db.EmailChanges.Requests[account.Id] = new EmailChangeRequest(
            Guid.CreateVersion7(), account.Id, "next@example.com", "NEXT@EXAMPLE.COM", DeletedAt, PurgeAfter.AddDays(1));
        _db.Throttle.Save("ali@example.com", new LoginThrottleState(3, DeletedAt));
        _db.Throttle.Save("old@example.com", new LoginThrottleState(2, DeletedAt));
        AtPurgeTime();

        await PurgeAsync();

        _db.Accounts.Rows.ShouldBeEmpty();
        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Logins.Rows.ShouldBeEmpty();
        _db.Entitlements.Assigned.ShouldBeEmpty();
        _db.EmailChanges.Changes.ShouldBeEmpty();
        _db.EmailChanges.Requests.ShouldBeEmpty();
        _db.Throttle.For("ali@example.com").ShouldBeNull();
        _db.Throttle.For("old@example.com").ShouldBeNull();
        (await _db.EmailChanges.IsReservedForAnotherAsync("OLD@EXAMPLE.COM", null, _db.Time.GetUtcNow(), CancellationToken.None))
            .ShouldBeFalse("the reservation ends with the purge");

        var purged = _db.Audit.Events.Single(e => e.EventType == AuditEvents.AccountPurged);
        var pseudonym = purged.TargetId.ShouldNotBeNull();
        pseudonym.ShouldNotBe(account.Id);
        pseudonym.Version.ShouldBe(7, "a v7 (PLAN §6.12): its time part is the purge time, which account_purged records anyway");
        purged.Details["audit_events_pseudonymized"].ShouldBe("2");
        purged.Details["outbox_rows_deleted"].ShouldBe("1");
        _db.Audit.Events.ShouldAllBe(e => e.ActorId != account.Id && e.TargetId != account.Id && !e.Details.Values.Any(v => v.Contains(id)));
        var changed = _db.Audit.Events.Single(e => e.EventType == AuditEvents.PasswordChanged);
        (changed.ActorId, changed.TargetId).ShouldBe((pseudonym, pseudonym));
        _db.Audit.Events.Single(e => e.EventType == AuditEvents.RefreshReuseDetected).Details["user_id"].ShouldBe(pseudonym.ToString("D"));
    }

    [Fact]
    public async Task Other_users_are_untouched_two_accounts_get_two_pseudonyms_and_a_rerun_does_nothing()
    {
        var ali = Deleted("ali@example.com");
        var sara = Deleted("sara@example.com");
        var active = _db.AddAccount("bilal@example.com");
        var later = Deleted("later@example.com", DeletedAt.AddDays(1));
        foreach (var user in new[] { ali, sara, active, later })
        {
            _db.Audit.Add(new AuditEvent(AuditEvents.LocaleChanged, AuditEvents.ActorUser, user.Id, AuditEvents.TargetUser, user.Id, new Dictionary<string, string>()), DeletedAt);
            _db.Outbox.Add(new EmailMessage(EmailMessageType.PasswordChanged, user.Id));
        }

        AtPurgeTime();
        (await PurgeAsync()).Purged.ShouldBe(2);

        _db.Accounts.Rows.Keys.Order().ShouldBe(new[] { active.Id, later.Id }.Order());
        _db.Outbox.Messages.Select(m => m.UserId).Order().ShouldBe(new[] { active.Id, later.Id }.Order());
        _db.Audit.Events.Count(e => e.ActorId == active.Id).ShouldBe(1);
        _db.Audit.Events.Count(e => e.ActorId == later.Id).ShouldBe(1);
        var pseudonyms = _db.Audit.Events.Where(e => e.EventType == AuditEvents.AccountPurged).Select(e => e.TargetId!.Value).ToList();
        pseudonyms.Distinct().Count().ShouldBe(2);
        _db.Audit.Events.Where(e => e.EventType == AuditEvents.LocaleChanged).Select(e => e.ActorId!.Value)
            .ShouldBe(new[] { pseudonyms[0], pseudonyms[1], active.Id, later.Id }, ignoreOrder: true);

        var events = _db.Audit.Events.Count;
        (await PurgeAsync()).ShouldSatisfyAllConditions(r => r.Purged.ShouldBe(0), r => r.Skipped.ShouldBe(0), r => r.Failures.ShouldBeEmpty());
        _db.Audit.Events.Count.ShouldBe(events);
    }

    [Fact]
    public async Task A_failing_account_rolls_back_alone_is_skipped_and_the_others_are_purged_on_every_run()
    {
        Deleted("first@example.com");
        var failing = Deleted("failing@example.com");
        Deleted("last@example.com");
        _db.Audit.Add(new AuditEvent(AuditEvents.LocaleChanged, AuditEvents.ActorUser, failing.Id, AuditEvents.TargetUser, failing.Id, new Dictionary<string, string>()), DeletedAt);
        _db.Outbox.Add(new EmailMessage(EmailMessageType.PasswordChanged, failing.Id));
        var step = new FailingStep(failing.Id);
        AtPurgeTime();

        var result = await PurgeAsync(step);

        result.Purged.ShouldBe(2);
        result.Failures.ShouldBe([new PurgeFailure(nameof(InvalidOperationException), "23503")]);
        _db.Accounts.Rows.Keys.ShouldBe([failing.Id]);
        _db.Audit.Events.ShouldContain(e => e.ActorId == failing.Id, "its pseudonymization was rolled back with the rest");
        _db.Outbox.Messages.ShouldContain(m => m.UserId == failing.Id);

        // The next day: tried again, fails again, and the run still ends.
        _db.Time.Advance(TimeSpan.FromDays(1));
        (await PurgeAsync(step)).ShouldSatisfyAllConditions(r => r.Purged.ShouldBe(0), r => r.Failures.Count.ShouldBe(1));
        step.Attempts.ShouldBe(2);
    }

    [Fact]
    public async Task Candidates_come_in_purge_after_then_id_order_always_after_the_last_one_seen_across_batches()
    {
        var accounts = Enumerable.Range(0, PurgeAccountsHandler.BatchSize + 20)
            .Select(i => Deleted($"user{i}@example.com", DeletedAt.AddMinutes(i % 3)))
            .ToList();
        var failing = accounts.OrderBy(a => a.PurgeAfter).ThenBy(a => a.Id).ElementAt(10).Id;
        AtPurgeTime(TimeSpan.FromMinutes(5));

        var result = await PurgeAsync(new FailingStep(failing));

        result.Purged.ShouldBe(accounts.Count - 1);
        result.Failures.Count.ShouldBe(1);
        _db.Purge.Cursors.Count.ShouldBe(2, "a full batch, then the rest; the failed account isn't listed again");
        _db.Purge.Cursors[0].ShouldBeNull();
        _db.Purge.Cursors[1].ShouldBe(accounts.Select(a => new PurgeCandidate(a.Id, a.PurgeAfter!.Value))
            .OrderBy(c => c.PurgeAfter).ThenBy(c => c.Id).ElementAt(PurgeAccountsHandler.BatchSize - 1));
    }

    [Fact]
    public async Task An_account_held_by_a_restore_is_skipped_and_a_restored_one_isnt_a_candidate()
    {
        var held = Deleted("held@example.com");
        var restored = Deleted("restored@example.com");
        _db.Accounts.Rows[restored.Id] = restored with { DeactivatedAt = null, PurgeAfter = null };
        _db.Purge.HeldByAnother.Add(held.Id);
        AtPurgeTime();

        var result = await PurgeAsync();

        (result.Purged, result.Skipped).ShouldBe((0, 1));
        _db.Accounts.Rows.Count.ShouldBe(2);
    }

    [Fact]
    public async Task Later_phases_steps_run_in_the_accounts_transaction_under_its_row_lock()
    {
        var account = Deleted("ali@example.com");
        var step = new RecordingStep(_db);
        AtPurgeTime();

        await PurgeAsync(step);

        step.Seen.ShouldBe([(account.Id, true, true, true)], "inside the transaction, with the row locked, before the user row goes");
    }

    [Fact]
    public async Task Retention_deletes_each_kind_after_its_period_each_in_its_own_transaction()
    {
        var store = new FakeRetentionStore(_db);
        var now = _db.Time.GetUtcNow();

        var deleted = await _db.RunRetention(store).HandleAsync(new RunRetentionCommand(), CancellationToken.None);

        deleted.ShouldBe(new RetentionResult(1, 2, 3, 4, 5, 6));
        store.Cutoffs.ShouldBe(new Dictionary<string, DateTimeOffset>(StringComparer.Ordinal)
        {
            ["audit"] = now.AddMonths(-12),
            ["outbox"] = now.AddDays(-7),
            ["refresh"] = now.AddDays(-30),
            ["requests"] = now,
            ["changes"] = now,
            ["reauth"] = now,
        });
        _db.Commits.ShouldBe(6);
    }

    /// <summary>A later phase's step that always fails for one account, with a database error's SQLSTATE inside.</summary>
    private sealed class FailingStep(Guid failFor) : IAccountPurgeStep
    {
        public int Attempts { get; private set; }

        public Task PurgeAsync(Guid userId, CancellationToken cancellationToken)
        {
            if (userId != failFor)
            {
                return Task.CompletedTask;
            }

            Attempts++;
            throw new InvalidOperationException("a message that must never be logged", new ForeignKeyViolation());
        }
    }

    private sealed class ForeignKeyViolation : DbException
    {
        public override string SqlState => "23503";
    }

    private sealed class RecordingStep(IdentityFakes db) : IAccountPurgeStep
    {
        public List<(Guid UserId, bool InTransaction, bool RowLocked, bool UserRowThere)> Seen { get; } = [];

        public Task PurgeAsync(Guid userId, CancellationToken cancellationToken)
        {
            Seen.Add((userId, db.TransactionOpen, db.RowLockHeld, db.Accounts.Rows.ContainsKey(userId)));
            return Task.CompletedTask;
        }
    }
}
