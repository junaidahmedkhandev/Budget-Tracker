import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/ids/deterministic_ids.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/settings/user_settings_repository.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const owner = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b';
  final now = DateTime.utc(2026, 12, 18, 10, 30);

  late AppDatabase db;
  late UserSettingsRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repository = UserSettingsRepository(db);
  });

  tearDown(() => db.close());

  Future<UserSettings> change(
    UserSettings Function(UserSettings current) change,
  ) => withClock(Clock.fixed(now), () => repository.update(owner, change));

  Future<List<SyncQueueEntry>> queued() => db.select(db.syncQueue).get();

  test('there is no row until the first change', () async {
    expect(await repository.read(owner), isNull);
    expect(await db.select(db.userSettingsRows).get(), isEmpty);
  });

  test('the defaults are PLAN §7 defaults, with the UUIDv5 ID', () {
    final defaults = UserSettings.defaults(owner);

    expect(defaults.id, DeterministicIds.userSettings(owner).id);
    expect(defaults.toWire(), {
      'language': 'en',
      'theme': 'system',
      'numberGrouping': 'international',
      'currencyDisplay': 'rs',
      'decimalsByCurrency': <String, Object?>{},
      'dateFormat': 'dmy',
      'defaultAccountByBook': <String, Object?>{},
    });
    expect(defaults.serverVersion, 0);
  });

  test('the first change creates the row and a create entry with every '
      'field', () async {
    final saved = await change((s) => s.copyWith(language: 'ur'));

    expect(saved.language, 'ur');
    final row = (await db.select(db.userSettingsRows).get()).single;
    expect(row.id, DeterministicIds.userSettings(owner).id);
    expect(row.userId, owner);
    expect(row.language, 'ur');
    expect(row.numberGrouping, 'international');
    expect(row.serverVersion, 0);
    expect(row.createdAt, now);
    expect(row.updatedAt, now);

    final entry = (await queued()).single;
    expect(entry.op, 'create');
    expect(entry.scopeType, 'user');
    expect(entry.scopeId, owner);
    expect(entry.entity, 'userSettings');
    expect(entry.entityId, row.id);
    final data = {
      for (final MapEntry(:key, :value)
          in (jsonDecode(entry.fieldsJson!) as Map<String, Object?>).entries)
        key: (value! as Map<String, Object?>)['new'],
    };
    expect(data, {
      'language': 'ur',
      'theme': 'system',
      'numberGrouping': 'international',
      'currencyDisplay': 'rs',
      'decimalsByCurrency': <String, Object?>{},
      'dateFormat': 'dmy',
      'defaultAccountByBook': <String, Object?>{},
      'createdAt': '2026-12-18T10:30:00.000Z',
    });
  });

  test('a later change before any sync joins the create', () async {
    await change((s) => s.copyWith(language: 'ur'));
    final saved = await change(
      (s) => s.copyWith(numberGrouping: DigitGrouping.southAsian),
    );

    expect(saved.language, 'ur');
    expect(saved.numberGrouping, DigitGrouping.southAsian);
    expect(
      (await repository.read(owner))?.numberGrouping,
      DigitGrouping.southAsian,
    );
    final entry = (await queued()).single;
    expect(entry.op, 'create');
    expect((jsonDecode(entry.fieldsJson!) as Map)['numberGrouping'], {
      'base': null,
      'new': 'south_asian',
    });
  });

  test('after a sync, a change is an update at the server version', () async {
    await change((s) => s.copyWith(language: 'ur'));
    // As Phase 3's engine leaves it once the create is applied.
    await db.delete(db.syncQueue).go();
    await db
        .update(db.userSettingsRows)
        .write(const UserSettingsRowsCompanion(serverVersion: Value(3)));

    await change((s) => s.copyWith(language: 'en'));

    final entry = (await queued()).single;
    expect(entry.op, 'update');
    expect(entry.baseVersion, 3);
    expect(jsonDecode(entry.fieldsJson!), {
      'language': {'base': 'ur', 'new': 'en'},
    });
    expect(entry.collectionsJson, isNull);
  });

  test('a change that changes nothing writes nothing', () async {
    final created = await change((s) => s.copyWith(language: 'ur'));
    final row = (await db.select(db.userSettingsRows).get()).single;

    final same = await withClock(
      Clock.fixed(now.add(const Duration(hours: 1))),
      () => repository.update(owner, (s) => s.copyWith(language: 'ur')),
    );

    expect(same.language, created.language);
    expect(
      (await db.select(db.userSettingsRows).get()).single.updatedAt,
      row.updatedAt,
    );
    expect(await queued(), hasLength(1));
  });

  test('the table accepts only the known grouping, display and theme '
      'values', () async {
    Future<void> insert(UserSettingsRowsCompanion values) => db
        .into(db.userSettingsRows)
        .insert(
          values.copyWith(
            id: const Value('id-1'),
            userId: const Value(owner),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

    for (final bad in [
      const UserSettingsRowsCompanion(numberGrouping: Value('indian')),
      const UserSettingsRowsCompanion(currencyDisplay: Value('sign')),
      const UserSettingsRowsCompanion(theme: Value('blue')),
    ]) {
      await expectLater(insert(bad), throwsA(isA<Exception>()));
    }
    await insert(const UserSettingsRowsCompanion());
    expect(
      UserSettings.fromRow((await db.select(db.userSettingsRows).get()).single)
          .toWire(),
      UserSettings.defaults(owner).toWire(),
    );
  });

  test('a stored grouping it does not know is a format error', () {
    final row = UserSettingsRow(
      id: 'id-1',
      userId: 'user-1',
      language: 'en',
      theme: 'system',
      numberGrouping: 'indian',
      currencyDisplay: 'rs',
      decimalsByCurrency: '{}',
      dateFormat: 'dmy',
      defaultAccountByBook: '{}',
      serverVersion: 0,
      createdAt: now,
      updatedAt: now,
    );

    expect(() => UserSettings.fromRow(row), throwsFormatException);
  });

  test('the keyed maps are read back as maps', () {
    final row = UserSettingsRow(
      id: 'id-1',
      userId: 'user-1',
      language: 'en',
      theme: 'system',
      numberGrouping: 'south_asian',
      currencyDisplay: 'symbol',
      decimalsByCurrency: '{"PKR":true}',
      dateFormat: 'dmy',
      defaultAccountByBook: '{"book-1":"acc-1"}',
      serverVersion: 2,
      createdAt: now,
      updatedAt: now,
    );

    final settings = UserSettings.fromRow(row);
    expect(settings.numberGrouping, DigitGrouping.southAsian);
    expect(settings.currencyDisplay, CurrencyDisplay.symbol);
    expect(settings.decimalsByCurrency, {'PKR': true});
    expect(settings.defaultAccountByBook, {'book-1': 'acc-1'});
    expect(settings.serverVersion, 2);
  });
}
