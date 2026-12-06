using Kitaab.Application.Abstractions;
using Kitaab.Application.Notifications.Contracts;
using Kitaab.Domain.Identity;
using Kitaab.Domain.SharedKernel.Errors;

namespace Kitaab.Application.Identity;

/// <summary>POST /v1/auth/register (PLAN §10.3). Always 202, whether the address has an account or not.</summary>
public sealed record RegisterCommand(string Email, string Password, string Locale);

public sealed class RegisterHandler(
    IUnitOfWork unitOfWork,
    IAccountStore accounts,
    IPasswordHashing hashing,
    IBreachedPasswords breached,
    IEmailHasher emailHasher,
    IEmailRateLimiter emailLimiter,
    IOutbox outbox,
    IAuditLog audit,
    TimeProvider time) : ICommandHandler<RegisterCommand, Done>
{
    public static readonly IReadOnlyList<string> Locales = ["en", "ur"];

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

        // Hashed in every case, so an existing address takes as long as a new one.
        var passwordHash = await hashing.HashAsync(password, cancellationToken).ConfigureAwait(false);
        var now = time.GetUtcNow();

        await using var transaction = await unitOfWork.BeginAsync(cancellationToken).ConfigureAwait(false);
        var existing = await accounts.FindByEmailAsync(normalizedEmail, cancellationToken).ConfigureAwait(false);
        if (existing is null)
        {
            var id = Guid.CreateVersion7(now);
            accounts.Add(
                new Account(id, command.Email, normalizedEmail, EmailConfirmed: false, passwordHash, SecurityStamps.Create(), command.Locale, DeactivatedAt: null),
                now);
            outbox.Add(new EmailMessage(EmailMessageType.VerifyEmail, id));
            audit.Add(new AuditEvent(AuditEvents.AccountRegistered, AuditEvents.ActorUser, id, AuditEvents.TargetUser, id, Empty), now);
        }
        else if (existing.DeactivatedAt is null)
        {
            // The owner of the address hears about it; the caller learns nothing. The password isn't changed.
            outbox.Add(new EmailMessage(existing.EmailConfirmed ? EmailMessageType.AlreadyRegistered : EmailMessageType.VerifyEmail, existing.Id));
            audit.Add(new AuditEvent(AuditEvents.RegistrationExistingEmail, AuditEvents.ActorSystem, null, AuditEvents.TargetUser, existing.Id, Empty), now);
        }

        await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
        return default;
    }

    private static readonly Dictionary<string, string> Empty = [];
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
