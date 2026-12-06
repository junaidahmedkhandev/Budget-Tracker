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
    }

    public FakeTimeProvider Time { get; } = new(Start);

    public FakeAccounts Accounts { get; }

    public FakeSessions Sessions { get; }

    public FakeRefreshTokens RefreshTokens { get; }

    public FakeHashing Hashing { get; } = new();

    public FakeBreached Breached { get; } = new();

    public FakeEmailHasher EmailHasher { get; } = new();

    public FakeThrottle Throttle { get; } = new();

    public FakeEmailLimiter EmailLimiter { get; } = new();

    public FakeAccessTokens AccessTokens { get; } = new();

    public FakeProtector Protector { get; } = new();

    public FakeLinkTokens LinkTokens { get; } = new();

    public FakeOutbox Outbox { get; } = new();

    public FakeAudit Audit { get; } = new();

    public int Commits { get; private set; }

    /// <summary>Snapshots taken at Begin, restored if the transaction ends without a commit.</summary>
    private Action? _rollback;

    public Task<IUnitOfWorkTransaction> BeginAsync(CancellationToken cancellationToken)
    {
        var accounts = Accounts.Rows.ToDictionary();
        var sessions = Sessions.Rows.ToDictionary();
        var tokens = RefreshTokens.Rows.ToDictionary();
        var throttle = Throttle.Rows.ToDictionary();
        var outbox = Outbox.Messages.ToList();
        var audit = Audit.Events.ToList();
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
        };
        return Task.FromResult<IUnitOfWorkTransaction>(new Transaction(this));
    }

    public RegisterHandler Register() =>
        new(this, Accounts, Hashing, Breached, EmailHasher, EmailLimiter, Outbox, Audit, Time);

    public LoginHandler Login() =>
        new(this, Accounts, Sessions, RefreshTokens, Hashing, EmailHasher, Throttle, AccessTokens, Outbox, Audit, Time);

    public RefreshHandler Refresh() =>
        new(this, Accounts, Sessions, RefreshTokens, Protector, AccessTokens, Audit, Time);

    /// <summary>A verified account with the password "correct horse 42" (already hashed by the fake).</summary>
    public Account AddAccount(string email = "ali@example.com", bool confirmed = true, string? password = "correct horse 42", DateTimeOffset? deactivatedAt = null)
    {
        var account = new Account(
            Guid.CreateVersion7(Time.GetUtcNow()), email, EmailAddresses.Normalize(email), confirmed,
            password is null ? null : FakeHashing.HashOf(password), SecurityStamps.Create(), "en", deactivatedAt);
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
            _committed = true;
            owner.Commits++;
            return Task.CompletedTask;
        }

        public ValueTask DisposeAsync()
        {
            if (!_committed)
            {
                owner._rollback?.Invoke();
            }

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

    public void Add(Account account, DateTimeOffset createdAt) => Rows.Add(account.Id, account);

    public Task ConfirmEmailAsync(Guid id, string newSecurityStamp, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { EmailConfirmed = true, SecurityStamp = newSecurityStamp };
        return Task.CompletedTask;
    }

    public Task SetPasswordAsync(Guid id, string passwordHash, string newSecurityStamp, bool confirmEmail, CancellationToken cancellationToken)
    {
        Rows[id] = Rows[id] with { PasswordHash = passwordHash, SecurityStamp = newSecurityStamp, EmailConfirmed = Rows[id].EmailConfirmed || confirmEmail };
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
public sealed class FakeHashing : IPasswordHashing
{
    public int Verifications { get; private set; }

    public int Hashes { get; private set; }

    public bool Busy { get; set; }

    public static string HashOf(string password) => "hash:" + password;

    public Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        ThrowIfBusy();
        Hashes++;
        return Task.FromResult(HashOf(normalizedPassword));
    }

    public Task<PasswordVerification> VerifyAsync(string? passwordHash, string normalizedPassword, CancellationToken cancellationToken)
    {
        ThrowIfBusy();
        Verifications++;
        var result = passwordHash switch
        {
            null => PasswordVerification.Failed,
            _ when passwordHash == HashOf(normalizedPassword) => PasswordVerification.Success,
            _ when passwordHash == "old:" + normalizedPassword => PasswordVerification.SuccessRehashNeeded,
            _ => PasswordVerification.Failed,
        };
        return Task.FromResult(result);
    }

    private void ThrowIfBusy()
    {
        if (Busy)
        {
            throw new RateLimitedException(TimeSpan.FromSeconds(1), "password_hashing");
        }
    }
}

public sealed class FakeBreached : IBreachedPasswords
{
    public HashSet<string> Breached { get; } = new(StringComparer.Ordinal);

    public Task<bool> IsBreachedAsync(string normalizedPassword, CancellationToken cancellationToken) =>
        Task.FromResult(Breached.Contains(normalizedPassword));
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

public sealed class FakeThrottle : ILoginThrottleStore
{
    public Dictionary<string, LoginThrottleState> Rows { get; } = [];

    public Task<LoginThrottleState?> GetAsync(byte[] emailHash, CancellationToken cancellationToken) =>
        Task.FromResult(Rows.GetValueOrDefault(Convert.ToHexString(emailHash)));

    public Task SaveAsync(byte[] emailHash, LoginThrottleState state, CancellationToken cancellationToken)
    {
        Rows[Convert.ToHexString(emailHash)] = state;
        return Task.CompletedTask;
    }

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

    public void Acquire(byte[] emailHash)
    {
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
