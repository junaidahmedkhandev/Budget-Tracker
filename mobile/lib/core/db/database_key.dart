import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:meta/meta.dart';

/// The database's 256-bit key (ADR-0002). It never leaves the phone: it lives
/// only in Android Keystore-backed secure storage and in memory.
@immutable
final class DatabaseKey {
  const new _(this._bytes);

  /// A new random key from a cryptographically secure source.
  factory generate([Random? random]) {
    final source = random ?? Random.secure();
    return DatabaseKey._(
      Uint8List.fromList(
        List<int>.generate(length, (_) => source.nextInt(256)),
      ),
    );
  }

  /// Reads the stored form (64 hex digits), or returns null if it's damaged.
  static DatabaseKey? tryParse(String? stored) {
    if (stored == null || !_hex64.hasMatch(stored)) {
      return null;
    }
    return DatabaseKey._(
      Uint8List.fromList([
        for (var i = 0; i < stored.length; i += 2)
          int.parse(stored.substring(i, i + 2), radix: 16),
      ]),
    );
  }

  static const length = 32;
  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');

  final Uint8List _bytes;

  /// The stored form: 64 lowercase hex digits.
  String get hex =>
      [for (final byte in _bytes) byte.toRadixString(16).padLeft(2, '0')]
          .join();

  /// The SQLite3MultipleCiphers raw-key form: the key is used as is, so no
  /// key derivation (64,007 PBKDF2 rounds by default) runs on every open.
  String get pragmaValue => 'raw:$hex';

  @override
  bool operator ==(Object other) => other is DatabaseKey && other.hex == hex;

  @override
  int get hashCode => hex.hashCode;

  /// Never prints the key.
  @override
  String toString() => 'DatabaseKey(…)';
}

/// The result of reading a secret. "Absent" and "unreadable" are kept apart:
/// only a secret that was never written (or was removed) is absent. One that
/// exists but can't be decrypted, for example after an OS update broke the
/// Keystore key, is unreadable, and must never be treated as lost (owner,
/// Phase 1).
sealed class StoredSecret {
  const new();
}

final class SecretPresent extends StoredSecret {
  const new(this.value);

  final String value;
}

final class SecretAbsent extends StoredSecret {
  const new();
}

final class SecretUnreadable extends StoredSecret {
  const new(this.platformCode);

  /// The plugin's error code, never its message.
  final String platformCode;
}

/// Secure storage refused to save a key. Carries the plugin's code only.
final class KeyStoreWriteFailed implements Exception {
  const new(this.platformCode);

  final String platformCode;

  @override
  String toString() => 'KeyStoreWriteFailed($platformCode)';
}

/// Secure storage couldn't list its entries or delete one. Carries the
/// operation and the plugin's code only.
final class KeyStoreFailed implements Exception {
  const new(this.operation, this.platformCode);

  /// `list` or `delete`.
  final String operation;
  final String platformCode;

  @override
  String toString() => 'KeyStoreFailed($operation:$platformCode)';
}

/// Whether [name] is a database key entry: `db.key.v1`, or a newer
/// `db.key.<stamp>.<hex>` (ADR-0002).
bool isDatabaseKeyName(String name) => name.startsWith('db.key.');

/// Where the database keys are kept. The app uses [SecureKeyStore]. An entry
/// is never overwritten, and removed in one case only: the user deleted the
/// set-aside file it opens, after a confirmation (ADR-0002 amendment, 2C).
abstract interface class KeyStore {
  Future<StoredSecret> read(String name);

  /// Throws [KeyStoreWriteFailed] when the storage refuses.
  Future<void> write(String name, String value);

  /// The names of every database key entry ([isDatabaseKeyName]), sorted,
  /// for rebuilding a damaged key record. Throws [KeyStoreFailed] (`list`)
  /// when the storage can't list them.
  Future<List<String>> databaseKeyNames();

  /// Removes [name]; nothing happens when it's absent. Only for the key of
  /// a set-aside file the user deleted. Throws [KeyStoreFailed] (`delete`).
  Future<void> delete(String name);
}

/// Android Keystore-backed storage (flutter_secure_storage 11.2.0). Its
/// files are excluded from Auto Backup and device transfer, like the
/// database (android/app/src/main/res/xml/), so a restored phone never has a
/// database without its key.
class SecureKeyStore implements KeyStore {
  new([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  /// `resetOnError` defaults to true in 11.2.0: on a failed decryption the
  /// plugin then **deletes the entry** and returns null, which would make an
  /// unreadable key look absent. Here a failure is reported instead.
  /// `migrateWithBackup` keeps a copy while the plugin migrates its own
  /// cipher after an algorithm change, and `resetOnError: false` stops a
  /// failed migration from deleting everything.
  static const androidOptions = AndroidOptions(
    resetOnError: false,
    migrateWithBackup: true,
  );

  final FlutterSecureStorage _storage;

  @override
  Future<StoredSecret> read(String name) async {
    try {
      final value = await _storage.read(key: name, aOptions: androidOptions);
      if (value != null) {
        return SecretPresent(value);
      }
      // A null value with an existing entry means it couldn't be decrypted.
      final exists = await _storage.containsKey(
        key: name,
        aOptions: androidOptions,
      );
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
      await _storage.write(key: name, value: value, aOptions: androidOptions);
    } on PlatformException catch (error) {
      throw KeyStoreWriteFailed(error.code);
    }
  }

  /// The plugin has no call that lists names only: `readAll` decrypts every
  /// entry (the sign-in secrets too), and only the names are kept. With
  /// `resetOnError: false` an entry it can't decrypt fails the whole call
  /// and deletes nothing.
  @override
  Future<List<String>> databaseKeyNames() async {
    try {
      final all = await _storage.readAll(aOptions: androidOptions);
      return all.keys.where(isDatabaseKeyName).toList()..sort();
    } on PlatformException catch (error) {
      throw KeyStoreFailed('list', error.code);
    }
  }

  @override
  Future<void> delete(String name) async {
    try {
      await _storage.delete(key: name, aOptions: androidOptions);
    } on PlatformException catch (error) {
      throw KeyStoreFailed('delete', error.code);
    }
  }
}
