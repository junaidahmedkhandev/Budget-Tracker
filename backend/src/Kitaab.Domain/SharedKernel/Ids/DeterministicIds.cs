using System.Globalization;
using Kitaab.Domain.SharedKernel.Errors;
using Kitaab.Domain.SharedKernel.Text;
using Kitaab.Domain.SharedKernel.Time;

namespace Kitaab.Domain.SharedKernel.Ids;

/// <summary>A deterministic ID and the exact UUIDv5 name it was derived from.</summary>
public readonly record struct DeterministicId(Guid Id, string Name);

/// <summary>
/// Deterministic IDs (ADR-0009, PLAN §6.1). The names are frozen: changing one changes every ID derived
/// from it. UUIDs inside names are lowercase hyphenated ("D" format).
/// </summary>
public static class DeterministicIds
{
    public static DeterministicId SeededCategory(Guid bookId, string systemKey) =>
        Derive(bookId, "category:" + systemKey);

    /// <summary>Tag names use the norm-v1 tag form (a leading '#' is dropped).</summary>
    public static DeterministicId Tag(Guid bookId, string name) =>
        Derive(bookId, "tag:" + NonEmpty(TextNormalizer.NormalizeTag(name)));

    public static DeterministicId KeywordRule(Guid bookId, string keyword) =>
        Derive(bookId, "keyword:" + NonEmpty(TextNormalizer.Normalize(keyword)));

    /// <summary>A recurring rule's occurrence on its scheduled local date.</summary>
    public static DeterministicId Occurrence(Guid ruleId, DateOnly scheduledDate) =>
        Derive(ruleId, LocalDates.Format(scheduledDate));

    public static DeterministicId UserSettings(Guid userId) => Derive(userId, "user-settings");

    public static DeterministicId NotificationPreferences(Guid userId) =>
        Derive(userId, "notification-preferences");

    public static DeterministicId BudgetAlert(Guid budgetId, Guid userId, DateOnly periodStart, int threshold) =>
        Derive(
            budgetId,
            string.Create(
                CultureInfo.InvariantCulture,
                $"alert:{userId:D}:{LocalDates.Format(periodStart)}:{threshold}"));

    private static DeterministicId Derive(Guid namespaceId, string name) => new(UuidV5.Create(namespaceId, name), name);

    private static string NonEmpty(string normalized) =>
        normalized.Length > 0
            ? normalized
            : throw new DomainRuleException(DomainErrorCodes.EmptyName, "The name is empty after normalization.");
}
