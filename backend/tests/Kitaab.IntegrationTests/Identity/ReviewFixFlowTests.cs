using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kitaab.Application.Identity;
using Kitaab.Domain.Identity;
using Kitaab.Infrastructure.Identity;
using Kitaab.Infrastructure.Persistence;
using Kitaab.IntegrationTests.TestServices;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;

namespace Kitaab.IntegrationTests.Identity;

/// <summary>The owner's review of 2A (65e9373) on PostgreSQL and Mailpit: items 1, 2, 3, 6, 8, 10 and 11.</summary>
public sealed class ReviewFixFlowTests(PostgresServer postgres, MailServer mail)
{
    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    private static string NewEmail(string name = "victim") => $"{name}.{Guid.CreateVersion7():N}@example.com";

    private static async Task<HttpStatusCode> RegisterAsync(IdentityHost host, string email, string password) =>
        (await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/register", new { email, password, locale = "en" }, Cancel)).StatusCode;

    private static async Task<bool> PasswordUnconfirmedAsync(IdentityHost host)
    {
        await using var db = host.Database();
        return (await db.Users.AsNoTracking().SingleAsync(Cancel)).PasswordUnconfirmed;
    }

    // Item 1 and 10.

    [Fact]
    public async Task An_attacker_who_registers_first_loses_the_account_when_the_owner_signs_up()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        const string AttackerPassword = "the attacker's password 1";
        (await RegisterAsync(host, email, AttackerPassword)).ShouldBe(HttpStatusCode.Accepted);
        var attackerDevice = Guid.CreateVersion7();
        var attacker = await host.LoginAsync(attackerDevice, email, AttackerPassword);
        (await PasswordUnconfirmedAsync(host)).ShouldBeTrue();

        // The owner signs up with the same address: same 202, and a finish-sign-up email, not a verify link.
        (await RegisterAsync(host, email, "the owner's password 22")).ShouldBe(HttpStatusCode.Accepted);
        await host.DispatchOutboxAsync();
        var subjects = (await mail.WaitForAsync(email, 2, Cancel)).Select(m => m.Subject).ToList();
        subjects.ShouldContain("Finish signing up for Budget Tracker");
        subjects.Count(s => s.StartsWith("Confirm your email", StringComparison.Ordinal)).ShouldBe(1, "only the attacker's own registration sent a verify link");

        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "the owner's password 22" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await IdentityFlowTests.ShouldBeProblemAsync(
            await host.Authorized(attackerDevice, attacker.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel),
            HttpStatusCode.Unauthorized, "auth_session_revoked");
        var refresh = await host.App(attackerDevice).PostAsJsonAsync(
            "/v1/auth/refresh", new { refreshToken = attacker.GetProperty("refreshToken").GetString(), deviceId = attackerDevice }, Cancel);
        refresh.StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        (await PasswordUnconfirmedAsync(host)).ShouldBeFalse();
        (await host.LoginResponseAsync(attackerDevice, email, AttackerPassword)).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task A_verify_without_a_token_verifies_the_address_but_leaves_the_password_unconfirmed()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();
        await RegisterAsync(host, email, IdentityHost.Password);
        var device = Guid.CreateVersion7();
        var attacker = await host.LoginAsync(device, email);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "verify-email");

        // The website: no token.
        (await host.Browser().PostAsJsonAsync("/v1/auth/email/verify", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await using var db = host.Database();
        var user = await db.Users.AsNoTracking().SingleAsync(Cancel);
        user.EmailConfirmed.ShouldBeTrue();
        user.PasswordUnconfirmed.ShouldBeTrue("the state 2B must refuse to link Google to");
        (await host.Authorized(device, attacker.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    [Fact]
    public async Task A_verify_signed_in_to_the_same_account_confirms_the_password()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("owner");
        await RegisterAsync(host, email, IdentityHost.Password);
        var device = Guid.CreateVersion7();
        var signedIn = host.Authorized(device, (await host.LoginAsync(device, email)).GetProperty("accessToken").GetString()!);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "verify-email");

        (await signedIn.PostAsJsonAsync("/v1/auth/email/verify", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        (await PasswordUnconfirmedAsync(host)).ShouldBeFalse();
    }

    [Fact]
    public async Task A_verify_signed_in_as_another_account_or_with_a_bad_token_leaves_the_password_unconfirmed_and_is_never_a_401()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var other = NewEmail("other");
        await host.CreateVerifiedAccountAsync(mail, other);
        var otherDevice = Guid.CreateVersion7();
        var otherClient = host.Authorized(otherDevice, (await host.LoginAsync(otherDevice, other)).GetProperty("accessToken").GetString()!);
        var email = NewEmail();
        await RegisterAsync(host, email, IdentityHost.Password);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "verify-email");

        var garbage = host.Browser();
        garbage.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "not-a-jwt");
        await IdentityFlowTests.ShouldBeValidationAsync(
            await garbage.PostAsJsonAsync("/v1/auth/email/verify", new { userId, token = "wrong" }, Cancel), "token", "token_invalid");
        (await otherClient.PostAsJsonAsync("/v1/auth/email/verify", new { userId, token }, Cancel)).StatusCode.ShouldBe(HttpStatusCode.NoContent);

        await using var db = host.Database();
        (await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, Cancel)).PasswordUnconfirmed.ShouldBeTrue();
    }

    // Item 2: the claim is atomic, and its SQL is the Domain rule.

    [Fact]
    public async Task Ten_parallel_wrong_guesses_from_the_users_own_device_all_count()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        await host.LoginAsync(phone, email);

        var responses = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => host.LoginResponseAsync(phone, email, "wrong password 1234")));

        responses.ShouldAllBe(r => r.StatusCode == HttpStatusCode.Unauthorized);
        await using var db = host.Database();
        (await db.LoginThrottle.AsNoTracking().SingleAsync(Cancel)).Failures.ShouldBe(10, "no attempt lost to a race");
    }

    [Fact]
    public async Task Ten_parallel_wrong_guesses_from_a_stranger_count_until_the_wait_starts_and_the_rest_get_429()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        var stranger = Guid.CreateVersion7();

        var responses = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => host.LoginResponseAsync(stranger, email, "wrong password 1234")));

        responses.Count(r => r.StatusCode == HttpStatusCode.Unauthorized).ShouldBe(5, "claims 1-5 pass; the 5th starts a 2 s wait");
        var limited = responses.Where(r => r.StatusCode == HttpStatusCode.TooManyRequests).ToList();
        limited.Count.ShouldBe(5);
        limited.ShouldAllBe(r => r.Headers.RetryAfter != null);
        await using var db = host.Database();
        (await db.LoginThrottle.AsNoTracking().SingleAsync(Cancel)).Failures.ShouldBe(5);
    }

    [Fact]
    public async Task The_claims_SQL_agrees_with_the_Domain_delay_for_every_count()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var now = new DateTimeOffset(2026, 12, 6, 12, 0, 0, TimeSpan.Zero);

        for (var failures = 1; failures <= 12; failures++)
        {
            var delay = LoginThrottle.DelayAfter(failures);
            foreach (var (since, allowed) in new[] { (delay - TimeSpan.FromSeconds(1), delay == TimeSpan.Zero), (delay, true) })
            {
                if (since < TimeSpan.Zero)
                {
                    continue;
                }

                var hash = Guid.CreateVersion7().ToByteArray();
                await using var scope = host.Services.CreateAsyncScope();
                var db = scope.ServiceProvider.GetRequiredService<KitaabDbContext>();
                db.LoginThrottle.Add(new Infrastructure.Persistence.Identity.LoginThrottleEntity { EmailHash = hash, Failures = failures, LastFailureAt = now - since });
                await db.SaveChangesAsync(Cancel);

                var claimed = await scope.ServiceProvider.GetRequiredService<ILoginThrottleStore>().TryClaimAttemptAsync(hash, now, knownDevice: false, Cancel);

                (claimed is not null).ShouldBe(allowed, $"{failures} failures, {since.TotalSeconds} s since the last");
                (claimed is not null).ShouldBe(LoginThrottle.RemainingWait(new LoginThrottleState(failures, now - since), now) == TimeSpan.Zero);
                if (claimed is not null)
                {
                    claimed.ShouldBe(new LoginThrottleState(failures + 1, now));
                }
            }
        }

        // A stale row restarts at 1, even inside what would have been a wait.
        await using (var scope = host.Services.CreateAsyncScope())
        {
            var hash = Guid.CreateVersion7().ToByteArray();
            var db = scope.ServiceProvider.GetRequiredService<KitaabDbContext>();
            db.LoginThrottle.Add(new Infrastructure.Persistence.Identity.LoginThrottleEntity { EmailHash = hash, Failures = 50, LastFailureAt = now.AddHours(-24) });
            await db.SaveChangesAsync(Cancel);
            (await scope.ServiceProvider.GetRequiredService<ILoginThrottleStore>().TryClaimAttemptAsync(hash, now, false, Cancel))
                .ShouldBe(new LoginThrottleState(1, now));
        }
    }

    // Item 3: no transaction or connection held while hashing.

    [Fact]
    public async Task Hashing_never_runs_with_a_transaction_or_connection_open_on_the_requests_DbContext()
    {
        var violations = new List<string>();
        await using var host = await IdentityHost.StartAsync(postgres, mail, services: services =>
            services.Replace(ServiceDescriptor.Scoped<IPasswordHashing>(provider => new WatchingHashing(provider.GetRequiredService<KitaabDbContext>(), violations))));
        var email = NewEmail("ali");
        var device = Guid.CreateVersion7();

        await RegisterAsync(host, email, IdentityHost.Password);
        await host.LoginAsync(device, email);
        await host.LoginResponseAsync(device, NewEmail("nobody"), IdentityHost.Password);
        await host.App(device).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");
        (await host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "a fresh passphrase 9" }, Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.NoContent);

        violations.ShouldBeEmpty();
        WatchingHashing.Calls.ShouldBeGreaterThanOrEqualTo(4);
    }

    // Item 6.

    [Fact]
    public async Task A_double_tap_on_sign_in_leaves_one_active_session_and_both_succeed()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();

        var responses = await Task.WhenAll(host.LoginResponseAsync(phone, email), host.LoginResponseAsync(phone, email));

        responses.ShouldAllBe(r => r.StatusCode == HttpStatusCode.OK || r.StatusCode == HttpStatusCode.Conflict);
        await using var db = host.Database();
        (await db.Sessions.CountAsync(s => s.RevokedAt == null, Cancel)).ShouldBe(1);
    }

    [Fact]
    public async Task Two_registrations_of_one_address_at_once_both_answer_202_and_make_one_account()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail();

        var statuses = await Task.WhenAll(RegisterAsync(host, email, IdentityHost.Password), RegisterAsync(host, email, IdentityHost.Password));

        statuses.ShouldAllBe(s => s == HttpStatusCode.Accepted);
        await using var db = host.Database();
        (await db.Users.CountAsync(Cancel)).ShouldBe(1);
    }

    [Fact]
    public async Task The_same_reset_link_used_twice_at_once_works_once()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        await host.App(Guid.CreateVersion7()).PostAsJsonAsync("/v1/auth/password/forgot", new { email }, Cancel);
        await host.DispatchOutboxAsync();
        var (userId, token, _) = await IdentityHost.LinkAsync(mail, email, "reset-password");

        var responses = await Task.WhenAll(
            host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "first new passphrase 1" }, Cancel),
            host.Browser().PostAsJsonAsync("/v1/auth/password/reset", new { userId, token, newPassword = "second new passphrase 2" }, Cancel));

        responses.Count(r => r.StatusCode == HttpStatusCode.NoContent).ShouldBe(1);
        responses.Count(r => r.StatusCode == HttpStatusCode.BadRequest).ShouldBe(1);
    }

    // Item 8 and 11.

    [Fact]
    public async Task Two_parallel_refreshes_with_one_token_get_the_same_successor_and_the_old_token_after_60_s_revokes()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var first = (await host.LoginAsync(phone, email)).GetProperty("refreshToken").GetString()!;

        var responses = await Task.WhenAll(Refresh(host, phone, first), Refresh(host, phone, first));

        responses.ShouldAllBe(r => r.StatusCode == HttpStatusCode.OK);
        var successors = await Task.WhenAll(responses.Select(async r => (await r.Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("refreshToken").GetString()));
        successors[1].ShouldBe(successors[0]);

        host.Time.Advance(TimeSpan.FromSeconds(61));
        await IdentityFlowTests.ShouldBeProblemAsync(await Refresh(host, phone, first), HttpStatusCode.Unauthorized, "auth_refresh_reuse_detected");
        await using var db = host.Database();
        (await db.Sessions.SingleAsync(Cancel)).RevokeReason.ShouldBe("refresh_reuse");
    }

    [Fact]
    public async Task The_predecessors_kept_copy_is_erased_as_soon_as_the_successor_is_used()
    {
        await using var host = await IdentityHost.StartAsync(postgres, mail);
        var email = NewEmail("ali");
        await host.CreateVerifiedAccountAsync(mail, email);
        var phone = Guid.CreateVersion7();
        var first = (await host.LoginAsync(phone, email)).GetProperty("refreshToken").GetString()!;
        var second = (await (await Refresh(host, phone, first)).Content.ReadFromJsonAsync<JsonElement>(Cancel)).GetProperty("refreshToken").GetString()!;

        (await Refresh(host, phone, second)).StatusCode.ShouldBe(HttpStatusCode.OK);

        // Each row found by its token's SHA-256: under the frozen clock every row has the same created_at, and
        // UUIDv7 IDs made in one millisecond differ only in their random bits, so no ordering is reliable.
        await using var db = host.Database();
        var firstHash = RefreshTokens.Hash(first);
        var secondHash = RefreshTokens.Hash(second);
        (await db.RefreshTokens.AsNoTracking().SingleAsync(t => t.TokenHash == firstHash, Cancel))
            .SuccessorProtected.ShouldBeNull("erased when its successor was used, not by the minutely job");
        (await db.RefreshTokens.AsNoTracking().SingleAsync(t => t.TokenHash == secondHash, Cancel))
            .SuccessorProtected.ShouldNotBeNull("its own successor hasn't been used yet");
    }

    // CI on PR #8: hosts built one after another in one process share the test signing key.

    [Fact]
    public async Task A_second_host_signs_in_and_authenticates_after_the_first_host_is_disposed()
    {
        var device = Guid.CreateVersion7();
        await using (var first = await IdentityHost.StartAsync(postgres, mail))
        {
            var email = NewEmail("first");
            await first.CreateVerifiedAccountAsync(mail, email);
            var token = (await first.LoginAsync(device, email)).GetProperty("accessToken").GetString()!;
            (await first.Authorized(device, token).GetAsync("/v1/sessions", Cancel)).StatusCode.ShouldBe(HttpStatusCode.OK);
        }

        await using var second = await IdentityHost.StartAsync(postgres, mail);
        var secondEmail = NewEmail("second");
        await second.CreateVerifiedAccountAsync(mail, secondEmail);
        var pair = await second.LoginAsync(device, secondEmail);
        (await second.Authorized(device, pair.GetProperty("accessToken").GetString()!).GetAsync("/v1/sessions", Cancel))
            .StatusCode.ShouldBe(HttpStatusCode.OK);
    }

    private static Task<HttpResponseMessage> Refresh(IdentityHost host, Guid device, string token) =>
        host.App(device).PostAsJsonAsync("/v1/auth/refresh", new { refreshToken = token, deviceId = device }, Cancel);

    /// <summary>A hashing stand-in that records every call made with a transaction or connection open.</summary>
    private sealed class WatchingHashing(KitaabDbContext db, List<string> violations) : IPasswordHashing
    {
        private static int _calls;

        public static int Calls => Volatile.Read(ref _calls);

        public Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken)
        {
            Check("hash");
            return Task.FromResult("hash:" + normalizedPassword);
        }

        public Task<IPasswordHashingSlot> AcquireAsync(CancellationToken cancellationToken)
        {
            Check("acquire");
            return Task.FromResult<IPasswordHashingSlot>(new Slot(this));
        }

        private void Check(string what)
        {
            Interlocked.Increment(ref _calls);
            if (db.Database.CurrentTransaction is not null)
            {
                lock (violations)
                {
                    violations.Add(what + ": transaction open");
                }
            }

            if (db.Database.GetDbConnection().State != System.Data.ConnectionState.Closed)
            {
                lock (violations)
                {
                    violations.Add(what + ": connection open");
                }
            }
        }

        private sealed class Slot(WatchingHashing owner) : IPasswordHashingSlot
        {
            public PasswordVerification Verify(string? passwordHash, string normalizedPassword)
            {
                owner.Check("verify");
                return passwordHash == "hash:" + normalizedPassword ? PasswordVerification.Success : PasswordVerification.Failed;
            }

            public string Hash(string normalizedPassword)
            {
                owner.Check("slot hash");
                return "hash:" + normalizedPassword;
            }

            public void Dispose()
            {
            }
        }
    }
}
