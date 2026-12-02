import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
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

  /// An unreadable database that was renamed out of the way (never deleted),
  /// or null. ADR-0002 step 4: from Phase 2, a guest is offered a restore
  /// from a backup file or a fresh start for it, and a signed-in user's data
  /// is resynced.
  final File? movedAside;
}

/// Opens the encrypted app database in [filesDirectory] on a background
/// isolate (PLAN §3.4, §8, ADR-0002):
/// 1. The key comes from [keys], or a new random key is created and saved
///    **before** any database file exists, so there's never a database
///    without its key.
/// 2. An existing file is checked with that key first. If the key is missing
///    or doesn't open it, the file is renamed aside with a timestamp and a
///    new database is started. Nothing is ever deleted.
Future<OpenedDatabase> openEncryptedDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
}) async {
  final folder = Directory(
    '${filesDirectory.path}${Platform.pathSeparator}$databaseFolderName',
  );
  await folder.create(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}$databaseFileName');

  var key = DatabaseKey.tryParse(await keys.read(databaseKeyName));
  File? movedAside;
  if (file.existsSync() && (key == null || !_opens(file, key))) {
    movedAside = await _moveAside(file);
  }
  if (key == null) {
    key = DatabaseKey.generate();
    await keys.write(databaseKeyName, key.hex);
  }

  final unlockKey = key;
  final executor = NativeDatabase.createInBackground(
    file,
    setup: (database) {
      unlockConnection(database, unlockKey);
      configureConnection(database);
    },
  );
  return OpenedDatabase(executor: executor, movedAside: movedAside);
}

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
