import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';

/// Secure storage refused a write or a delete. Carries the plugin's code
/// only, never a value.
final class SecretStoreFailed implements Exception, ErrorWithCode {
  const new(this.platformCode);

  final String platformCode;

  @override
  String get code => 'secret_store_failed:$platformCode';

  @override
  String toString() => 'SecretStoreFailed($platformCode)';
}

/// Where the sign-in secrets are kept (2C plan §3): the device ID and the
/// session. Unlike the database keys ([KeyStore]), these entries are
/// replaced and deleted: a new sign-in replaces the session, and signing out
/// deletes it.
abstract interface class AuthSecretStore {
  Future<StoredSecret> read(String name);

  /// Writes or replaces [name]. Throws [SecretStoreFailed].
  Future<void> write(String name, String value);

  /// Removes [name]; nothing happens if it's absent. Throws
  /// [SecretStoreFailed].
  Future<void> delete(String name);
}

/// Android Keystore-backed storage (flutter_secure_storage 11.2.0), with the
/// database key's options ([SecureKeyStore.androidOptions]): an entry that
/// can't be decrypted is reported, never silently deleted. Its files are
/// excluded from backup and device transfer.
class SecureAuthSecretStore implements AuthSecretStore {
  new([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const AndroidOptions _options = SecureKeyStore.androidOptions;

  @override
  Future<StoredSecret> read(String name) async {
    try {
      final value = await _storage.read(key: name, aOptions: _options);
      if (value != null) {
        return SecretPresent(value);
      }
      final exists = await _storage.containsKey(key: name, aOptions: _options);
      return exists
          ? const SecretUnreadable('read_null')
          : const SecretAbsent();
    } on PlatformException catch (error) {
      return SecretUnreadable(error.code);
    }
  }

  @override
  Future<void> write(String name, String value) async {
    try {
      await _storage.write(key: name, value: value, aOptions: _options);
    } on PlatformException catch (error) {
      throw SecretStoreFailed(error.code);
    }
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _storage.delete(key: name, aOptions: _options);
    } on PlatformException catch (error) {
      throw SecretStoreFailed(error.code);
    }
  }
}
