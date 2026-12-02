import 'dart:math';
import 'dart:typed_data';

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

/// Where the database key is kept. The app uses [SecureKeyStore]; tests use a
/// map.
abstract interface class KeyStore {
  Future<String?> read(String name);

  Future<void> write(String name, String value);
}

/// Android Keystore-backed storage (flutter_secure_storage). Its files are
/// excluded from Auto Backup and device transfer, like the database
/// (android/app/src/main/res/xml/), so a restored phone never has a
/// database without its key.
class SecureKeyStore implements KeyStore {
  new([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String name) => _storage.read(key: name);

  @override
  Future<void> write(String name, String value) =>
      _storage.write(key: name, value: value);
}
