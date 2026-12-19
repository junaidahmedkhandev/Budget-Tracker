import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/settings/consent_log.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const owner = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b';
  final now = DateTime.utc(2026, 12, 18, 11);

  late AppDatabase db;
  late ConsentLog log;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    log = ConsentLog(db);
  });

  tearDown(() => db.close());

  Future<void> record({required bool granted}) => withClock(
    Clock.fixed(now),
    () => log.record(owner, ConsentFeature.analytics, granted: granted),
  );

  test('a choice adds one record and its create entry', () async {
    await record(granted: true);

    final row = (await db.select(db.consentRecords).get()).single;
    expect(row.userId, owner);
    expect(row.feature, 'analytics');
    expect(row.granted, isTrue);
    expect(row.policyVersion, 'draft-2026-12');
    expect(row.recordedAt, now);
    expect(row.serverVersion, 0);

    final entry = (await db.select(db.syncQueue).get()).single;
    expect(entry.op, 'create');
    expect(entry.scopeType, 'user');
    expect(entry.scopeId, owner);
    expect(entry.entity, 'consentRecord');
    expect(entry.entityId, row.id);
    expect(jsonDecode(entry.fieldsJson!), {
      'feature': {'base': null, 'new': 'analytics'},
      'granted': {'base': null, 'new': true},
      'policyVersion': {'base': null, 'new': 'draft-2026-12'},
      'recordedAt': {'base': null, 'new': '2026-12-18T11:00:00.000Z'},
      'createdAt': {'base': null, 'new': '2026-12-18T11:00:00.000Z'},
    });
  });

  test('every choice is its own record: append-only', () async {
    await record(granted: true);
    await record(granted: false);
    await record(granted: true);

    final rows = await db.select(db.consentRecords).get();
    expect(rows.map((r) => r.granted), [true, false, true]);
    expect(rows.map((r) => r.id).toSet(), hasLength(3));
    final entries = await db.select(db.syncQueue).get();
    expect(entries.map((e) => e.op), everyElement('create'));
    expect(entries, hasLength(3));
  });

  test('the features have the server values', () {
    expect(ConsentFeature.values.map((f) => f.wire), [
      'analytics',
      'ai',
      'notification_access',
      'sms_access',
    ]);
  });

  test('the table accepts only the known features', () async {
    await expectLater(
      db
          .into(db.consentRecords)
          .insert(
            ConsentRecordsCompanion.insert(
              id: 'id-1',
              userId: owner,
              feature: 'location',
              granted: true,
              policyVersion: consentPolicyVersion,
              recordedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );
  });
}
