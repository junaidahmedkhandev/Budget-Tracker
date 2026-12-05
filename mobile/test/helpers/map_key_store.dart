import 'package:kitaab/core/db/database_key.dart';

/// Secure storage in memory, for the database tests. Like the real store it
/// tells absent entries from unreadable ones. Writing over an existing entry
/// fails the test: no code path may ever overwrite a key (ADR-0002).
class MapKeyStore implements KeyStore {
  final values = <String, String>{};

  /// Entries that exist but can't be decrypted, with the plugin's code.
  final unreadable = <String, String>{};

  /// When set, every write fails with this plugin code.
  String? writeFailureCode;
  int writes = 0;

  @override
  Future<StoredSecret> read(String name) async {
    if (unreadable[name] case final code?) {
      return SecretUnreadable(code);
    }
    final value = values[name];
    return value == null ? const SecretAbsent() : SecretPresent(value);
  }

  @override
  Future<void> write(String name, String value) async {
    if (writeFailureCode case final code?) {
      throw KeyStoreWriteFailed(code);
    }
    if (values.containsKey(name) || unreadable.containsKey(name)) {
      throw StateError('A key entry was about to be overwritten: $name');
    }
    writes++;
    values[name] = value;
  }
}
