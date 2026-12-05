import 'package:kitaab/core/db/app_database.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sqlite3/sqlite3.dart';

part 'database_connection.g.dart';

/// The database file's name, in the `db` folder of the app's files directory
/// (`encrypted_database.dart`).
const databaseFileName = 'kitaab.db';

/// Per-connection settings from the memory budget (PLAN §3.4), so a 1 GB
/// phone isn't asked for more: a 2 MB page cache and no memory-mapped I/O.
///
/// `temp_store` stays at the build's default, memory (`TEMP_STORE=2`): no
/// temporary file is ever written, and `sqlite3.tempDirectory` doesn't need
/// to point at a writable folder on Android. Temporary data stays small
/// because queries are paged and reports aggregate in SQL (PLAN §3.4).
/// Switching to files needs `tempDirectory` set to the app cache, proof that
/// the temp files are encrypted, and an ADR (owner, Phase 1).
void configureConnection(Database database) {
  database
    ..execute('PRAGMA cache_size = -2048')
    ..execute('PRAGMA mmap_size = 0');
}

/// The app database, opened encrypted in `main` before the first frame
/// (`openEncryptedDatabase`). Tests override it with an in-memory one.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) => throw StateError(
  'appDatabaseProvider is opened in main() before runApp and must be '
  'overridden.',
);
