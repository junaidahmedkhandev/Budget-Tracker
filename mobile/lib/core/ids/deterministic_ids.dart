import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:kitaab/core/ids/uuid_v5.dart';
import 'package:kitaab/core/text/text_normalizer.dart';
import 'package:kitaab/core/time/local_date.dart';

/// A deterministic ID and the exact UUIDv5 name it was derived from.
typedef DeterministicId = ({String id, String name});

/// Deterministic IDs (ADR-0009, PLAN §6.1). The names are FROZEN: changing one
/// changes every ID derived from it. UUIDs inside names are lowercase
/// hyphenated. The C# twin is `DeterministicIds` in Kitaab.Domain; the
/// `ids.deterministic` vectors pin both.
abstract final class DeterministicIds {
  static DeterministicId seededCategory(String bookId, String systemKey) =>
      _derive(bookId, 'category:$systemKey');

  /// Tag names use the norm-v1 tag form (a leading '#' is dropped).
  static DeterministicId tag(String bookId, String name) =>
      _derive(bookId, 'tag:${_nonEmpty(TextNormalizer.normalizeTag(name))}');

  static DeterministicId keywordRule(String bookId, String keyword) => _derive(
    bookId,
    'keyword:${_nonEmpty(TextNormalizer.normalize(keyword))}',
  );

  /// A recurring rule's occurrence on its scheduled local date.
  static DeterministicId occurrence(String ruleId, LocalDate scheduledDate) =>
      _derive(ruleId, scheduledDate.toString());

  static DeterministicId userSettings(String userId) =>
      _derive(userId, 'user-settings');

  static DeterministicId notificationPreferences(String userId) =>
      _derive(userId, 'notification-preferences');

  static DeterministicId budgetAlert(
    String budgetId,
    String userId,
    LocalDate periodStart,
    int threshold,
  ) => _derive(
    budgetId,
    'alert:${canonicalUuid(userId)}:$periodStart:$threshold',
  );

  static DeterministicId _derive(String namespaceId, String name) =>
      (id: uuidV5(namespaceId, name), name: name);

  static String _nonEmpty(String normalized) => normalized.isNotEmpty
      ? normalized
      : throw const DomainRuleException(
          DomainErrorCodes.emptyName,
          'The name is empty after normalization.',
        );
}
