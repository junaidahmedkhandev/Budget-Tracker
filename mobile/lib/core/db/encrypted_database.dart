import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/sqlite3.dart';

/// The secure-storage entry holding the database key.
const databaseKeyName = 'db.key.v1';

/// The folder for the database inside the app's files directory. Backup and
/// device transfer exclude it (android/app/src/main/res/xml/).
const databaseFolderName = 'db';

/// Unlocks an SQLite3MultipleCiphers connection with [key] and proves it
/// worked (ADR-0002):
/// - a read of the schema fails unless the key is right (`PRAGMA key` itself
///   always answers "ok");
/// - `PRAGMA cipher_salt` fails on an unencrypted database, so a plain SQLite
///   build or an unencrypted file is never used by mistake.
///
/// Throws [SqliteException] for a wrong key or an unencrypted database.
void unlockConnection(Database database, DatabaseKey key) {
  database
    ..execute("PRAGMA key = '${key.pragmaValue}'")
    ..select('SELECT count(*) FROM sqlite_master');
  final salt = database.select('PRAGMA cipher_salt');
  if (salt.isEmpty || '${salt.first.values.first ?? ''}'.isEmpty) {
    throw StateError('The database is not encrypted.');
  }
}

/// What happened when the database was opened.
@immutable
final class OpenedDatabase {
  const new({required this.executor, this.movedAside});

  final QueryExecutor executor;

  /// A database whose key was truly absent, renamed out of the way (never
  /// deleted), or the one the user chose to set aside. Null otherwise.
  /// ADR-0002 step 4: Phase 2 offers restore and resync for it.
  final File? movedAside;
}

/// Why the database can't be opened right now. The file and the key are left
/// exactly as they are: these can be temporary (a Keystore hiccup after an
/// OS update), so the user retries, and only an explicit, confirmed "start
/// fresh" sets the data aside (owner, Phase 1).
enum DatabaseUnavailableReason {
  /// Secure storage failed or couldn't decrypt the key entry.
  keyUnreadable,

  /// The key entry exists but isn't a key (damaged).
  keyDamaged,

  /// The key doesn't open the database file.
  keyMismatch,
}

final class DatabaseUnavailable implements Exception, ErrorWithCode {
  const new(this.reason, [this.platformCode]);

  final DatabaseUnavailableReason reason;

  /// The secure-storage plugin's error code, for
  /// [DatabaseUnavailableReason.keyUnreadable].
  final String? platformCode;

  /// For crash reports: the reason and the plugin's code, never a message.
  @override
  String get code =>
      ['database_unavailable', reason.name, ?platformCode].join(':');

  @override
  String toString() => 'DatabaseUnavailable($code)';
}

/// Opens the encrypted app database in [filesDirectory] on a background
/// isolate (PLAN §3.4, §8, ADR-0002):
/// - No key and no file (a new install): a new random key is saved **before**
///   the file is created, so there's never a database without its key.
/// - A key that opens the file: normal start.
/// - A key that is truly absent (never written, or removed) while the file
///   exists: the key is lost. The file is renamed aside, never deleted, and a
///   new database starts.
/// - Anything else (secure storage fails, the key entry can't be decrypted
///   or is damaged, or the key doesn't open the file) throws
///   [DatabaseUnavailable] and changes nothing.
Future<OpenedDatabase> openEncryptedDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
}) async {
  final file = await _databaseFile(filesDirectory);
  final stored = await keys.read(databaseKeyName);

  switch (stored) {
    case SecretUnreadable(:final platformCode):
      throw DatabaseUnavailable(
        DatabaseUnavailableReason.keyUnreadable,
        platformCode,
      );
    case SecretPresent(:final value):
      final key = DatabaseKey.tryParse(value);
      if (key == null) {
        throw const DatabaseUnavailable(DatabaseUnavailableReason.keyDamaged);
      }
      if (file.existsSync() && !_opens(file, key)) {
        throw const DatabaseUnavailable(DatabaseUnavailableReason.keyMismatch);
      }
      return OpenedDatabase(executor: _executor(file, key));
    case SecretAbsent():
      final movedAside = file.existsSync() ? await _moveAside(file) : null;
      final key = DatabaseKey.generate();
      await keys.write(databaseKeyName, key.hex);
      return OpenedDatabase(
        executor: _executor(file, key),
        movedAside: movedAside,
      );
  }
}

/// The recovery the user chose and confirmed on the error screen: the
/// current database is renamed aside (never deleted), a new key replaces the
/// old one, and an empty database starts. Never called automatically.
Future<OpenedDatabase> startFreshDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
}) async {
  final file = await _databaseFile(filesDirectory);
  final movedAside = file.existsSync() ? await _moveAside(file) : null;
  final key = DatabaseKey.generate();
  await keys.write(databaseKeyName, key.hex);
  return OpenedDatabase(executor: _executor(file, key), movedAside: movedAside);
}

Future<File> _databaseFile(Directory filesDirectory) async {
  final folder = Directory(
    '${filesDirectory.path}${Platform.pathSeparator}$databaseFolderName',
  );
  await folder.create(recursive: true);
  return File('${folder.path}${Platform.pathSeparator}$databaseFileName');
}

QueryExecutor _executor(File file, DatabaseKey key) =>
    NativeDatabase.createInBackground(
      file,
      setup: (database) {
        unlockConnection(database, key);
        configureConnection(database);
      },
    );

bool _opens(File file, DatabaseKey key) {
  final database = sqlite3.open(file.path);
  try {
    unlockConnection(database, key);
    return true;
  } on Object {
    return false;
  } finally {
    database.close();
  }
}

/// Renames the database and its journal files to
/// `kitaab.db.unreadable-YYYYMMDDTHHMMSS` (UTC).
Future<File> _moveAside(File file) async {
  final stamp = clock.now().toUtc().toIso8601String().replaceAll(
    RegExp('[^0-9T]'),
    '',
  );
  final target = File('${file.path}.unreadable-$stamp');
  for (final suffix in ['-journal', '-wal', '-shm']) {
    final companion = File('${file.path}$suffix');
    if (companion.existsSync()) {
      await companion.rename('${target.path}$suffix');
    }
  }
  return await file.rename(target.path);
}
