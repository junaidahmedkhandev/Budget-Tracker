using System.Security.Cryptography;
using System.Text;
using Kitaab.Application.Abstractions;
using Kitaab.Application.Identity;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Microsoft.Extensions.Time.Testing;

namespace Kitaab.UnitTests.Application.Identity;

/// <summary>
/// In-memory stand-ins for every identity port, sharing one "database". Changes made inside a
/// transaction are visible at once (like EF's tracked entities) and kept only if it commits.
/// </summary>
public sealed class IdentityFakes : IUnitOfWork
{
    public static readonly DateTimeOffset Start = new(2026, 12, 6, 10, 0, 0, TimeSpan.Zero);

    public IdentityFakes()
    {
        Accounts = new FakeAccounts(this);
        Sessions = new FakeSessions(this);
        RefreshTokens = new FakeRefreshTokens(this);
        Hashing = new FakeHashing(this);
        Throttle = new FakeThrottle(this);
        UsedReauth = new FakeUsedReauthTokens(this);
        AddressLocks = new FakeAddressLocks(this);
    }

    public FakeTimeProvider Time { get; } = new(Start);

    public FakeAccounts Accounts { get; }

    public FakeSessions Sessions { get; }

    public FakeRefreshTokens RefreshTokens { get; }

    public FakeHashing Hashing { get; }

    public FakeBreached Breached { get; } = new();

    public FakeEmailHasher EmailHasher { get; } = new();

    public FakeThrottle Throttle { get; }

    public FakeEmailLimiter EmailLimiter { get; } = new();

    public FakeAccessTokens AccessTokens { get; } = new();

    public FakeProtector Protector { get; } = new();

    public FakeLinkTokens LinkTokens { get; } = new();

    public FakeOutbox Outbox { get; } = new();

    public FakeAudit Audit { get; } = new();

    public FakeExternalLogins Logins { get; } = new();

    public FakeEntitlements Entitlements { get; } = new();

    public FakeGoogle Google { get; } = new();

    public FakeReauthTokens ReauthTokens { get; } = new();

    public FakeEmailChanges EmailChanges { get; } = new();

    public FakeAddressLocks AddressLocks { get; }

    public FakeUsedReauthTokens UsedReauth { get; }

    public int Commits { get; private set; }

    /// <summary>True while a transaction is open (the hashing fake refuses to run then: owner's 2A review item 3).</summary>
    public bool TransactionOpen { get; private set; }

    /// <summary>True once the open transaction has locked an account row (address locks must come first: IAddressLocks).</summary>
    public bool RowLockHeld { get; internal set; }

    /// <summary>Failures the next commits throw, in order (to simulate a lost race on a unique index).</summary>
    public Queue<Exception> CommitFailures { get; } = new();

    /// <summary>Runs once after the next rollback (to make a concurrent request's write appear, as the database would).</summary>
    public Action? AfterRollback { get; set; }

    /// <summary>Snapshots taken at Begin, restored if the transaction ends without a commit.</summary>
    private Action? _rollback;

    private FakeAccountPurgeStore? _purge;

    public Task<IUnitOfWorkTransaction> BeginAsync(CancellationToken cancellationToken)
    {
        var accounts = Accounts.Rows.ToDictionary();
        var sessions = Sessions.Rows.ToDictionary();
        var tokens = RefreshTokens.Rows.ToDictionary();
        var throttle = Throttle.Rows.ToDictionary();
        var outbox = Outbox.Messages.ToList();
        var audit = Audit.Events.ToList();
        var logins = Logins.Rows.ToList();
        var plans = Entitlements.Assigned.ToList();
        var used = UsedReauth.Used.ToList();
        var requests = EmailChanges.Requests.ToDictionary();
        var changes = EmailChanges.Changes.ToList();
        var reauthFailures = Sessions.ReauthFailures.ToDictionary();
        _rollback = () =>
        {
            Restore(Accounts.Rows, accounts);
            Restore(Sessions.Rows, sessions);
            Restore(RefreshTokens.Rows, tokens);
            Restore(Throttle.Rows, throttle);
            Outbox.Messages.Clear();
            Outbox.Messages.AddRange(outbox);
            Audit.Events.Clear();
            Audit.Events.AddRange(audit);
            Logins.Rows.Clear();
            Logins.Rows.AddRange(logins);
            Entitlements.Assigned.Clear();
            Entitlements.Assigned.AddRange(plans);
            UsedReauth.Used.Clear();
            UsedReauth.Used.UnionWith(used);
            Restore(Sessions.ReauthFailures, reauthFailures);
            Restore(EmailChanges.Requests, requests);
            EmailChanges.Changes.Clear();
            EmailChanges.Changes.AddRange(changes);
        };
        TransactionOpen = true;
        RowLockHeld = false;
        return Task.FromResult<IUnitOfWorkTransaction>(new Transaction(this));
    }

    public RegisterHandler Register() =>
        new(this, Accounts, EmailChanges, AddressLocks, Hashing, Breached, EmailHasher, EmailLimiter, Outbox, Audit, Entitlements, Time);

    public ForgotPasswordHandler ForgotPassword() => new(this, Accounts, EmailHasher, EmailLimiter, Outbox, Audit, Time);

    public DeleteAccountHandler DeleteAccount() => new(this, Accounts, Sessions, EmailChanges, UsedReauth, Outbox, Audit, Time);

    public RestoreAccountHandler RestoreAccount() =>
        new(this, Accounts, Logins, LinkTokens, Hashing, Breached, EmailHasher, Throttle, Outbox, Audit, Time);

    public GoogleSignInHandler GoogleSignIn() =>
        new(this, Accounts, EmailChanges, AddressLocks, Logins, Sessions, RefreshTokens, Google, EmailHasher, EmailLimiter, AccessTokens, Entitlements, Outbox, Audit, Time);

    public VerifyEmailHandler VerifyEmail() => new(this, Accounts, Logins, LinkTokens, Audit, Time);

    public ResetPasswordHandler ResetPassword() =>
        new(this, Accounts, Sessions, Logins, LinkTokens, Hashing, Breached, EmailHasher, Throttle, Outbox, Audit, Time);

    public ResendVerificationHandler ResendVerification() => new(this, Accounts, Logins, EmailHasher, EmailLimiter, Outbox);

    public ReauthHandler Reauth() =>
        new(this, Accounts, Sessions, Logins, Hashing, EmailHasher, Throttle, Google, ReauthTokens, Audit, Time);

    public ChangePasswordHandler ChangePassword() =>
        new(this, Accounts, Sessions, Logins, UsedReauth, Hashing, Breached, Outbox, Audit, Time);

    public LinkGoogleHandler LinkGoogle() =>
        new(this, Accounts, Logins, UsedReauth, Google, EmailHasher, EmailLimiter, Outbox, Audit, Time);

    public UnlinkGoogleHandler UnlinkGoogle() => new(this, Accounts, Sessions, Logins, UsedReauth, Outbox, Audit, Time);

    public GetMeHandler GetMe() => new(Accounts, Logins);

    public UpdateMeHandler UpdateMe() => new(this, Accounts, Logins, Audit, Time);

    public IdentityEmailContent EmailContent() => new(Accounts, Sessions, LinkTokens, EmailChanges, Time);

    public RequestEmailChangeHandler RequestEmailChange() =>
        new(this, Accounts, EmailChanges, UsedReauth, EmailHasher, EmailLimiter, Outbox, Audit, Time);

    public ConfirmEmailChangeHandler ConfirmEmailChange() => new(this, Accounts, EmailChanges, AddressLocks, Logins, LinkTokens, Outbox, Audit, Time);

    public RevertEmailChangeHandler RevertEmailChange() =>
        new(this, Accounts, Sessions, EmailChanges, AddressLocks, Logins, LinkTokens, Outbox, Audit, Time);

    public FakeAccountPurgeStore Purge => _purge ??= new FakeAccountPurgeStore(this);

    public PurgeAccountsHandler PurgeAccounts(params Kitaab.Application.Identity.Contracts.IAccountPurgeStep[] steps) =>
        new(this, Purge, EmailChanges, Throttle, EmailHasher, steps, Audit, Time);

    public RunRetentionHandler RunRetention(FakeRetentionStore store) => new(this, store, Time);

    public LoginHandler Login() =>
        new(this, Accounts, Sessions, RefreshTokens, Hashing, EmailHasher, Throttle, AccessTokens, Outbox, Audit, Time);

    public RefreshHandler Refresh() =>
        new(this, Accounts, Sessions, RefreshTokens, Protector, AccessTokens, Audit, Time);

    /// <summary>A verified account with the password "correct horse 42" (already hashed by the fake).</summary>
    public Account AddAccount(string email = "ali@example.com", bool confirmed = true, string? password = "correct horse 42", DateTimeOffset? deactivatedAt = null, bool passwordUnconfirmed = false)
    {
        var account = new Account(
            Guid.CreateVersion7(Time.GetUtcNow()), email, EmailAddresses.Normalize(email), confirmed,
            password is null ? null : FakeHashing.HashOf(password), SecurityStamps.Create(), "en", deactivatedAt, passwordUnconfirmed);
        Accounts.Rows[account.Id] = account;
        return account;
    }

    public static DeviceInfo Device(Guid? id = null) =>
        new(id ?? Guid.CreateVersion7(Start), "Redmi Note 11", "android", "0.2.0");

    private static void Restore<TKey, TValue>(Dictionary<TKey, TValue> target, Dictionary<TKey, TValue> snapshot)
        where TKey : notnull
    {
        target.Clear();
        foreach (var (key, value) in snapshot)
        {
            target[key] = value;
        }
    }

    private sealed class Transaction(IdentityFakes owner) : IUnitOfWorkTransaction
    {
        private bool _committed;

        public Task CommitAsync(CancellationToken cancellationToken)
        {
            if (owner.CommitFailures.TryDequeue(out var failure))
            {
                throw failure;
            }

            _committed = true;
            owner.Commits++;
            return Task.CompletedTask;
        }

        public ValueTask DisposeAsync()
        {
            if (!_committed)
            {
                owner._rollback?.Invoke();
                var after = owner.AfterRollback;
                owner.AfterRollback = null;
                after?.Invoke();
            }

            owner.TransactionOpen = false;
            owner.RowLockHeld = false;
            return ValueTask.CompletedTask;
        }
    }
}

public sealed class FakeAccounts(IdentityFakes db) : IAccountStore
{
    public Dictionary<Guid, Account> Rows { get; } = [];

    public Dictionary<Guid, DateTimeOffset> SignIns { get; } = [];

    public Task<Account?> FindByEmailAsync(string normalizedEmail, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Values.SingleOrDefault(a => a.NormalizedEmail == normalizedEmail));

    public Task<Account?> FindByIdAsync(Guid id, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.GetValueOrDefault(id));

    public int Locks { get; private set; }

    public Task<Account?> FindByIdForUpdateAsync(Guid id, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("a row lock needs a transaction");
        db.RowLockHeld = true;
        Locks++;
        return Task.FromResult(Rows.GetValueOrDefault(id));
    }

    public void Add(Account account, DateTimeOffset createdAt) => Rows.Add(account.Id, account);

    public Task ConfirmEmailAsync(Guid id, string newSecurityStamp, bool confirmPassword, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { EmailConfirmed = true, SecurityStamp = newSecurityStamp, PasswordUnconfirmed = Rows[id].PasswordUnconfirmed && !confirmPassword };
        return Task.CompletedTask;
    }

    public Task SetPasswordAsync(Guid id, string passwordHash, string newSecurityStamp, bool confirmEmail, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { PasswordHash = passwordHash, SecurityStamp = newSecurityStamp, EmailConfirmed = Rows[id].EmailConfirmed || confirmEmail, PasswordUnconfirmed = false };
        return Task.CompletedTask;
    }

    public Task RehashPasswordAsync(Guid id, string passwordHash, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { PasswordHash = passwordHash };
        return Task.CompletedTask;
    }

    public Task RecordSignInAsync(Guid id, DateTimeOffset at, CancellationToken cancellationToken)
    {
        SignIns[id] = at;
        _ = db;
        return Task.CompletedTask;
    }

    public Task ChangePasswordAsync(Guid id, string passwordHash, string newSecurityStamp, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { PasswordHash = passwordHash, SecurityStamp = newSecurityStamp };
        return Task.CompletedTask;
    }

    public Task SetLocaleAsync(Guid id, string locale, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { Locale = locale };
        return Task.CompletedTask;
    }

    public Task ChangeEmailAsync(Guid id, string email, string normalizedEmail, string newSecurityStamp, bool confirmPassword, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with
        {
            Email = email,
            NormalizedEmail = normalizedEmail,
            EmailConfirmed = true,
            SecurityStamp = newSecurityStamp,
            PasswordUnconfirmed = Rows[id].PasswordUnconfirmed && !confirmPassword,
        };
        return Task.CompletedTask;
    }

    public Task RevertEmailAsync(Guid id, string email, string normalizedEmail, string newSecurityStamp, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with
        {
            Email = email,
            NormalizedEmail = normalizedEmail,
            EmailConfirmed = true,
            SecurityStamp = newSecurityStamp,
            PasswordHash = null,
            PasswordUnconfirmed = false,
        };
        return Task.CompletedTask;
    }

    public Task DeactivateAsync(Guid id, DateTimeOffset at, DateTimeOffset purgeAfter, string newSecurityStamp, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { DeactivatedAt = at, PurgeAfter = purgeAfter, SecurityStamp = newSecurityStamp };
        return Task.CompletedTask;
    }

    public Task RestoreAsync(Guid id, string passwordHash, string newSecurityStamp, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with
        {
            DeactivatedAt = null,
            PurgeAfter = null,
            PasswordHash = passwordHash,
            SecurityStamp = newSecurityStamp,
            EmailConfirmed = true,
            PasswordUnconfirmed = false,
        };
        return Task.CompletedTask;
    }

    /// <summary>Runs as the next key-share lock is taken (to play a purge that committed just before it).</summary>
    public Action? BeforeKeyShare { get; set; }

    public int KeyShareLocks { get; private set; }

    public Task<bool> LockExistingForKeyShareAsync(Guid id, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("the lock lasts until the writer's transaction ends");
        var before = BeforeKeyShare;
        BeforeKeyShare = null;
        before?.Invoke();
        db.RowLockHeld = true;
        KeyShareLocks++;
        return Task.FromResult(Rows.ContainsKey(id));
    }

    public Task ReactivateAsync(Guid id, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { DeactivatedAt = null, PurgeAfter = null };
        return Task.CompletedTask;
    }
}

public sealed class FakeSessions(IdentityFakes db) : ISessionStore
{
    public Dictionary<Guid, Session> Rows { get; } = [];

    public Task<Session?> FindAsync(Guid sessionId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.GetValueOrDefault(sessionId));

    public Task<Session?> FindActiveAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Values.SingleOrDefault(s => s.UserId == userId && s.DeviceId == deviceId && s.IsActive));

    public Task<bool> IsKnownDeviceAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Values.Any(s => s.UserId == userId && s.DeviceId == deviceId
                                             && (s.IsActive || Kitaab.Domain.Identity.Sessions.EndedNormally(s.EndReason!.Value))));

    public Task<bool> HasEverSignedInOnAsync(Guid userId, Guid deviceId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Values.Any(s => s.UserId == userId && s.DeviceId == deviceId));

    public Task<bool> HasEverSignedInAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Values.Any(s => s.UserId == userId));

    public Task<IReadOnlyList<Session>> ListActiveAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult<IReadOnlyList<Session>>(Rows.Values.Where(s => s.UserId == userId && s.IsActive).ToList());

    public void Add(Session session) => Rows.Add(session.Id, session);

    public Task EndAsync(Guid sessionId, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken)
    {
        if (Rows.TryGetValue(sessionId, out var session) && session.IsActive)
        {
            Rows[sessionId] = session with { EndedAt = at, EndReason = reason };
            db.RefreshTokens.RevokeSession(sessionId, at);
        }

        return Task.CompletedTask;
    }

    public async Task<int> EndAllAsync(Guid userId, Guid? except, SessionEndReason reason, DateTimeOffset at, CancellationToken cancellationToken)
    {
        var ids = Rows.Values.Where(s => s.UserId == userId && s.IsActive && s.Id != except).Select(s => s.Id).ToList();
        foreach (var id in ids)
        {
            await EndAsync(id, reason, at, cancellationToken);
        }

        return ids.Count;
    }

    public Task TouchAsync(Guid sessionId, DateTimeOffset at, CancellationToken cancellationToken)
    {
        Rows[sessionId] = Rows[sessionId] with { LastSeenAt = at };
        return Task.CompletedTask;
    }

    public Dictionary<Guid, int> ReauthFailures { get; } = [];

    public Task<int> RecordReauthFailureAsync(Guid sessionId, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("the count is raised inside the write transaction");
        ReauthFailures[sessionId] = ReauthFailures.GetValueOrDefault(sessionId) + 1;
        return Task.FromResult(ReauthFailures[sessionId]);
    }

    public Task ResetReauthFailuresAsync(Guid sessionId, CancellationToken cancellationToken)
    {
        ReauthFailures.Remove(sessionId);
        return Task.CompletedTask;
    }
}

public sealed class FakeRefreshTokens(IdentityFakes db) : IRefreshTokenStore
{
    public Dictionary<Guid, (RefreshTokenRow Row, byte[] Hash)> Rows { get; } = [];

    public int Locks { get; private set; }

    public Task<RefreshTokenRow?> FindByHashForUpdateAsync(byte[] tokenHash, CancellationToken cancellationToken)
    {
        Locks++;
        return Task.FromResult(Rows.Values.Where(r => r.Hash.SequenceEqual(tokenHash)).Select(r => (RefreshTokenRow?)r.Row).SingleOrDefault());
    }

    public Task<RefreshTokenRow?> FindAsync(Guid id, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.TryGetValue(id, out var row) ? row.Row : null);

    public void Add(Guid id, Guid sessionId, byte[] tokenHash, DateTimeOffset createdAt, DateTimeOffset expiresAt)
    {
        _ = db;
        Rows.Add(id, (new RefreshTokenRow(id, sessionId, expiresAt, null, null, null, null), tokenHash));
    }

    public Task MarkConsumedAsync(Guid id, DateTimeOffset at, Guid successorId, string successorProtected, CancellationToken cancellationToken)
    {
        var (row, hash) = Rows[id];
        Rows[id] = (row with { ConsumedAt = at, SuccessorId = successorId, SuccessorProtected = successorProtected }, hash);
        return Task.CompletedTask;
    }

    public Task ClearPredecessorCopyAsync(Guid successorId, CancellationToken cancellationToken)
    {
        foreach (var id in Rows.Values.Where(r => r.Row.SuccessorId == successorId).Select(r => r.Row.Id).ToList())
        {
            var (row, hash) = Rows[id];
            Rows[id] = (row with { SuccessorProtected = null }, hash);
        }

        return Task.CompletedTask;
    }

    public Task<int> EraseSuccessorCopiesAsync(DateTimeOffset consumedBefore, CancellationToken cancellationToken)
    {
        var ids = Rows.Values.Where(r => r.Row.SuccessorProtected is not null && r.Row.ConsumedAt < consumedBefore).Select(r => r.Row.Id).ToList();
        foreach (var id in ids)
        {
            var (row, hash) = Rows[id];
            Rows[id] = (row with { SuccessorProtected = null }, hash);
        }

        return Task.FromResult(ids.Count);
    }

    public void RevokeSession(Guid sessionId, DateTimeOffset at)
    {
        foreach (var id in Rows.Values.Where(r => r.Row.SessionId == sessionId && r.Row.RevokedAt is null).Select(r => r.Row.Id).ToList())
        {
            var (row, hash) = Rows[id];
            Rows[id] = (row with { RevokedAt = at, SuccessorProtected = null }, hash);
        }
    }

    public RefreshTokenRow RowFor(string token) =>
        Rows.Values.Single(r => r.Hash.SequenceEqual(Kitaab.Application.Identity.RefreshTokens.Hash(token))).Row;
}

/// <summary>"hash:" + password; a hash starting "old:" verifies with SuccessRehashNeeded.</summary>
/// <summary>
/// "hash:" + password; a hash starting "old:" verifies with SuccessRehashNeeded. It fails the test if a
/// transaction is open while it hashes, checks or waits for a slot (owner's 2A review item 3).
/// </summary>
public sealed class FakeHashing(IdentityFakes db) : IPasswordHashing
{
    public int Verifications { get; private set; }

    public int Hashes { get; private set; }

    public int Acquired { get; private set; }

    public bool Busy { get; set; }

    /// <summary>Runs during each <see cref="HashAsync"/> (to let time pass while a hash runs, as PBKDF2 takes ~100 ms).</summary>
    public Action? OnHash { get; set; }

    public static string HashOf(string password) => "hash:" + password;

    public async Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        using var slot = await AcquireAsync(cancellationToken);
        OnHash?.Invoke();
        return slot.Hash(normalizedPassword);
    }

    public Task<IPasswordHashingSlot> AcquireAsync(CancellationToken cancellationToken)
    {
        NoTransaction();
        if (Busy)
        {
            throw new RateLimitedException(TimeSpan.FromSeconds(1), "password_hashing");
        }

        Acquired++;
        return Task.FromResult<IPasswordHashingSlot>(new Slot(this));
    }

    private void NoTransaction() =>
        db.TransactionOpen.ShouldBeFalse("PBKDF2 must never run, or wait for a slot, with a transaction open");

    private sealed class Slot(FakeHashing owner) : IPasswordHashingSlot
    {
        public string Hash(string normalizedPassword)
        {
            owner.NoTransaction();
            owner.Hashes++;
            return HashOf(normalizedPassword);
        }

        public PasswordVerification Verify(string? passwordHash, string normalizedPassword)
        {
            owner.NoTransaction();
            owner.Verifications++;
            return passwordHash switch
            {
                null => PasswordVerification.Failed,
                _ when passwordHash == HashOf(normalizedPassword) => PasswordVerification.Success,
                _ when passwordHash == "old:" + normalizedPassword => PasswordVerification.SuccessRehashNeeded,
                _ => PasswordVerification.Failed,
            };
        }

        public void Dispose()
        {
        }
    }
}

public sealed class FakeBreached : IBreachedPasswords
{
    public HashSet<string> Breached { get; } = new(StringComparer.Ordinal);

    /// <summary>How many times HIBP would have been asked.</summary>
    public int Checks { get; private set; }

    public Task<bool> IsBreachedAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        Checks++;
        return Task.FromResult(Breached.Contains(normalizedPassword));
    }
}

public sealed class FakeEmailHasher : IEmailHasher
{
    public List<string> Hashed { get; } = [];

    public byte[] Hash(string normalizedEmail)
    {
        Hashed.Add(normalizedEmail);
        return SHA256.HashData(Encoding.UTF8.GetBytes(normalizedEmail));
    }
}

/// <summary>The throttle rows; the claim follows the Domain rule and, like the real one, commits on its own.</summary>
public sealed class FakeThrottle(IdentityFakes db) : ILoginThrottleStore
{
    public int Claims { get; private set; }
    public Dictionary<string, LoginThrottleState> Rows { get; } = [];

    public Task<LoginThrottleState?> GetAsync(byte[] emailHash, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.GetValueOrDefault(Convert.ToHexString(emailHash)));

    public Task<LoginThrottleState?> TryClaimAttemptAsync(byte[] emailHash, DateTimeOffset now, bool knownDevice, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeFalse("the claim commits on its own, outside any transaction");
        Claims++;
        var key = Convert.ToHexString(emailHash);
        var state = Rows.GetValueOrDefault(key);
        if (!knownDevice && LoginThrottle.RemainingWait(state, now) > TimeSpan.Zero)
        {
            return Task.FromResult<LoginThrottleState?>(null);
        }

        var claimed = LoginThrottle.RecordFailure(state, now);
        Rows[key] = claimed;
        return Task.FromResult<LoginThrottleState?>(claimed);
    }

    public void Save(byte[] emailHash, LoginThrottleState state) => Rows[Convert.ToHexString(emailHash)] = state;

    public void Save(string email, LoginThrottleState state) =>
        Rows[Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(EmailAddresses.Normalize(email))))] = state;

    public Task ClearAsync(byte[] emailHash, CancellationToken cancellationToken)
    {
        Rows.Remove(Convert.ToHexString(emailHash));
        return Task.CompletedTask;
    }

    public Task<int> PurgeStaleAsync(DateTimeOffset lastFailureBefore, CancellationToken cancellationToken)
    {
        var stale = Rows.Where(r => r.Value.LastFailureAt < lastFailureBefore).Select(r => r.Key).ToList();
        stale.ForEach(k => Rows.Remove(k));
        return Task.FromResult(stale.Count);
    }

    public LoginThrottleState? For(string email) =>
        Rows.GetValueOrDefault(Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(EmailAddresses.Normalize(email)))));
}

public sealed class FakeEmailLimiter : IEmailRateLimiter
{
    public List<string> Acquired { get; } = [];

    public bool Full { get; set; }

    /// <summary>Runs as the limit is taken (to check what has and hasn't happened yet).</summary>
    public Action? OnAcquire { get; set; }

    public void Acquire(byte[] emailHash)
    {
        OnAcquire?.Invoke();
        if (Full)
        {
            throw new RateLimitedException(TimeSpan.FromMinutes(20), "account_emails_per_address");
        }

        Acquired.Add(Convert.ToHexString(emailHash));
    }
}

public sealed class FakeAccessTokens : IAccessTokenIssuer
{
    public IssuedToken Issue(Guid userId, Guid sessionId, DateTimeOffset now) =>
        new($"access:{userId:N}:{sessionId:N}:{now.ToUnixTimeSeconds()}", now + Kitaab.Domain.Identity.Sessions.AccessTokenLifetime);
}

public sealed class FakeProtector : IRefreshSuccessorProtector
{
    public bool Broken { get; set; }

    public string Protect(string refreshToken) => "protected:" + refreshToken;

    public string? Unprotect(string protectedToken) =>
        !Broken && protectedToken.StartsWith("protected:", StringComparison.Ordinal) ? protectedToken["protected:".Length..] : null;
}

public sealed class FakeLinkTokens : IEmailLinkTokens
{
    private readonly Dictionary<string, (EmailLinkKind Kind, EmailLinkPayload Payload)> _issued = [];

    public string Create(EmailLinkKind kind, Guid userId, byte[] binding, DateTimeOffset expiresAt)
    {
        var token = "link-" + _issued.Count;
        _issued[token] = (kind, new EmailLinkPayload(userId, binding, expiresAt));
        return token;
    }

    public EmailLinkPayload? Read(EmailLinkKind kind, string token) =>
        _issued.TryGetValue(token, out var issued) && issued.Kind == kind ? issued.Payload : null;
}

public sealed class FakeOutbox : IOutbox
{
    public List<EmailMessage> Messages { get; } = [];

    public void Add(EmailMessage message) => Messages.Add(message);
}

public sealed class FakeAudit : IAuditLog
{
    public List<AuditEvent> Events { get; } = [];

    public void Add(AuditEvent auditEvent, DateTimeOffset at) => Events.Add(auditEvent);

    public IEnumerable<string> Types => Events.Select(e => e.EventType);
}

/// <summary>One row of identity.user_logins.</summary>
public sealed record FakeLogin(Guid UserId, string Provider, string Key, bool InboxProven, string? DisplayName = null);

public sealed class FakeExternalLogins : IExternalLoginStore
{
    public List<FakeLogin> Rows { get; } = [];

    public Task<Guid?> FindUserAsync(string provider, string providerKey, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Where(r => r.Provider == provider && r.Key == providerKey).Select(r => (Guid?)r.UserId).SingleOrDefault());

    public Task<IReadOnlyList<string>> ListProvidersAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult<IReadOnlyList<string>>(Rows.Where(r => r.UserId == userId).Select(r => r.Provider).Distinct().ToList());

    public Task<bool> IsLinkedAsync(Guid userId, string provider, string providerKey, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Any(r => r.UserId == userId && r.Provider == provider && r.Key == providerKey));

    public Task<IReadOnlyList<ExternalLogin>> ListAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult<IReadOnlyList<ExternalLogin>>(Rows.Where(r => r.UserId == userId).Select(ToLogin).ToList());

    public void Add(Guid userId, string provider, string providerKey, bool inboxProven, string? displayName = null) =>
        Rows.Add(new FakeLogin(userId, provider, providerKey, inboxProven, displayName));

    public Task<int> RemoveProviderAsync(Guid userId, string provider, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.RemoveAll(r => r.UserId == userId && r.Provider == provider));

    private static ExternalLogin ToLogin(FakeLogin row) => new(row.Provider, row.DisplayName, row.InboxProven);

    public Task<bool> HasUnprovenAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.Any(r => r.UserId == userId && !r.InboxProven));

    public Task MarkInboxProvenAsync(Guid userId, CancellationToken cancellationToken)
    {
        for (var i = 0; i < Rows.Count; i++)
        {
            if (Rows[i].UserId == userId)
            {
                Rows[i] = Rows[i] with { InboxProven = true };
            }
        }

        return Task.CompletedTask;
    }

    public Task<int> MarkInboxUnprovenAsync(Guid userId, CancellationToken cancellationToken)
    {
        var count = 0;
        for (var i = 0; i < Rows.Count; i++)
        {
            if (Rows[i].UserId == userId && Rows[i].InboxProven)
            {
                Rows[i] = Rows[i] with { InboxProven = false };
                count++;
            }
        }

        return Task.FromResult(count);
    }

    public Task<IReadOnlyList<ExternalLogin>> RemoveUnprovenAsync(Guid userId, CancellationToken cancellationToken)
    {
        var removed = Rows.Where(r => r.UserId == userId && !r.InboxProven).Select(ToLogin).ToList();
        Rows.RemoveAll(r => r.UserId == userId && !r.InboxProven);
        return Task.FromResult<IReadOnlyList<ExternalLogin>>(removed);
    }

    public Task<int> RemoveAllAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.RemoveAll(r => r.UserId == userId));
}

public sealed class FakeEntitlements : Kitaab.Application.Entitlements.IEntitlementStore, Kitaab.Application.Entitlements.Contracts.IDefaultPlanAssignment
{
    public List<Guid> Assigned { get; } = [];

    public void AssignDefault(Guid userId, DateTimeOffset at) => Assigned.Add(userId);

    public Task<string?> FindPlanAsync(Guid userId, DateTimeOffset now, CancellationToken cancellationToken) =>
        Task.FromResult(Assigned.Contains(userId) ? "free" : null);

    public Task<Kitaab.Application.Entitlements.EntitlementsDto> GetPlanAsync(string? planCode, CancellationToken cancellationToken) =>
        Task.FromResult(new Kitaab.Application.Entitlements.EntitlementsDto(planCode ?? "free", new Dictionary<string, bool>(), new Dictionary<string, int>()));
}

/// <summary>A Google validator that accepts "google:{sub}:{email}" or "google:{sub}:{email}:{hd}" and rejects everything else as Google would.</summary>
public sealed class FakeGoogle : IGoogleIdTokenValidator
{
    public bool Down { get; set; }

    public int Validations { get; private set; }

    public static string Token(string subject, string email, string? hostedDomain = null) =>
        hostedDomain is null ? $"google:{subject}:{email}" : $"google:{subject}:{email}:{hostedDomain}";

    public Task<GoogleIdentity> ValidateAsync(string idToken, CancellationToken cancellationToken)
    {
        Validations++;
        if (Down)
        {
            throw new ServiceUnavailableException(AuthCodes.ProviderUnavailable, TimeSpan.FromSeconds(30));
        }

        var parts = idToken.Split(':');
        return parts switch
        {
            ["google", var subject, var email] => Task.FromResult(new GoogleIdentity(subject, email)),
            ["google", var subject, var email, var hd] => Task.FromResult(new GoogleIdentity(subject, email, hd)),
            _ => throw new AuthenticationFailedException(AuthCodes.SocialTokenInvalid),
        };
    }
}

/// <summary>reauthTokens as "reauth-{n}"; each one's grant is kept so tests can expire or tamper with it.</summary>
public sealed class FakeReauthTokens : IReauthTokens
{
    public Dictionary<string, ReauthGrant> Issued { get; } = new(StringComparer.Ordinal);

    public IssuedToken Issue(Guid userId, Guid sessionId, ReauthPurpose purpose, DateTimeOffset now)
    {
        var token = "reauth-" + Issued.Count;
        var expiresAt = now + Reauth.TokenLifetime;
        Issued[token] = new ReauthGrant(userId, sessionId, purpose, Guid.CreateVersion7(now), expiresAt);
        return new IssuedToken(token, expiresAt);
    }

    public Task<ReauthGrant?> ReadAsync(string token, CancellationToken cancellationToken) =>
        Task.FromResult(Issued.TryGetValue(token, out var grant) ? grant : null);
}

/// <summary>Used jtis; a use is only recorded inside a transaction, and is undone if it rolls back.</summary>
public sealed class FakeUsedReauthTokens(IdentityFakes db) : IUsedReauthTokens
{
    public HashSet<Guid> Used { get; } = [];

    public Task<bool> TryConsumeAsync(ReauthGrant grant, DateTimeOffset usedAt, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("a reauthToken is spent in the transaction of the action it authorizes");
        return Task.FromResult(Used.Add(grant.Jti));
    }

    public Task<bool> IsUsedAsync(Guid jti, CancellationToken cancellationToken) => Task.FromResult(Used.Contains(jti));
}

public sealed class FakeEmailChanges : IEmailChangeStore
{
    public Dictionary<Guid, EmailChangeRequest> Requests { get; } = [];

    public List<EmailChangeRecord> Changes { get; } = [];

    public Task<EmailChangeRequest?> FindRequestAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult(Requests.GetValueOrDefault(userId));

    public Task ReplaceRequestAsync(EmailChangeRequest request, CancellationToken cancellationToken)
    {
        Requests[request.UserId] = request;
        return Task.CompletedTask;
    }

    public Task DeleteRequestAsync(Guid userId, CancellationToken cancellationToken)
    {
        Requests.Remove(userId);
        return Task.CompletedTask;
    }

    public void AddChange(EmailChangeRecord change) => Changes.Add(change);

    public Task<EmailChangeRecord?> FindChangeAsync(Guid changeId, CancellationToken cancellationToken) =>
        Task.FromResult(Changes.SingleOrDefault(c => c.Id == changeId));

    public Task<IReadOnlyList<EmailChangeRecord>> ListChangesAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult<IReadOnlyList<EmailChangeRecord>>(Changes.Where(c => c.UserId == userId).ToList());

    public Task DeleteChangesAsync(Guid userId, CancellationToken cancellationToken)
    {
        Changes.RemoveAll(c => c.UserId == userId);
        return Task.CompletedTask;
    }

    public Task<bool> IsReservedForAnotherAsync(string normalizedEmail, Guid? exceptUserId, DateTimeOffset now, CancellationToken cancellationToken) =>
        Task.FromResult(Changes.Any(c => c.OldNormalizedEmail == normalizedEmail && c.ExpiresAt > now && c.UserId != exceptUserId));
}

/// <summary>
/// Records the addresses locked. A lock only makes sense inside a transaction, and must come before the
/// transaction's account row lock (the one lock order, IAddressLocks): a handler that takes it after fails its test.
/// </summary>
public sealed class FakeAddressLocks(IdentityFakes db) : IAddressLocks
{
    public List<string> Locked { get; } = [];

    /// <summary>Runs once while the next lock is waited for (to make a concurrent request's write appear, as the database would).</summary>
    public Action? WhileWaiting { get; set; }

    public Task LockAsync(IEnumerable<string> normalizedEmails, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("an address lock lasts until the transaction ends");
        db.RowLockHeld.ShouldBeFalse("address locks come before the account row lock (IAddressLocks), or two transactions can deadlock");
        Locked.AddRange(normalizedEmails);
        var waiting = WhileWaiting;
        WhileWaiting = null;
        waiting?.Invoke();
        return Task.CompletedTask;
    }
}

/// <summary>
/// The purge's store over the shared fakes. <see cref="HeldByAnother"/> plays a row another transaction has locked
/// (SKIP LOCKED passes it by). Deleting the account removes what the database's cascade would.
/// </summary>
public sealed class FakeAccountPurgeStore(IdentityFakes db) : IAccountPurgeStore
{
    public HashSet<Guid> HeldByAnother { get; } = [];

    /// <summary>Every cursor <see cref="ListDueAsync"/> was called with, in order.</summary>
    public List<PurgeCandidate?> Cursors { get; } = [];

    public Task<IReadOnlyList<PurgeCandidate>> ListDueAsync(DateTimeOffset now, PurgeCandidate? after, int limit, CancellationToken cancellationToken)
    {
        Cursors.Add(after);
        IReadOnlyList<PurgeCandidate> due =
        [
            .. db.Accounts.Rows.Values
                .Where(a => AccountDeletion.IsDue(a.DeactivatedAt, a.PurgeAfter, now))
                .Select(a => new PurgeCandidate(a.Id, a.PurgeAfter!.Value))
                .Where(c => after is null || c.PurgeAfter > after.PurgeAfter || (c.PurgeAfter == after.PurgeAfter && c.Id.CompareTo(after.Id) > 0))
                .OrderBy(c => c.PurgeAfter).ThenBy(c => c.Id)
                .Take(limit),
        ];
        return Task.FromResult(due);
    }

    public Task<Account?> LockDueAsync(Guid id, DateTimeOffset now, CancellationToken cancellationToken)
    {
        db.TransactionOpen.ShouldBeTrue("the row lock lasts until the account's transaction ends");
        if (HeldByAnother.Contains(id) || db.Accounts.Rows.GetValueOrDefault(id) is not { } account
            || !AccountDeletion.IsDue(account.DeactivatedAt, account.PurgeAfter, now))
        {
            return Task.FromResult<Account?>(null);
        }

        db.RowLockHeld = true;
        return Task.FromResult<Account?>(account);
    }

    public Task<int> PseudonymizeAuditAsync(Guid userId, Guid pseudonym, CancellationToken cancellationToken)
    {
        var id = userId.ToString("D");
        var changed = 0;
        for (var i = 0; i < db.Audit.Events.Count; i++)
        {
            var e = db.Audit.Events[i];
            if (e.ActorId != userId && e.TargetId != userId && !(e.Details.TryGetValue("user_id", out var named) && named == id))
            {
                continue;
            }

            db.Audit.Events[i] = e with
            {
                ActorId = e.ActorId == userId ? pseudonym : e.ActorId,
                TargetId = e.TargetId == userId ? pseudonym : e.TargetId,
                Details = e.Details.ToDictionary(p => p.Key, p => p.Value.Replace(id, pseudonym.ToString("D"), StringComparison.Ordinal), StringComparer.Ordinal),
            };
            changed++;
        }

        return Task.FromResult(changed);
    }

    public Task<int> DeleteOutboxAsync(Guid userId, CancellationToken cancellationToken) =>
        Task.FromResult(db.Outbox.Messages.RemoveAll(m => m.UserId == userId));

    public Task DeleteAccountAsync(Guid userId, CancellationToken cancellationToken)
    {
        db.Accounts.Rows.Remove(userId);
        foreach (var session in db.Sessions.Rows.Values.Where(s => s.UserId == userId).ToList())
        {
            db.Sessions.Rows.Remove(session.Id);
            foreach (var token in db.RefreshTokens.Rows.Where(t => t.Value.Row.SessionId == session.Id).Select(t => t.Key).ToList())
            {
                db.RefreshTokens.Rows.Remove(token);
            }
        }

        db.Logins.Rows.RemoveAll(l => l.UserId == userId);
        db.Entitlements.Assigned.RemoveAll(u => u == userId);
        db.EmailChanges.Requests.Remove(userId);
        db.EmailChanges.Changes.RemoveAll(c => c.UserId == userId);
        return Task.CompletedTask;
    }
}

/// <summary>Records each retention cutoff and answers a fixed count per kind.</summary>
public sealed class FakeRetentionStore(IdentityFakes db) : IRetentionStore
{
    public Dictionary<string, DateTimeOffset> Cutoffs { get; } = new(StringComparer.Ordinal);

    public Task<int> DeleteAuditEventsBeforeAsync(DateTimeOffset occurredBefore, CancellationToken cancellationToken) => Record("audit", occurredBefore, 1);

    public Task<int> DeleteProcessedOutboxBeforeAsync(DateTimeOffset processedBefore, CancellationToken cancellationToken) => Record("outbox", processedBefore, 2);

    public Task<int> DeleteRefreshTokensExpiredBeforeAsync(DateTimeOffset expiredBefore, CancellationToken cancellationToken) => Record("refresh", expiredBefore, 3);

    public Task<int> DeleteExpiredEmailChangeRequestsAsync(DateTimeOffset now, CancellationToken cancellationToken) => Record("requests", now, 4);

    public Task<int> DeleteExpiredEmailChangesAsync(DateTimeOffset now, CancellationToken cancellationToken) => Record("changes", now, 5);

    public Task<int> DeleteExpiredUsedReauthTokensAsync(DateTimeOffset now, CancellationToken cancellationToken) => Record("reauth", now, 6);

    private Task<int> Record(string kind, DateTimeOffset cutoff, int count)
    {
        db.TransactionOpen.ShouldBeTrue("each delete runs in its own transaction");
        Cutoffs[kind] = cutoff;
        return Task.FromResult(count);
    }
}
