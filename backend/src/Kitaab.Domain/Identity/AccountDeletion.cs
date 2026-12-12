namespace Kitaab.Domain.Identity;

/// <summary>
/// Deleting an account (SPEC F37, PLAN §10.2, ADR-0029): it's deactivated at once and purged
/// <see cref="PurgeDelay"/> later. Until then, the "Keep my account" link and an email-change revert can
/// bring it back; from <c>purge_after</c> on, nothing can, whether or not the purge has run yet.
/// </summary>
public static class AccountDeletion
{
    /// <summary>From the deletion to the purge.</summary>
    public static readonly TimeSpan PurgeDelay = TimeSpan.FromDays(30);

    /// <summary>When an account deleted at <paramref name="deletedAt"/> may be purged.</summary>
    public static DateTimeOffset PurgeAfter(DateTimeOffset deletedAt) => deletedAt + PurgeDelay;

    /// <summary>
    /// True when a deactivated account can still be brought back at <paramref name="now"/>: it's deactivated,
    /// has a purge time, and that time hasn't come. The same edge as the purge's (<see cref="IsDue"/>), so a
    /// restore and the purge never both apply.
    /// </summary>
    public static bool IsRecoverable(DateTimeOffset? deactivatedAt, DateTimeOffset? purgeAfter, DateTimeOffset now) =>
        deactivatedAt is not null && purgeAfter is { } due && now < due;

    /// <summary>True when the purge may delete the account at <paramref name="now"/>.</summary>
    public static bool IsDue(DateTimeOffset? deactivatedAt, DateTimeOffset? purgeAfter, DateTimeOffset now) =>
        deactivatedAt is not null && purgeAfter is { } due && now >= due;
}
