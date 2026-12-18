import 'package:clock/clock.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/sync/sync_queue_writer.dart';
import 'package:uuid/uuid.dart';

/// What a consent record is about (PLAN §7 `consent_records.feature`).
enum ConsentFeature {
  analytics('analytics'),
  ai('ai'),
  notificationAccess('notification_access'),
  smsAccess('sms_access');

  new(this.wire);

  final String wire;
}

/// The policy version consent is recorded against until the privacy policy
/// is published (Phase 7; owner, 2026-12-18).
const consentPolicyVersion = 'draft-2026-12';

/// The append-only record of consent choices (SPEC F37, PLAN §7). Every
/// choice adds a row and its `create` entry in one transaction; rows are
/// never changed (sync-protocol §3: `create` only).
final class ConsentLog {
  new(this._db);

  final AppDatabase _db;

  static const entity = 'consentRecord';
  static const _uuid = Uuid();

  /// Records that [userId] [granted] or refused [feature].
  Future<void> record(
    String userId,
    ConsentFeature feature, {
    required bool granted,
  }) => _db.transaction(() async {
    final id = _uuid.v7();
    final now = clock.now().toUtc();
    await _db
        .into(_db.consentRecords)
        .insert(
          ConsentRecordsCompanion.insert(
            id: id,
            userId: userId,
            feature: feature.wire,
            granted: granted,
            policyVersion: consentPolicyVersion,
            recordedAt: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await SyncQueueWriter(_db).create(
      scopeType: SyncScopeType.user,
      scopeId: userId,
      entity: entity,
      entityId: id,
      data: {
        'feature': feature.wire,
        'granted': granted,
        'policyVersion': consentPolicyVersion,
        'recordedAt': now.toIso8601String(),
        'createdAt': now.toIso8601String(),
      },
    );
  });
}
