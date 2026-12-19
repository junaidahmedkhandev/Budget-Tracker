import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/settings/local_data.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/settings/user_settings_repository.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late LocalSettingsStore store;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = LocalSettingsStore(db);
  });

  tearDown(() => db.close());

  /// Prepares at [at], a local time.
  Future<LocalDataSnapshot> prepare([DateTime? at]) => withClock(
    Clock.fixed(at ?? DateTime(2026, 12, 18, 23, 30)),
    () => LocalData(db).prepare(),
  );

  group('a new database', () {
    test('gets a random UUIDv4 owner ID and the local install date', () async {
      final local = await prepare();

      expect(
        local.settings[SettingsKeys.localOwnerId],
        matches(
          RegExp(
            '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
            r'[0-9a-f]{12}$',
          ),
        ),
      );
      expect(local.settings[SettingsKeys.installDate], '2026-12-18');
      expect(local.userSettings, isNull);
      expect(await store.readAll(), local.settings);
    });

    test('writes no settings row and queues nothing', () async {
      await prepare();

      expect(await db.select(db.userSettingsRows).get(), isEmpty);
      expect(await db.select(db.syncQueue).get(), isEmpty);
    });

    test('two installs get different owner IDs', () async {
      final first = await prepare();
      final other = AppDatabase(NativeDatabase.memory());
      addTearDown(other.close);
      final second = await LocalData(other).prepare();

      expect(
        first.settings[SettingsKeys.localOwnerId],
        isNot(second.settings[SettingsKeys.localOwnerId]),
      );
    });
  });

  test('later starts keep the owner ID and the install date', () async {
    final first = await prepare();
    final later = await prepare(DateTime(2027, 3, 1, 9));

    expect(
      later.settings[SettingsKeys.localOwnerId],
      first.settings[SettingsKeys.localOwnerId],
    );
    expect(later.settings[SettingsKeys.installDate], '2026-12-18');
  });

  group('a language saved by schema 1', () {
    test('moves into the settings row, with its queue entry', () async {
      await store.write(SettingsKeys.legacyLanguage, 'ur');
      await store.write(SettingsKeys.crashReporting, 'false');

      final local = await prepare();

      final owner = local.settings[SettingsKeys.localOwnerId]!;
      expect(local.userSettings?.language, 'ur');
      expect(local.userSettings?.userId, owner);
      expect(local.settings.containsKey(SettingsKeys.legacyLanguage), isFalse);
      expect(local.settings[SettingsKeys.crashReporting], 'false');
      expect((await UserSettingsRepository(db).read(owner))?.language, 'ur');
      final entry = (await db.select(db.syncQueue).get()).single;
      expect(entry.op, 'create');
      expect(entry.scopeId, owner);
    });

    test('moves once: the next start finds the row', () async {
      await store.write(SettingsKeys.legacyLanguage, 'ur');
      await prepare();

      final next = await prepare();

      expect(next.userSettings?.language, 'ur');
      expect(await db.select(db.syncQueue).get(), hasLength(1));
    });

    test('a value it does not know is dropped, and no row is made', () async {
      await store.write(SettingsKeys.legacyLanguage, 'fr');

      final local = await prepare();

      expect(local.userSettings, isNull);
      expect(local.settings.containsKey(SettingsKeys.legacyLanguage), isFalse);
      expect(await db.select(db.syncQueue).get(), isEmpty);
    });
  });
}
