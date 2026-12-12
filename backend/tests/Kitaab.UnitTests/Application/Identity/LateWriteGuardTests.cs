using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// The late-write guard (owner's review of 2B2 push 3, ADR-0020): register, forgot and a failed login read the account
/// without a lock, so before writing an audit or outbox row about it they lock its row FOR KEY SHARE and write
/// nothing if a purge removed it meanwhile. The answer doesn't change.
/// </summary>
public sealed class LateWriteGuardTests
{
    private const string Password = "correct horse 42";

    private readonly IdentityFakes _db = new();

    private void PurgedJustBeforeTheWrite(Guid id) => _db.Accounts.BeforeKeyShare = () => _db.Accounts.Rows.Remove(id);

    [Fact]
    public async Task Register_on_a_deactivated_address_writes_nothing_when_the_account_was_purged_meanwhile()
    {
        var deleted = _db.AddAccount(deactivatedAt: IdentityFakes.Start);
        PurgedJustBeforeTheWrite(deleted.Id);

        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", Password, "en"), CancellationToken.None);

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Audit.Events.ShouldBeEmpty();
        _db.Accounts.Rows.ShouldBeEmpty("no new account either: the address was read as taken");
    }

    [Fact]
    public async Task Register_takes_the_guard_after_its_address_lock_whenever_the_address_has_an_account()
    {
        var active = _db.AddAccount();
        var deleted = _db.AddAccount("d@example.com", deactivatedAt: IdentityFakes.Start);

        // The address-lock fake fails a lock taken after a row lock, so this also checks IAddressLocks' order.
        await _db.Register().HandleAsync(new RegisterCommand("ali@example.com", Password, "en"), CancellationToken.None);
        await _db.Register().HandleAsync(new RegisterCommand("d@example.com", Password, "en"), CancellationToken.None);
        await _db.Register().HandleAsync(new RegisterCommand("new@example.com", Password, "en"), CancellationToken.None);

        _db.Accounts.KeyShareLocks.ShouldBe(2, "one per existing account; a new address has nothing to guard");
        _db.Outbox.Messages.Select(m => (m.Type, m.UserId)).Take(2)
            .ShouldBe([(EmailMessageType.AlreadyRegistered, active.Id), (EmailMessageType.AccountDeletionScheduled, deleted.Id)]);
    }

    [Fact]
    public async Task Forgot_on_a_deactivated_address_writes_nothing_when_the_account_was_purged_meanwhile()
    {
        var deleted = _db.AddAccount(deactivatedAt: IdentityFakes.Start);
        PurgedJustBeforeTheWrite(deleted.Id);

        await _db.ForgotPassword().HandleAsync(new ForgotPasswordCommand("ali@example.com"), CancellationToken.None);

        _db.Outbox.Messages.ShouldBeEmpty();
        _db.Audit.Events.ShouldBeEmpty();
        _db.EmailLimiter.Acquired.ShouldHaveSingleItem("the limit is taken before the lookup, as always");
    }

    [Fact]
    public async Task A_failed_login_writes_no_audit_event_when_the_account_was_purged_during_the_check()
    {
        var deleted = _db.AddAccount(deactivatedAt: IdentityFakes.Start);
        PurgedJustBeforeTheWrite(deleted.Id);

        (await Should.ThrowAsync<AuthenticationFailedException>(() =>
                _db.Login().HandleAsync(new LoginCommand("ali@example.com", "a wrong guess 1234", IdentityFakes.Device()), CancellationToken.None)))
            .Message.ShouldBe(AuthCodes.InvalidCredentials, "the same answer");

        _db.Audit.Events.ShouldBeEmpty();
    }

    [Fact]
    public async Task Every_failed_login_takes_the_guard_and_still_records_the_failure_for_an_existing_account()
    {
        var active = _db.AddAccount();
        _db.AddAccount("d@example.com", deactivatedAt: IdentityFakes.Start);

        foreach (var email in new[] { "ali@example.com", "d@example.com" })
        {
            await Should.ThrowAsync<AuthenticationFailedException>(() =>
                _db.Login().HandleAsync(new LoginCommand(email, "a wrong guess 1234", IdentityFakes.Device()), CancellationToken.None));
        }

        _db.Accounts.KeyShareLocks.ShouldBe(2);
        _db.Audit.Types.ShouldBe([AuditEvents.SignInFailed, AuditEvents.SignInFailed]);
        _db.Audit.Events[0].TargetId.ShouldBe(active.Id);
    }
}
