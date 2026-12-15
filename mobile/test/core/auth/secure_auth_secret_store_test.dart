import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:mocktail/mocktail.dart';

class MockStorage extends Mock implements FlutterSecureStorage;

/// The sign-in secrets use the database key's options: an entry that can't
/// be decrypted is reported, never silently deleted.
void main() {
  late MockStorage storage;
  late SecureAuthSecretStore store;

  setUpAll(() => registerFallbackValue(SecureKeyStore.androidOptions));

  setUp(() {
    storage = MockStorage();
    store = SecureAuthSecretStore(storage);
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

  test('present, absent and unreadable are told apart', () async {
    whenRead(() async => 'value');
    expect(await store.read('auth.session'), isA<SecretPresent>());

    whenRead(() async => null);
    whenContains(exists: false);
    expect(await store.read('auth.session'), isA<SecretAbsent>());

    whenContains(exists: true);
    expect(
      await store.read('auth.session'),
      isA<SecretUnreadable>().having((s) => s.platformCode, 'c', 'read_null'),
    );

    whenRead(() async => throw PlatformException(code: 'BAD_DECRYPT'));
    expect(
      await store.read('auth.session'),
      isA<SecretUnreadable>().having((s) => s.platformCode, 'c', 'BAD_DECRYPT'),
    );
    verify(
      () => storage.read(
        key: 'auth.session',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(4);
  });

  test('write and delete use the same options, and a refusal carries the '
      'plugin code only', () async {
    when(
      () => storage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => storage.delete(
        key: any(named: 'key'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenAnswer((_) async {});

    await store.write('auth.device_id', 'id');
    await store.delete('auth.session');

    verify(
      () => storage.write(
        key: 'auth.device_id',
        value: 'id',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(1);
    verify(
      () => storage.delete(
        key: 'auth.session',
        aOptions: SecureKeyStore.androidOptions,
      ),
    ).called(1);

    when(
      () => storage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenThrow(PlatformException(code: 'full', message: 'refresh-token-9'));
    when(
      () => storage.delete(
        key: any(named: 'key'),
        aOptions: any(named: 'aOptions'),
      ),
    ).thenThrow(PlatformException(code: 'locked'));

    await expectLater(
      store.write('auth.session', 'refresh-token-9'),
      throwsA(
        isA<SecretStoreFailed>()
            .having((e) => e.code, 'code', 'secret_store_failed:full')
            .having((e) => '$e', 'text', isNot(contains('refresh-token'))),
      ),
    );
    await expectLater(
      store.delete('auth.session'),
      throwsA(isA<SecretStoreFailed>()),
    );
  });
}
