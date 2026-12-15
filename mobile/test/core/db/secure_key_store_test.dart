import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:mocktail/mocktail.dart';

class MockStorage extends Mock implements FlutterSecureStorage;

/// SecureKeyStore tells "absent" from "unreadable" (owner, Phase 1), and
/// never lets flutter_secure_storage wipe the key on a read error.
void main() {
  late MockStorage storage;
  late SecureKeyStore store;

  setUpAll(() => registerFallbackValue(SecureKeyStore.androidOptions));

  setUp(() {
    storage = MockStorage();
    store = SecureKeyStore(storage);
  });

  void whenRead(Future<String?> Function() answer) => when(
    () => storage.read(
      key: any(named: 'key'),
      aOptions: any(named: 'aOptions'),
    ),
  ).thenAnswer((_) => answer());

  void whenContains({required bool exists}) => when(
    () => storage.containsKey(
      key: any(named: 'key'),
      aOptions: any(named: 'aOptions'),
    ),
  ).thenAnswer((_) async => exists);

  test('resetOnError is off, so a read error never deletes the key', () {
    final options = SecureKeyStore.androidOptions.toMap();

    expect(options['resetOnError'], 'false');
    expect(options['migrateOnAlgorithmChange'], 'true');
    expect(options['migrateWithBackup'], 'true');
  });

  test('a stored value is present', () async {
    whenRead(() async => 'abc');

    final result = await store.read('db.key.v1');

    expect(result, isA<SecretPresent>().having((s) => s.value, 'value', 'abc'));
    verify(
      () => storage.read(
        key: 'db.key.v1',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(1);
  });

  test('no value and no entry is absent', () async {
    whenRead(() async => null);
    whenContains(exists: false);

    expect(await store.read('db.key.v1'), isA<SecretAbsent>());
  });

  test('an entry that reads as null is unreadable, not absent', () async {
    whenRead(() async => null);
    whenContains(exists: true);

    expect(
      await store.read('db.key.v1'),
      isA<SecretUnreadable>().having(
        (s) => s.platformCode,
        'platformCode',
        'read_null',
      ),
    );
  });

  test('a plugin error is unreadable, with its code only', () async {
    whenRead(
      () => Future.error(
        PlatformException(
          code: 'Exception encountered',
          message: 'javax.crypto.AEADBadTagException: details',
        ),
      ),
    );

    expect(
      await store.read('db.key.v1'),
      isA<SecretUnreadable>().having(
        (s) => s.platformCode,
        'platformCode',
        'Exception encountered',
      ),
    );
  });

  test('a failing containsKey is unreadable too', () async {
    whenRead(() async => null);
    when(
      () => storage.containsKey(
        key: any(named: 'key'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenThrow(PlatformException(code: 'Exception encountered'));

    expect(await store.read('db.key.v1'), isA<SecretUnreadable>());
  });

  test('writes use the same options', () async {
    when(
      () => storage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenAnswer((_) async {});

    await store.write('db.key.v1', 'abc');

    verify(
      () => storage.write(
        key: 'db.key.v1',
        value: 'abc',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(1);
  });

  test('a refused write throws with the plugin code only', () async {
    when(
      () => storage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenThrow(
      PlatformException(code: 'KeyStoreError', message: 'details with a path'),
    );

    await expectLater(
      store.write('db.key.x', 'abc'),
      throwsA(
        isA<KeyStoreWriteFailed>()
            .having((e) => e.platformCode, 'platformCode', 'KeyStoreError')
            .having((e) => '$e', 'text', isNot(contains('details'))),
      ),
    );
  });

  test(
    'lists only the database key entries, sorted, with the same options',
    () async {
      when(() => storage.readAll(aOptions: any(named: 'aOptions'))).thenAnswer(
        (_) async => {
          'db.key.20261214T101010.aabbccdd': 'k2',
          'auth.session': '{"refreshToken":"secret"}',
          'db.key.v1': 'k1',
        },
      );

      expect(await store.databaseKeyNames(), [
        'db.key.20261214T101010.aabbccdd',
        'db.key.v1',
      ]);
      verify(() => storage.readAll(aOptions: SecureKeyStore.androidOptions))
          .called(1);
    },
  );

  test('a failed listing throws with the plugin code only', () async {
    when(() => storage.readAll(aOptions: any(named: 'aOptions'))).thenThrow(
      PlatformException(
        code: 'Exception encountered',
        message: 'details with a path',
      ),
    );

    await expectLater(
      store.databaseKeyNames(),
      throwsA(
        isA<KeyStoreFailed>()
            .having((e) => e.operation, 'operation', 'list')
            .having((e) => '$e', 'text', isNot(contains('details'))),
      ),
    );
  });

  test('deletes one entry with the same options', () async {
    when(
      () => storage.delete(
        key: any(named: 'key'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenAnswer((_) async {});

    await store.delete('db.key.x');

    verify(
      () => storage.delete(
        key: 'db.key.x',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(1);
  });

  test('a refused delete throws with the plugin code only', () async {
    when(
      () => storage.delete(
        key: any(named: 'key'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenThrow(PlatformException(code: 'KeyStoreError'));

    await expectLater(
      store.delete('db.key.x'),
      throwsA(
        isA<KeyStoreFailed>()
            .having((e) => e.operation, 'operation', 'delete')
            .having((e) => e.platformCode, 'platformCode', 'KeyStoreError'),
      ),
    );
  });
}
