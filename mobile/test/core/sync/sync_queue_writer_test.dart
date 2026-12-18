import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/sync/sync_queue_writer.dart';

/// The queue's coalescing for create and update (sync-protocol §8.1).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late SyncQueueWriter queue;
  var now = DateTime.utc(2026, 12, 18, 10);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueueWriter(db);
    now = DateTime.utc(2026, 12, 18, 10);
  });

  tearDown(() => db.close());

  /// Runs [body] at the test's time, then moves it on a second so every
  /// entry has its own `created_at`.
  Future<void> at(Future<void> Function() body) async {
    await withClock(Clock.fixed(now), body);
    now = now.add(const Duration(seconds: 1));
  }

  Future<void> create(Map<String, Object?> data, {String id = 'row-1'}) => at(
    () => queue.create(
      scopeType: SyncScopeType.user,
      scopeId: 'owner-1',
      entity: 'userSettings',
      entityId: id,
      data: data,
    ),
  );

  Future<void> update({
    Map<String, FieldChange> fields = const {},
    Map<String, Map<String, FieldChange>> maps = const {},
    int baseVersion = 4,
  }) => at(
    () => queue.update(
      scopeType: SyncScopeType.user,
      scopeId: 'owner-1',
      entity: 'userSettings',
      entityId: 'row-1',
      baseVersion: baseVersion,
      fields: fields,
      maps: maps,
    ),
  );

  Future<List<SyncQueueEntry>> entries() => (db.select(
    db.syncQueue,
  )..orderBy([(q) => OrderingTerm.asc(q.createdAt)])).get();

  Object? decode(String? json) => json == null ? null : jsonDecode(json);

  group('create', () {
    test('stores every field with a null base, in the user scope', () async {
      await create({
        'language': 'ur',
        'decimalsByCurrency': {'PKR': true},
      });

      final entry = (await entries()).single;
      expect(entry.op, 'create');
      expect(entry.scopeType, 'user');
      expect(entry.scopeId, 'owner-1');
      expect(entry.entity, 'userSettings');
      expect(entry.entityId, 'row-1');
      expect(entry.baseVersion, isNull);
      expect(entry.collectionsJson, isNull);
      expect(entry.attempts, 0);
      expect(entry.batchId, isNull);
      expect(entry.createdAt, DateTime.utc(2026, 12, 18, 10));
      expect(decode(entry.fieldsJson), {
        'language': {'base': null, 'new': 'ur'},
        'decimalsByCurrency': {
          'base': null,
          'new': {'PKR': true},
        },
      });
    });

    test('the change ID is a UUIDv7', () async {
      await create({'language': 'en'});

      expect(
        (await entries()).single.changeId,
        matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-')),
      );
    });

    test('is refused for a row that already has a queued change', () async {
      await create({'language': 'en'});

      await expectLater(create({'language': 'ur'}), throwsStateError);
      expect(await entries(), hasLength(1));
    });

    test('a different row gets its own entry', () async {
      await create({'language': 'en'});
      await create({'language': 'ur'}, id: 'row-2');

      expect((await entries()).map((e) => e.entityId), ['row-1', 'row-2']);
    });
  });

  group('create, then update', () {
    test("the create's data takes the new values", () async {
      await create({'language': 'en', 'numberGrouping': 'international'});
      await update(fields: {'language': (base: 'en', value: 'ur')});

      final entry = (await entries()).single;
      expect(entry.op, 'create');
      expect(entry.createdAt, DateTime.utc(2026, 12, 18, 10));
      expect(decode(entry.fieldsJson), {
        'language': {'base': null, 'new': 'ur'},
        'numberGrouping': {'base': null, 'new': 'international'},
      });
    });

    test('map keys are added, changed and removed in the data', () async {
      await create({
        'decimalsByCurrency': {'PKR': false, 'USD': true},
      });
      await update(
        maps: {
          'decimalsByCurrency': {
            'PKR': (base: false, value: true),
            'USD': (base: true, value: null),
            'EUR': (base: null, value: true),
          },
        },
      );

      expect(decode((await entries()).single.fieldsJson), {
        'decimalsByCurrency': {
          'base': null,
          'new': {'PKR': true, 'EUR': true},
        },
      });
    });
  });

  group('update', () {
    test(
      'with nothing queued, records base and new at the base version',
      () async {
        await update(
          fields: {'language': (base: 'en', value: 'ur')},
          maps: {
            'decimalsByCurrency': {'PKR': (base: null, value: true)},
          },
        );

        final entry = (await entries()).single;
        expect(entry.op, 'update');
        expect(entry.baseVersion, 4);
        expect(decode(entry.fieldsJson), {
          'language': {'base': 'en', 'new': 'ur'},
        });
        expect(decode(entry.collectionsJson), {
          'decimalsByCurrency': {
            'set': {
              'PKR': {'base': null, 'new': true},
            },
          },
        });
      },
    );

    test('that changes nothing writes nothing', () async {
      await update(
        fields: {'language': (base: 'en', value: 'en')},
        maps: {
          'decimalsByCurrency': {'PKR': (base: true, value: true)},
        },
      );

      expect(await entries(), isEmpty);
    });

    test('compares maps by value, whatever their key order', () async {
      await update(
        fields: {
          'amount': (
            base: {'amountMinor': 100, 'currency': 'PKR'},
            value: {'currency': 'PKR', 'amountMinor': 100},
          ),
        },
      );

      expect(await entries(), isEmpty);
    });
  });

  group('update, then update', () {
    test('keeps the first base and the last new, and the first base '
        'version', () async {
      await update(fields: {'language': (base: 'en', value: 'ur')});
      await update(
        fields: {
          'language': (base: 'ur', value: 'en'),
          'theme': (base: 'system', value: 'dark'),
        },
        baseVersion: 9,
      );

      final entry = (await entries()).single;
      expect(entry.baseVersion, 4);
      expect(decode(entry.fieldsJson), {
        'theme': {'base': 'system', 'new': 'dark'},
      });
    });

    test('a field set back to its base drops the entry when nothing is '
        'left', () async {
      await update(fields: {'language': (base: 'en', value: 'ur')});
      await update(fields: {'language': (base: 'ur', value: 'en')});

      expect(await entries(), isEmpty);
    });

    test('a field that was null at the base keeps that base', () async {
      await update(fields: {'note': (base: null, value: 'a')});
      await update(fields: {'note': (base: 'a', value: 'b')});

      expect(decode((await entries()).single.fieldsJson), {
        'note': {'base': null, 'new': 'b'},
      });
    });

    test('map keys merge three-way, per key', () async {
      await update(
        maps: {
          'decimalsByCurrency': {
            'PKR': (base: false, value: true),
            'USD': (base: null, value: true),
          },
        },
      );
      await update(
        maps: {
          'decimalsByCurrency': {
            'PKR': (base: true, value: false),
            'EUR': (base: true, value: null),
          },
          'defaultAccountByBook': {'book-1': (base: null, value: 'acc-1')},
        },
      );

      final entry = (await entries()).single;
      expect(entry.fieldsJson, isNull);
      expect(decode(entry.collectionsJson), {
        'decimalsByCurrency': {
          'set': {
            'USD': {'base': null, 'new': true},
            'EUR': {'base': true, 'new': null},
          },
        },
        'defaultAccountByBook': {
          'set': {
            'book-1': {'base': null, 'new': 'acc-1'},
          },
        },
      });
    });
  });

  group('entries that are not joined', () {
    test(
      'an entry in a batch is never changed; the update gets its own',
      () async {
        await create({'language': 'en'});
        await db
            .update(db.syncQueue)
            .write(const SyncQueueCompanion(batchId: Value('batch-1')));

        await update(fields: {'language': (base: 'en', value: 'ur')});

        final [sent, next] = await entries();
        expect(sent.op, 'create');
        expect(decode(sent.fieldsJson), {
          'language': {'base': null, 'new': 'en'},
        });
        expect(next.op, 'update');
        expect(next.batchId, isNull);
        expect(decode(next.fieldsJson), {
          'language': {'base': 'en', 'new': 'ur'},
        });
      },
    );

    test('an update after a queued delete gets its own entry', () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              changeId: 'change-delete',
              scopeType: 'user',
              scopeId: 'owner-1',
              entity: 'userSettings',
              entityId: 'row-1',
              op: 'delete',
              baseVersion: const Value(4),
              createdAt: DateTime.utc(2026, 12, 18, 9),
            ),
          );

      await update(fields: {'language': (base: 'en', value: 'ur')});

      expect((await entries()).map((e) => e.op), ['delete', 'update']);
    });
  });

  group('the table', () {
    test('accepts only the known scopes and operations', () async {
      Future<void> insert(String scopeType, String op) => db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              changeId: 'change-$scopeType-$op',
              scopeType: scopeType,
              scopeId: 'owner-1',
              entity: 'userSettings',
              entityId: 'row-1',
              op: op,
              createdAt: DateTime.utc(2026, 12, 18),
            ),
          );

      await expectLater(insert('device', 'create'), throwsA(isA<Exception>()));
      await expectLater(insert('user', 'merge'), throwsA(isA<Exception>()));
      await insert('book', 'restore');
    });
  });

  test('canonicalJson sorts map keys at every level', () {
    expect(
      canonicalJson({
        'b': 1,
        'a': [
          {'y': 2, 'x': 1},
        ],
      }),
      '{"a":[{"x":1,"y":2}],"b":1}',
    );
  });
}
