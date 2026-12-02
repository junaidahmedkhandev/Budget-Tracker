import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sqlite3/sqlite3.dart';

part 'database_connection.g.dart';

/// The database file's name in the app's support directory (which Android
/// Auto Backup excludes, step 12).
const databaseFileName = 'kitaab.db';

/// Opens the app database on a background isolate (PLAN §3.4), on first use.
QueryExecutor openAppDatabase() => LazyDatabase(() async {
  final directory = await getApplicationSupportDirectory();
  final file = File(
    '${directory.path}${Platform.pathSeparator}$databaseFileName',
  );
  return NativeDatabase.createInBackground(file, setup: configureConnection);
});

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

/// The app database. Tests override it with an in-memory one.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final database = AppDatabase(openAppDatabase());
  ref.onDispose(database.close);
  return database;
}
