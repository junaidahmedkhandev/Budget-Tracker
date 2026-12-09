using Kitaab.Application.Abstractions;
using Kitaab.Application.Entitlements.Contracts;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/register (PLAN §10.3). Always 202, whether the address has an account or not.</summary>
public sealed record RegisterCommand(string Email, string Password, string Locale);

/// <summary>Unique indexes that handlers resolve races on (PLAN §7).</summary>
public static class IdentityConstraints
{
    public const string UsersNormalizedEmail = "ux_users_normalized_email";
    public const string SessionsActiveDevice = "ux_sessions_active_device";
    public const string UserLoginsKey = "pk_user_logins";
}

/// <summary>
/// Registration (PLAN §10.2). A new address gets an unverified account whose password is unconfirmed, and
/// the verification email. An address that already has an account gets nothing new: its owner is told
/// instead, so the caller learns nothing. When that account is still unverified, the owner gets a
/// finish-sign-up email with a link to set the password: whoever registered first can't keep the account
/// by having the real owner verify it (owner's 2A review item 1).
/// <para>
/// A <b>deactivated</b> account's owner gets a fresh deletion email with a new "Keep my account" link (owner,
/// 2B2 item 7): someone who registered the address without the inbox and deleted the account at once mustn't
/// leave the real owner with one email, perhaps in spam, as the only way back for 30 days. An address reserved
/// for another account's revert stays silent.
/// </para>
/// <para>
/// Register takes the shared per-address limit (<see cref="IEmailRateLimiter"/>, 3 an hour, PLAN §10.4) once per
/// request, after the input checks and before the hash and the lookup, for every address alike, as since 2A: its
/// 429 says nothing about whether the address has an account.
/// </para>
/// </summary>
public sealed class RegisterHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IEmailChangeStore emailChanges,
    IAddressLocks addressLocks,
    IPasswordHashing hashing,
    IBreachedPasswords breached,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox,
    IAuditLog audit,
    IDefaultPlanAssignment entitlements,
    TimeProvider time) : ICommandHandler<RegisterCommand, Done>
{
    public static readonly IReadOnlyList<string> Locales = ["en", "ur"];

    private static readonly Dictionary<string, string> Empty = [];
    private static readonly Dictionary<string, string> ViaRegister = new(StringComparer.Ordinal) { ["via"] = "register" };

    public async Task<Done> HandleAsync(RegisterCommand command, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(command);

        // Checks that don't depend on whether the address has an account come first, for everyone.
        var normalizedEmail = IdentityInput.RequireEmail(command.Email);
        if (!Locales.Contains(command.Locale))
        {
            throw new DomainRuleException(IdentityInput.LocaleInvalid, "Unknown locale.") { Field = "locale" };
        }

        var password = PasswordPolicy.Validate(command.Password);
        await IdentityInput.RejectBreachedAsync(breached, password, "password", cancellationToken).ConfigureAwait(false);
        emailLimiter.Acquire(emailHasher.Hash(normalizedEmail));

        // Hashed in every case, with no transaction open, so an existing address takes as long as a new one.
        var passwordHash = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);

        try
        {
            await RegisterAsync(command, normalizedEmail, passwordHash, cancellationToken).ConfigureAwait(false);
        }
        catch (UniqueViolationException conflict) when (conflict.Constraint == IdentityConstraints.UsersNormalizedEmail)
        {
            // A concurrent registration created the account first: this one is "already has an account".
            await RegisterAsync(command, normalizedEmail, passwordHash, cancellationToken).ConfigureAwait(false);
        }

        return default;
    }

    private async Task RegisterAsync(RegisterCommand command, string normalizedEmail, string passwordHash, CancellationToken cancellationToken)
    {
        var now = time.GetUtcNow();
        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        await addressLocks.LockAsync([normalizedEmail], cancellationToken).ConfigureAwait(false);
        var existing = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);
        if (existing is null && await emailChanges.IsReservedForAnotherAsync(normalizedEmail, exceptUserId: null, now, cancellationToken).ConfigureAwait(false))
        {
            // Reserved for an account's 7-day revert (ADR-0029): nothing is created and nothing is sent, with the
            // same 202 and timing as any other address (the password was already checked and hashed).
        }
        else if (existing is null)
        {
            var id = Guid.CreateVersion7(now);
            accounts.Add(
                new Account(
                    id, command.Email, normalizedEmail, EmailConfirmed: false, passwordHash, SecurityStamps.Create(), command.Locale,
                    DeactivatedAt: null, PasswordUnconfirmed: true),
                now);
            entitlements.AssignDefault(id, now);
            outbox.Add(new EmailMessage(EmailMessageType.VerifyEmail, id));
            audit.Add(new AuditEvent(AuditEvents.AccountRegistered, AuditEvents.ActorUser, id, AuditEvents.TargetUser, id, Empty), now);
        }
        else if (!await accounts.LockExistingForKeyShareAsync(existing.Id, cancellationToken).ConfigureAwait(false))
        {
            // The late-write guard (ADR-0020), after the address lock (IAddressLocks' order): the account was purged
            // since the read, so nothing is written about it. The answer is the same 202.
        }
        else if (existing.DeactivatedAt is null)
        {
            // The owner of the address hears about it; the caller learns nothing. The password isn't changed.
            outbox.Add(new EmailMessage(existing.EmailConfirmed ? EmailMessageType.AlreadyRegistered : EmailMessageType.FinishSignUp, existing.Id));
            audit.Add(new AuditEvent(AuditEvents.RegistrationExistingEmail, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, existing.Id, Empty), now);
        }
        else
        {
            // Deactivated: a fresh "Keep my account" link to its address (2B2 item 7). No session asked for it, so
            // the email has no "deleted from this device" line.
            outbox.Add(new EmailMessage(EmailMessageType.AccountDeletionScheduled, existing.Id));
            audit.Add(new AuditEvent(AuditEvents.AccountDeletionEmailResent, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, existing.Id, ViaRegister), now);
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
    }
}

/// <summary>Input rules shared by the identity handlers.</summary>
public static class IdentityInput
{
    public const string LocaleInvalid = "locale_invalid";

    /// <summary>The normalized address, or a 400 <c>email_invalid</c> on the given field.</summary>
    public static string RequireEmail(string? email, string field = "email") =>
        EmailAddresses.IsValid(email)
            ? EmailAddresses.Normalize(email!)
            : throw new DomainRuleException(IdentityErrorCodes.EmailInvalid, "Invalid email address.") { Field = field };

    public static async Task RejectBreachedAsync(IBreachedPasswords breached, string password, string field, CancellationToken cancellationToken)
    {
        if (await breached.IsBreachedAsync(password, cancellationToken).ConfigureAwait(false))
        {
            throw new DomainRuleException(IdentityErrorCodes.PasswordBreached, "The password appears in a known breach.") { Field = field };
        }
    }
}
