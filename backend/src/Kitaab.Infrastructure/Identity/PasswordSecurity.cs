using System.Diagnostics.Metrics;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Threading.RateLimiting;
using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Persistence.Identity;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using AppPasswordVerification = Kitaab.Application.Identity.PasswordVerification;

namespace Kitaab.Infrastructure.Identity;

/// <summary>Kitaab's own metrics (PLAN §10.4): counts only, labelled with classes, never an address or email.</summary>
public sealed class KitaabMetrics : IDisposable
{
    public const string MeterName = "Kitaab";

    private readonly Meter _meter = new(MeterName);

    public KitaabMetrics()
    {
        RateLimited = _meter.CreateCounter<long>("kitaab.rate_limited", description: "429 responses, by rate-limit class");
        HibpUnavailable = _meter.CreateCounter<long>("kitaab.hibp.unavailable", description: "Breach checks skipped because HIBP couldn't be reached");
        GoogleTokenRejected = _meter.CreateCounter<long>("kitaab.google.token_rejected", description: "Google ID tokens refused, by reason");
    }

    public Counter<long> RateLimited { get; }

    public Counter<long> HibpUnavailable { get; }

    public Counter<long> GoogleTokenRejected { get; }

    public void CountRateLimited(string limitClass) =>
        RateLimited.Add(1, new KeyValuePair<string, object?>("class", limitClass));

    /// <summary>One refused Google ID token; the label is a fixed reason (iss, aud, azp, …), never a claim's value.</summary>
    public void CountGoogleTokenRejected(string reason) =>
        GoogleTokenRejected.Add(1, new KeyValuePair<string, object?>("reason", reason));

    public void Dispose() => _meter.Dispose();
}

/// <summary>
/// Identity's PBKDF2 hasher (V3: HMAC-SHA512, 210,000 iterations) behind one concurrency limit (PLAN
/// §10.2). Every hash and check, including the dummy check for an unknown email, takes a slot; a request
/// that can't get one within the queue timeout gets a 429, so a burst can't starve other requests.
/// </summary>
internal sealed partial class PasswordHashing : IPasswordHashing, IDisposable
{
    public const int Iterations = 210_000;
    public const string LimitClass = "password_hashing";

    private static readonly User Nobody = new();
    private readonly PasswordHasher<User> _hasher;
    private readonly SemaphoreSlim _slots;
    private readonly TimeSpan _queueTimeout;
    private readonly string _dummyHash;

    public PasswordHashing(IOptions<IdentitySecurityOptions> options)
    {
        ArgumentNullException.ThrowIfNull(options);
        _hasher = new PasswordHasher<User>(Options.Create(new PasswordHasherOptions
        {
            CompatibilityMode = PasswordHasherCompatibilityMode.IdentityV3,
            IterationCount = Iterations,
        }));
        var concurrency = options.Value.MaxConcurrentHashes > 0 ? options.Value.MaxConcurrentHashes : Environment.ProcessorCount;
        _slots = new SemaphoreSlim(concurrency, concurrency);
        _queueTimeout = options.Value.HashQueueTimeout;

        // A real hash of a random password with the same parameters, so checking it costs what a real
        // check costs and never succeeds.
        _dummyHash = _hasher.HashPassword(Nobody, Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)));
    }

    public async Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        using var slot = await AcquireAsync(cancellationToken).ConfigureAwait(false);
        return slot.Hash(normalizedPassword);
    }

    public async Task<IPasswordHashingSlot> AcquireAsync(CancellationToken cancellationToken)
    {
        if (!await _slots.WaitAsync(_queueTimeout, cancellationToken).ConfigureAwait(false))
        {
            throw new RateLimitedException(TimeSpan.FromSeconds(1), LimitClass);
        }

        return new Slot(this);
    }

    public void Dispose() => _slots.Dispose();

    /// <summary>A held slot; disposing it frees the slot, once.</summary>
    private sealed class Slot(PasswordHashing owner) : IPasswordHashingSlot
    {
        private int _released;

        public string Hash(string normalizedPassword)
        {
            ObjectDisposedException.ThrowIf(Volatile.Read(ref _released) != 0, this);
            return owner._hasher.HashPassword(Nobody, normalizedPassword);
        }

        public AppPasswordVerification Verify(string? passwordHash, string normalizedPassword)
        {
            ObjectDisposedException.ThrowIf(Volatile.Read(ref _released) != 0, this);

            // With no hash, the dummy is checked so the time is the same, and the answer is always Failed.
            var result = owner._hasher.VerifyHashedPassword(Nobody, passwordHash ?? owner._dummyHash, normalizedPassword);
            if (passwordHash is null)
            {
                return AppPasswordVerification.Failed;
            }

            return result switch
            {
                PasswordVerificationResult.Success => AppPasswordVerification.Success,
                PasswordVerificationResult.SuccessRehashNeeded => AppPasswordVerification.SuccessRehashNeeded,
                _ => AppPasswordVerification.Failed,
            };
        }

        public void Dispose()
        {
            if (Interlocked.Exchange(ref _released, 1) == 0)
            {
                owner._slots.Release();
            }
        }
    }
}

/// <summary>HMAC-SHA256 of a normalized email under the Identity:EmailHashKey secret (PLAN §10.2).</summary>
internal sealed class EmailHasher(IOptions<IdentitySecurityOptions> options) : IEmailHasher
{
    private readonly byte[] _key = Convert.FromBase64String(options.Value.EmailHashKey);

    public byte[] Hash(string normalizedEmail) => HMACSHA256.HashData(_key, Encoding.UTF8.GetBytes(normalizedEmail));
}

/// <summary>
/// The account-email limit per address (PLAN §10.4), in memory per API instance. Keyed by the email's
/// HMAC, so new and existing addresses are limited alike.
/// </summary>
internal sealed class EmailRateLimiter : IEmailRateLimiter, IDisposable
{
    public const string LimitClass = "account_emails_per_address";

    private readonly PartitionedRateLimiter<string> _limiter;

    public EmailRateLimiter(IOptions<IdentitySecurityOptions> options)
    {
        ArgumentNullException.ThrowIfNull(options);
        var permits = options.Value.AccountEmailsPerAddressPerHour;
        _limiter = PartitionedRateLimiter.Create<string, string>(key => RateLimitPartition.GetFixedWindowLimiter(
            key,
            _ => new FixedWindowRateLimiterOptions { PermitLimit = permits, Window = TimeSpan.FromHours(1), QueueLimit = 0 }));
    }

    public void Acquire(byte[] emailHash)
    {
        using var lease = _limiter.AttemptAcquire(Convert.ToHexString(emailHash));
        if (!lease.IsAcquired)
        {
            throw new RateLimitedException(lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter) ? retryAfter : TimeSpan.FromHours(1), LimitClass);
        }
    }

    public void Dispose() => _limiter.Dispose();
}

/// <summary>
/// Register's own per-address email budget (PLAN §10.4; owner, 2B2), in memory per API instance, keyed by the
/// email's HMAC like <see cref="EmailRateLimiter"/> but a separate limiter, so it shares nothing with forgot,
/// resend, email change or Google. Running out only stops register's emails: it never throws.
/// </summary>
internal sealed class RegisterEmailBudget : IRegisterEmailBudget, IDisposable
{
    private readonly PartitionedRateLimiter<string> _limiter;

    public RegisterEmailBudget(IOptions<IdentitySecurityOptions> options)
    {
        ArgumentNullException.ThrowIfNull(options);
        var permits = options.Value.RegisterEmailsPerAddressPerHour;
        _limiter = PartitionedRateLimiter.Create<string, string>(key => RateLimitPartition.GetFixedWindowLimiter(
            key,
            _ => new FixedWindowRateLimiterOptions { PermitLimit = permits, Window = TimeSpan.FromHours(1), QueueLimit = 0 }));
    }

    public bool TryAcquire(byte[] emailHash)
    {
        using var lease = _limiter.AttemptAcquire(Convert.ToHexString(emailHash));
        return lease.IsAcquired;
    }

    public void Dispose() => _limiter.Dispose();
}

/// <summary>Marks for outgoing HTTP requests.</summary>
public static class OutboundRequests
{
    /// <summary>Tells the HttpClient tracing filter (ObservabilitySetup) to record no span for the request.</summary>
    public static readonly HttpRequestOptionsKey<bool> Untraced = new("kitaab.untraced");
}

/// <summary>
/// The Have I Been Pwned range API (PLAN §10.2, §21.2): only the first 5 hex characters of the SHA-1
/// leave the server, with padding. Fails open: an outage, a timeout or a bad answer accepts the password,
/// with a warning that says nothing about it and a metric. The client has no request logging and no
/// trace spans (<see cref="OutboundRequests.Untraced"/>), so the prefix appears nowhere.
/// </summary>
internal sealed partial class HibpBreachedPasswords(
    HttpClient http,
    IOptions<HibpOptions> options,
    KitaabMetrics metrics,
    ILogger<HibpBreachedPasswords> logger) : IBreachedPasswords
{
    /// <summary>Two attempts of at most a second each: the check never adds more than about 2 s.</summary>
    public static readonly TimeSpan AttemptTimeout = TimeSpan.FromSeconds(1);

    private const int Attempts = 2;

    public async Task<bool> IsBreachedAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        if (!options.Value.Enabled)
        {
            return false;
        }

#pragma warning disable CA5350 // SHA-1 is the HIBP range API's protocol (PLAN §21.2), not our protection: only a 5-character prefix leaves the server, and passwords are stored with PBKDF2.
        var hash = Convert.ToHexString(SHA1.HashData(Encoding.UTF8.GetBytes(normalizedPassword)));
#pragma warning restore CA5350
        var reason = "no attempt";
        for (var attempt = 1; attempt <= Attempts; attempt++)
        {
            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
            timeout.CancelAfter(AttemptTimeout);
            try
            {
                return await FindAsync(hash[..5], hash[5..], timeout.Token).ConfigureAwait(false);
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
            {
                throw;
            }
            catch (OperationCanceledException)
            {
                reason = "timeout";
            }
            catch (HttpRequestException exception)
            {
                reason = exception.StatusCode is { } status ? $"status {(int)status}" : "connection";
            }
        }

        metrics.HibpUnavailable.Add(1);
        LogUnavailable(logger, reason);
        return false;
    }

    private async Task<bool> FindAsync(string prefix, string suffix, CancellationToken cancellationToken)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, new Uri(new Uri(options.Value.BaseUrl), "range/" + prefix));
        request.Headers.Add("Add-Padding", "true");
        request.Options.Set(OutboundRequests.Untraced, true);
        using var response = await http.SendAsync(request, HttpCompletionOption.ResponseContentRead, cancellationToken).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();

        var body = await response.Content.ReadAsStringAsync(cancellationToken).ConfigureAwait(false);
        foreach (var line in body.AsSpan().EnumerateLines())
        {
            var colon = line.IndexOf(':');
            if (colon == 35 && line[..colon].Equals(suffix, StringComparison.OrdinalIgnoreCase)
                && long.TryParse(line[(colon + 1)..].Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out var count))
            {
                return count > 0; // padded lines have count 0
            }
        }

        return false;
    }

    [LoggerMessage(EventId = 2101, EventName = "hibp_unavailable", Level = LogLevel.Warning,
        Message = "The breached-password check was skipped: HIBP couldn't be reached ({Reason}). The password was accepted (fail-open).")]
    private static partial void LogUnavailable(ILogger logger, string reason);
}
