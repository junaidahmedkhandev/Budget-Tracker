import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/db/database_key.dart';

/// The sign-in secret store in memory. Like the real one it tells absent
/// entries from unreadable ones, and it can be made to refuse.
class MapAuthSecretStore implements AuthSecretStore {
  final values = <String, String>{};

  /// Entries that exist but can't be decrypted, with the plugin's code.
  final unreadable = <String, String>{};

  /// When set, every write fails with this plugin code.
  String? writeFailureCode;

  /// When set, every delete fails with this plugin code.
  String? deleteFailureCode;

  /// Every write, in order, as (name, value).
  final writes = <(String, String)>[];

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
      throw SecretStoreFailed(code);
    }
    writes.add((name, value));
    unreadable.remove(name);
    values[name] = value;
  }

  @override
  Future<void> delete(String name) async {
    if (deleteFailureCode case final code?) {
      throw SecretStoreFailed(code);
    }
    unreadable.remove(name);
    values.remove(name);
  }
}
