import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/sqlite3.dart';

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
/// Throws [SqliteException] for a wrong key, and [DatabaseUnavailable]
/// (`fileDamaged:plaintext`) for an unencrypted database.
void unlockConnection(Database database, DatabaseKey key) {
  database
    ..execute("PRAGMA key = '${key.pragmaValue}'")
    ..select('SELECT count(*) FROM sqlite_master');
  final salt = database.select('PRAGMA cipher_salt');
  if (salt.isEmpty || '${salt.first.values.first ?? ''}'.isEmpty) {
    throw const DatabaseUnavailable(
      DatabaseUnavailableReason.fileDamaged,
      'plaintext',
    );
  }
}

/// The opened database.
@immutable
final class OpenedDatabase {
  const new({required this.executor});

  final QueryExecutor executor;
}

/// Why the database can't be opened right now (ADR-0002). Nothing is
/// changed when this is thrown: the file and every key entry stay as they
/// are, and only an explicit, confirmed "start fresh" sets the data aside.
enum DatabaseUnavailableReason {
  /// Secure storage failed, couldn't decrypt the key entry, or refused to
  /// save a new one.
  keyUnreadable,

  /// The key entry exists but isn't a key.
  keyDamaged,

  /// `SQLITE_NOTADB`: the key doesn't open the file, or its header is
  /// damaged (the two look the same).
  keyMismatch,

  /// Busy, locked, an I/O error, or can't open: likely to pass.
  temporary,

  /// No space left (`SQLITE_FULL`, or a file-system error saying so). The
  /// user has to free up space; setting the data aside needs space too.
  diskFull,

  /// The file's pages are damaged (`SQLITE_CORRUPT`), the file isn't
  /// encrypted, or the key record can't be read.
  fileDamaged,

  /// Anything else that went wrong opening or reading the database: most
  /// likely a bug (a migration that fails, say), which an update fixes.
  unexpected,
}

final class DatabaseUnavailable implements Exception, ErrorWithCode {
  const new(this.reason, [this.detail]);

  final DatabaseUnavailableReason reason;

  /// A stable code for the cause: the plugin's code, `sqlite:` and the
  /// extended result code, `fs:` and the OS error code, or a type name.
  /// Never a message.
  final String? detail;

  /// For crash reports: the reason and its detail, never a message.
  @override
  String get code => ['database_unavailable', reason.name, ?detail].join(':');

  @override
  String toString() => 'DatabaseUnavailable($code)';
}

/// What an error while opening or reading the database means (ADR-0002).
/// Errors from drift's background isolate are unwrapped first.
DatabaseUnavailable databaseFailureOf(Object error) {
  var cause = error;
  while (cause is DriftRemoteException) {
    cause = cause.remoteCause;
  }
  if (cause is _KeyCheckFailed) {
    // A key check's scratch copy failed: classified as the copy's own
    // file-system error (a full disk, say).
    cause = cause.cause;
  }
  return switch (cause) {
    DatabaseUnavailable() => cause,
    KeyStoreWriteFailed(:final platformCode) => DatabaseUnavailable(
      DatabaseUnavailableReason.keyUnreadable,
      'write:$platformCode',
    ),
    KeyStoreFailed(:final operation, :final platformCode) =>
      DatabaseUnavailable(
        DatabaseUnavailableReason.keyUnreadable,
        '$operation:$platformCode',
      ),
    SetAsideNotRestorable(:final problem, :final platformCode) =>
      DatabaseUnavailable(
        problem == SetAsideRestoreProblem.keyUnreadable
            ? DatabaseUnavailableReason.keyUnreadable
            : DatabaseUnavailableReason.keyMismatch,
        ['setAside', problem.name, ?platformCode].join(':'),
      ),
    DatabaseKeyRecordDamaged() => const DatabaseUnavailable(
      DatabaseUnavailableReason.fileDamaged,
      'keyRecord',
    ),
    SqliteException() => DatabaseUnavailable(
      _sqliteReason(cause.resultCode),
      'sqlite:${cause.extendedResultCode}',
    ),
    FileSystemException(:final osError) => DatabaseUnavailable(
      _noSpaceLeft.contains(osError?.errorCode)
          ? DatabaseUnavailableReason.diskFull
          : DatabaseUnavailableReason.temporary,
      'fs:${osError?.errorCode ?? 'none'}',
    ),
    _ => DatabaseUnavailable(
      DatabaseUnavailableReason.unexpected,
      errorTypeCode(cause),
    ),
  };
}

/// A stable name for an error's type: its code too when it has one, never
/// its message.
String errorTypeCode(Object error) =>
    ['${error.runtimeType}', if (error is ErrorWithCode) error.code].join(':');

DatabaseUnavailableReason _sqliteReason(int resultCode) => switch (resultCode) {
  SqlError.SQLITE_NOTADB => DatabaseUnavailableReason.keyMismatch,
  SqlError.SQLITE_BUSY ||
  SqlError.SQLITE_LOCKED ||
  SqlError.SQLITE_IOERR ||
  SqlError.SQLITE_CANTOPEN => DatabaseUnavailableReason.temporary,
  SqlError.SQLITE_FULL => DatabaseUnavailableReason.diskFull,
  SqlError.SQLITE_CORRUPT => DatabaseUnavailableReason.fileDamaged,
  _ => DatabaseUnavailableReason.unexpected,
};

/// OS error codes for "no space left": ENOSPC (28) on Android and Linux;
/// ERROR_HANDLE_DISK_FULL (39) and ERROR_DISK_FULL (112) on Windows, where
/// the tests run.
const _noSpaceLeft = {28, 39, 112};

/// The steps of a set-aside, a new install, a key-record rebuild, a restore
/// and a delete, for tests that stop the process between any two of them
/// (ADR-0002).
enum DatabaseStep {
  /// A new key entry was written and read back.
  keyWritten,

  /// The key record says which file is about to be set aside (`pending`).
  setAsideRecorded,

  /// One file (a journal, or the database itself) was renamed aside.
  fileMoved,

  /// The key record was written: the new key current with nothing pending,
  /// a rebuilt record, or a record without a deleted file.
  recordUpdated,

  /// A damaged key record was copied aside before being replaced.
  recordCopied,

  /// One file of a restored database was moved to `kitaab.db`.
  fileRestored,

  /// One file of a deleted set-aside database was deleted.
  fileDeleted,

  /// The key entry of a deleted set-aside database was removed.
  keyDeleted,

  /// A copy of a database (or of its journal) was made in a scratch folder
  /// to try a key on: deleted when the check ends, or by the next open.
  keyCheckCopied,
}

typedef DatabaseStepHook = void Function(DatabaseStep step);

/// Opens the encrypted app database in [filesDirectory] on a background
/// isolate (PLAN §3.4, §8, ADR-0002). The key record says which key entry
/// opens `kitaab.db`; without a record, that's `db.key.v1` (an install from
/// before the record, which opens unchanged).
/// - A damaged key record is rebuilt when a stored `db.key.*` entry opens
///   `kitaab.db` (2C): the damaged record is copied aside, never deleted.
///   When none does, the damage is reported and nothing changes.
/// - A set-aside or a restore that was interrupted is finished first.
/// - No key and no file (a new install): a new key entry is saved and read
///   back, then recorded, **before** the file is created.
/// - A key that opens the file: normal start.
/// - A key that is truly absent (never written, or removed) while the file
///   exists: the key is lost. The file is set aside, never deleted, and a
///   new database starts under a new key entry.
/// - Anything else throws [DatabaseUnavailable] and changes nothing.
///
/// Throws only [DatabaseUnavailable].
Future<OpenedDatabase> openEncryptedDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
  @visibleForTesting DatabaseStepHook? debugAfterStep,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, debugAfterStep);
  folder.sweepKeyChecks();
  final record = await folder.finishPending(await folder.readOrRebuild(keys));
  final currentKey = record?.currentKey ?? legacyDatabaseKeyName;

  switch (await keys.read(currentKey)) {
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
      if (folder.databaseExists) {
        _check(folder.database, key);
      }
      return OpenedDatabase(executor: _executor(folder.database, key));
    case SecretAbsent():
      final key = await folder.replaceDatabase(
        keys,
        record: record ?? folder.legacyRecord(),
        oldKey: currentKey,
        reason: SetAsideReason.keyAbsent,
      );
      return OpenedDatabase(executor: _executor(folder.database, key));
  }
});

/// The recovery the user chose and confirmed on the error screen: the
/// current database is set aside (never deleted) together with its key
/// entry, and an empty database starts under a new key entry. Never called
/// automatically. A damaged key record is copied aside, and the record that
/// replaces it lists the set-aside files with whichever stored key entry
/// opens each (2C).
///
/// Throws only [DatabaseUnavailable].
Future<OpenedDatabase> startFreshDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
  @visibleForTesting DatabaseStepHook? debugAfterStep,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, debugAfterStep);
  folder.sweepKeyChecks();
  DatabaseKeyRecord? record;
  String? oldKey;
  try {
    record = folder.records.read();
    oldKey = record?.currentKey ?? legacyDatabaseKeyName;
  } on DatabaseKeyRecordDamaged {
    final names = await folder.storedKeyNames(keys);
    oldKey = await folder.keyOpeningDatabase(names, keys);
    record = DatabaseKeyRecord(
      currentKey: legacyDatabaseKeyName,
      setAside: await folder.scanSetAside(names, keys),
    );
    await folder.copyDamagedRecordAside();
  }

  if (record != null && (record.pending != null || record.restoring != null)) {
    final wasRestore =
        record.restoring != null || record.pending?.restoreFrom != null;
    record = await folder.finishPending(record);
    if (!wasRestore) {
      // A start fresh that was interrupted: finishing it is this start
      // fresh. (An interrupted restore is finished, then set aside below.)
      final key = switch (await keys.read(record!.currentKey)) {
        SecretPresent(:final value) => DatabaseKey.tryParse(value),
        _ => null,
      };
      if (key == null) {
        throw const DatabaseUnavailable(
          DatabaseUnavailableReason.keyUnreadable,
          'write:verify',
        );
      }
      return OpenedDatabase(executor: _executor(folder.database, key));
    }
    oldKey = record!.currentKey;
  }

  final key = await folder.replaceDatabase(
    keys,
    record: record ?? folder.legacyRecord(),
    oldKey: oldKey,
    reason: SetAsideReason.startFresh,
  );
  return OpenedDatabase(executor: _executor(folder.database, key));
});

/// A database file set aside on this phone, as the set-aside data manager
/// shows it (2C plan §2.3).
@immutable
final class SetAsideFile {
  const new({
    required this.file,
    required this.reason,
    required this.at,
    required this.bytes,
    required this.hasKey,
  });

  /// Its name in the database folder: what restore and delete take.
  final String file;
  final SetAsideReason reason;

  /// When it was set aside, when known.
  final DateTime? at;

  /// Its size with SQLite's files next to it.
  final int bytes;

  /// Whether the record names a key entry for it. Without one it can't be
  /// restored, only deleted.
  final bool hasKey;
}

/// Why a set-aside file can't be restored.
enum SetAsideRestoreProblem {
  /// It's no longer in the record or the folder.
  gone,

  /// No key entry is recorded for it, or that entry is gone or isn't a key.
  noKey,

  /// Secure storage couldn't read its key entry: it may work later.
  keyUnreadable,

  /// Its key doesn't open it, or it isn't an encrypted database.
  keyDoesNotOpen,

  /// Its key opens it, but its pages are damaged.
  damaged,
}

/// A set-aside file that can't be restored. Nothing was changed.
final class SetAsideNotRestorable implements Exception, ErrorWithCode {
  const new(this.problem, [this.platformCode]);

  final SetAsideRestoreProblem problem;

  /// The plugin's code when the key entry was unreadable.
  final String? platformCode;

  @override
  String get code =>
      ['set_aside_not_restorable', problem.name, ?platformCode].join(':');

  @override
  String toString() => 'SetAsideNotRestorable($code)';
}

/// The set-aside files on this phone whose file is still there, oldest
/// first. Reads only: nothing is written, even for an install from before
/// the key record.
///
/// Throws only [DatabaseUnavailable] (a damaged record: `fileDamaged`).
Future<List<SetAsideFile>> listSetAsideDatabases({
  required Directory filesDirectory,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, null);
  final record = folder.records.read() ?? folder.legacyRecord();
  return [
    for (final entry in record.setAside)
      if (folder.exists(entry.file))
        SetAsideFile(
          file: entry.file,
          reason: entry.reason,
          at: entry.at,
          bytes: folder.sizeOf(entry.file),
          hasKey: entry.key != null,
        ),
  ];
});

/// Whether [file] can be restored, checked without changing anything: null
/// when it can, or why not.
///
/// Throws only [DatabaseUnavailable].
Future<SetAsideRestoreProblem?> checkSetAsideRestorable({
  required Directory filesDirectory,
  required KeyStore keys,
  required String file,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, null);
  final record = folder.records.read() ?? folder.legacyRecord();
  try {
    await folder.restorableKey(record, file, keys);
    return null;
  } on SetAsideNotRestorable catch (refused) {
    return refused.problem;
  }
});

/// Makes the set-aside [file] the current database, after the user
/// confirmed it (2C plan §2.3). Its key must open it first; otherwise
/// nothing changes. Then, in order, each step safe to interrupt:
/// 1. the record notes the pending set-aside of the current database
///    (`replaced`) and which file comes back (`restoreFrom`);
/// 2. the current database's files are renamed aside;
/// 3. the record names the restored file's key as current, with the file
///    `restoring`;
/// 4. the restored file's journals, then the file, are renamed to
///    `kitaab.db`;
/// 5. the record drops `restoring`.
/// Every open finishes steps 2–5 before anything opens the database.
///
/// Throws only [DatabaseUnavailable].
Future<OpenedDatabase> restoreSetAsideDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
  required String file,
  @visibleForTesting DatabaseStepHook? debugAfterStep,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, debugAfterStep);
  final record = (await folder.finishPending(
    folder.records.read() ?? folder.legacyRecord(),
  ))!;
  final (:name, :key) = await folder.restorableKey(record, file, keys);

  final pending = DatabaseKeyRecord(
    currentKey: record.currentKey,
    setAside: record.setAside,
    pending: PendingSetAside(
      target: '$databaseFileName.set-aside-${_stamp()}-${_randomHex()}',
      oldKey: record.currentKey,
      newKey: name,
      reason: SetAsideReason.replaced,
      at: clock.now().toUtc(),
      restoreFrom: file,
    ),
  );
  await folder.records.write(pending);
  debugAfterStep?.call(DatabaseStep.setAsideRecorded);
  await folder.finishPending(pending);
  return OpenedDatabase(executor: _executor(folder.database, key));
});

/// Deletes the set-aside [file] for good, after the user confirmed it (2C
/// plan §2.3): its journals and the file, then its key entry, then its
/// line in the record. A key entry is removed only when nothing else uses
/// it: not the current database, nor another set-aside file. A file whose
/// deletion was interrupted (its record line left, the file gone) is
/// finished here too. Never runs while a set-aside or restore is
/// unfinished: the next open finishes those first.
///
/// Throws only [DatabaseUnavailable].
Future<void> deleteSetAsideDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
  required String file,
  @visibleForTesting DatabaseStepHook? debugAfterStep,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, debugAfterStep);
  final record = folder.records.read() ?? folder.legacyRecord();
  if (record.pending != null || record.restoring != null) {
    throw StateError('A set-aside or a restore is unfinished.');
  }
  final removing = [
    for (final entry in record.setAside)
      if (entry.file == file || !folder.exists(entry.file)) entry,
  ];
  if (removing.isEmpty) {
    return;
  }
  final keeping = [
    for (final entry in record.setAside)
      if (!removing.contains(entry)) entry,
  ];
  final inUse = {record.currentKey, for (final entry in keeping) ?entry.key};

  for (final entry in removing) {
    await folder.deleteFiles(entry.file);
  }
  for (final name in {for (final entry in removing) ?entry.key}) {
    if (!inUse.contains(name)) {
      await keys.delete(name);
      debugAfterStep?.call(DatabaseStep.keyDeleted);
    }
  }
  await folder.records.write(
    DatabaseKeyRecord(currentKey: record.currentKey, setAside: keeping),
  );
  debugAfterStep?.call(DatabaseStep.recordUpdated);
});

/// Runs [body], turning anything it throws into [DatabaseUnavailable] with
/// the original stack trace.
Future<T> _classified<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on Object catch (error, stackTrace) {
    Error.throwWithStackTrace(databaseFailureOf(error), stackTrace);
  }
}

/// The `db` folder: `kitaab.db`, its journal files, set-aside files and the
/// key record.
final class _DatabaseFolder {
  new _(this.directory, this._afterStep)
    : records = DatabaseKeyRecordFile(directory);

  static Future<_DatabaseFolder> open(
    Directory filesDirectory,
    DatabaseStepHook? afterStep,
  ) async {
    final directory = Directory(
      '${filesDirectory.path}${Platform.pathSeparator}$databaseFolderName',
    );
    await directory.create(recursive: true);
    return _DatabaseFolder._(directory, afterStep);
  }

  /// The database file, then the files SQLite keeps next to it.
  static const _companions = ['-journal', '-wal', '-shm'];
  static const _legacyPrefix = '$databaseFileName.unreadable-';
  static const _setAsidePrefix = '$databaseFileName.set-aside-';

  final Directory directory;
  final DatabaseKeyRecordFile records;
  final DatabaseStepHook? _afterStep;

  File _file(String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  File get database => _file(databaseFileName);

  /// Whether anything is at the database's path, whatever its type, so a
  /// folder there isn't mistaken for "no database".
  bool get databaseExists => _exists(database.path);

  static bool _exists(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// The record an install from before the key record implies, listing the
  /// files the old version set aside (their keys were lost then).
  DatabaseKeyRecord legacyRecord() => DatabaseKeyRecord(
    currentKey: legacyDatabaseKeyName,
    setAside: [
      for (final name
          in directory
              .listSync()
              .map((entry) => entry.uri.pathSegments.last)
              .where(
                (name) =>
                    name.startsWith(_legacyPrefix) &&
                    !_companions.any(name.endsWith),
              )
              .toList()
            ..sort())
        SetAsideDatabase(file: name, key: null, reason: SetAsideReason.legacy),
    ],
  );

  /// Starts an empty database under a new key entry (ADR-0002). If a
  /// database file exists, it's set aside with [oldKey] first:
  /// 1. a new key entry is written and read back;
  /// 2. the record notes the pending set-aside;
  /// 3. the journal files, then the database, are renamed aside;
  /// 4. the record names the new key as current.
  /// A killed process at any point loses nothing: the next open finishes a
  /// pending set-aside before anything opens the database.
  Future<DatabaseKey> replaceDatabase(
    KeyStore keys, {
    required DatabaseKeyRecord record,
    required String? oldKey,
    required SetAsideReason reason,
  }) async {
    final (:name, :key) = await _newKey(keys);
    _afterStep?.call(DatabaseStep.keyWritten);

    if (!databaseExists) {
      await records.write(
        DatabaseKeyRecord(currentKey: name, setAside: record.setAside),
      );
      _afterStep?.call(DatabaseStep.recordUpdated);
      return key;
    }

    final pending = DatabaseKeyRecord(
      currentKey: record.currentKey,
      setAside: record.setAside,
      pending: PendingSetAside(
        target: '$databaseFileName.set-aside-${_stamp()}-${_randomHex()}',
        oldKey: oldKey,
        newKey: name,
        reason: reason,
        at: clock.now().toUtc(),
      ),
    );
    await records.write(pending);
    _afterStep?.call(DatabaseStep.setAsideRecorded);
    await finishSetAside(pending);
    return key;
  }

  /// Moves whatever of the database is still at its path to the pending
  /// target, then records the result. For a restore, the record then names
  /// the restored file as `restoring` (and no longer lists it as set
  /// aside). Safe to run again after any step.
  Future<DatabaseKeyRecord> finishSetAside(DatabaseKeyRecord record) async {
    final pending = record.pending!;
    for (final suffix in [..._companions, '']) {
      final from = _file('$databaseFileName$suffix');
      if (!_exists(from.path)) {
        continue;
      }
      final to = _file('${pending.target}$suffix');
      if (_exists(to.path)) {
        // Never overwrite: something unexpected is there.
        throw StateError('The set-aside target already exists.');
      }
      await from.rename(to.path);
      _afterStep?.call(DatabaseStep.fileMoved);
    }

    final done = DatabaseKeyRecord(
      currentKey: pending.newKey,
      setAside: [
        for (final entry in record.setAside)
          if (entry.file != pending.restoreFrom) entry,
        if (_exists(_file(pending.target).path))
          SetAsideDatabase(
            file: pending.target,
            key: pending.oldKey,
            reason: pending.reason,
            at: pending.at,
          ),
      ],
      restoring: pending.restoreFrom,
    );
    await records.write(done);
    _afterStep?.call(DatabaseStep.recordUpdated);
    return done;
  }

  /// Moves whatever of the restored file is still at its set-aside name to
  /// `kitaab.db` (journals first), then records that nothing is left to
  /// move. Safe to run again after any step.
  Future<DatabaseKeyRecord> finishRestore(DatabaseKeyRecord record) async {
    final restoring = record.restoring!;
    for (final suffix in [..._companions, '']) {
      final from = _file('$restoring$suffix');
      if (!_exists(from.path)) {
        continue;
      }
      final to = _file('$databaseFileName$suffix');
      if (_exists(to.path)) {
        throw StateError('The database path is already taken.');
      }
      await from.rename(to.path);
      _afterStep?.call(DatabaseStep.fileRestored);
    }
    final done = DatabaseKeyRecord(
      currentKey: record.currentKey,
      setAside: record.setAside,
    );
    await records.write(done);
    _afterStep?.call(DatabaseStep.recordUpdated);
    return done;
  }

  /// Finishes an interrupted set-aside, then an interrupted restore.
  Future<DatabaseKeyRecord?> finishPending(DatabaseKeyRecord? record) async {
    var current = record;
    if (current?.pending != null) {
      current = await finishSetAside(current!);
    }
    if (current?.restoring != null) {
      current = await finishRestore(current!);
    }
    return current;
  }

  /// The record. A damaged one is rebuilt when a stored key entry opens
  /// `kitaab.db`: the damaged record is copied aside, and the new one names
  /// that entry as current and lists the set-aside files in the folder,
  /// each with the entry that opens it (or none). Otherwise the damage is
  /// reported as before, and nothing changes.
  Future<DatabaseKeyRecord?> readOrRebuild(KeyStore keys) async {
    try {
      return records.read();
    } on DatabaseKeyRecordDamaged {
      if (!databaseExists) {
        rethrow;
      }
      final names = await keys.databaseKeyNames();
      final match = await _keyOpening(database, names, keys);
      final current = match.name;
      if (current == null) {
        if (match.unreadable case final platformCode?) {
          // One of them may open it once the storage recovers.
          throw DatabaseUnavailable(
            DatabaseUnavailableReason.keyUnreadable,
            platformCode,
          );
        }
        rethrow;
      }
      final rebuilt = DatabaseKeyRecord(
        currentKey: current,
        setAside: await scanSetAside(names, keys),
      );
      await copyDamagedRecordAside();
      await records.write(rebuilt);
      _afterStep?.call(DatabaseStep.recordUpdated);
      return rebuilt;
    }
  }

  Future<void> copyDamagedRecordAside() async {
    await records.copyDamagedAside('${_stamp()}-${_randomHex()}');
    _afterStep?.call(DatabaseStep.recordCopied);
  }

  /// Every stored database key entry's name; none when the storage can't
  /// list them (start fresh goes on without the keys of set-aside files).
  Future<List<String>> storedKeyNames(KeyStore keys) async {
    try {
      return await keys.databaseKeyNames();
    } on KeyStoreFailed {
      return const [];
    }
  }

  /// The stored entry that opens `kitaab.db`, if any; null when none does
  /// or the file can't be read. A key check that can't make its scratch copy
  /// throws instead: start fresh must not set the file aside without its key.
  Future<String?> keyOpeningDatabase(List<String> names, KeyStore keys) async {
    if (!databaseExists) {
      return null;
    }
    try {
      return (await _keyOpening(database, names, keys)).name;
    } on _KeyCheckFailed catch (failed) {
      throw failed.cause;
    } on SqliteException {
      return null;
    } on FileSystemException {
      return null;
    } on DatabaseUnavailable {
      return null;
    }
  }

  /// The set-aside files in the folder (this version's and older ones),
  /// each with the stored entry that opens it, for a rebuilt record. Their
  /// reasons were in the damaged record; the time comes from the name.
  Future<List<SetAsideDatabase>> scanSetAside(
    List<String> names,
    KeyStore keys,
  ) async {
    final files =
        directory
            .listSync()
            .map((entry) => entry.uri.pathSegments.last)
            .where(
              (name) =>
                  (name.startsWith(_setAsidePrefix) ||
                      name.startsWith(_legacyPrefix)) &&
                  !_companions.any(name.endsWith),
            )
            .toList()
          ..sort();
    return [
      for (final name in files)
        SetAsideDatabase(
          file: name,
          key: await _keyOpeningQuietly(_file(name), names, keys),
          reason: name.startsWith(_legacyPrefix)
              ? SetAsideReason.legacy
              : SetAsideReason.recordRebuilt,
          at: _setAsideTime(name),
        ),
    ];
  }

  Future<String?> _keyOpeningQuietly(
    File file,
    List<String> names,
    KeyStore keys,
  ) async {
    try {
      return (await _keyOpening(file, names, keys)).name;
    } on _KeyCheckFailed catch (failed) {
      // No scratch copy (a full disk, say): reported like any other open
      // failure, so no file is recorded without the key that opens it.
      throw failed.cause;
    } on SqliteException {
      return null;
    } on FileSystemException {
      return null;
    } on DatabaseUnavailable {
      return null;
    }
  }

  /// The first of [names] whose key opens [file], and the code of the first
  /// entry that couldn't be read. Every key is tried on copies only
  /// ([_firstOpening]), so a wrong key never touches the real files.
  /// Other errors are thrown.
  Future<({String? name, String? unreadable})> _keyOpening(
    File file,
    List<String> names,
    KeyStore keys,
  ) async {
    if (_isPlaintext(file)) {
      return (name: null, unreadable: null);
    }
    String? unreadable;
    final candidates = <(String, DatabaseKey)>[];
    for (final name in names) {
      switch (await keys.read(name)) {
        case SecretUnreadable(:final platformCode):
          unreadable ??= platformCode;
        case SecretAbsent():
          break;
        case SecretPresent(:final value):
          if (DatabaseKey.tryParse(value) case final key?) {
            candidates.add((name, key));
          }
      }
    }
    final match = await _firstOpening(file, [
      for (final (_, key) in candidates) key,
    ]);
    if (match == null) {
      return (name: null, unreadable: unreadable);
    }
    return (name: candidates[match.index].$1, unreadable: null);
  }

  /// Folders for key checks start with this; the next open deletes any a
  /// killed process left.
  static const _keyCheckPrefix = 'key-check-';

  /// Deletes the scratch folders of key checks a killed process left.
  /// Called only where the database is opened, before anything else runs,
  /// so no check in progress can lose its folder.
  void sweepKeyChecks() {
    for (final entry in directory.listSync(followLinks: false)) {
      if (entry is Directory &&
          entry.uri.pathSegments
              .lastWhere((segment) => segment.isNotEmpty)
              .startsWith(_keyCheckPrefix)) {
        try {
          entry.deleteSync(recursive: true);
        } on FileSystemException {
          // Tried again at the next open.
        }
      }
    }
  }

  /// Which of [candidates], if any, opens the encrypted [file], judged on
  /// copies in a scratch folder so a wrong key never touches the real files
  /// (ADR-0002 amendment). In SQLite3 Multiple Ciphers 2.7.1 a wrong key
  /// fails page 1's MAC with `SQLITE_NOTADB`, but any other page's with
  /// `SQLITE_CORRUPT`; and with a hot journal, SQLite rolls the journal back
  /// before it reads page 1: it truncates the file to its size before the
  /// interrupted transaction, then fails on the first record that isn't
  /// page 1 with `SQLITE_CORRUPT`. So:
  /// 1. Each key opens a copy of the file alone, read-only: without a
  ///    journal the first page decrypted is page 1, so a wrong key always
  ///    ends in `SQLITE_NOTADB`, and a key that gets past it is the right
  ///    one (`yes`, or `damaged` when later pages fail).
  /// 2. If no key opened it cleanly and the file has a journal (an
  ///    interrupted write, which can leave page 1 half-written): a key that
  ///    step 1 found damaged, or else each key, opens fresh copies of the
  ///    file and its journal, rollback included. Only a clean open counts
  ///    here: `SQLITE_CORRUPT` is what a wrong key gives with a journal.
  /// The scratch folder is deleted at the end. A copy that can't be made
  /// (a full disk, say) throws [_KeyCheckFailed], with the real files
  /// untouched.
  Future<({int index, _Opens opens})?> _firstOpening(
    File file,
    List<DatabaseKey> candidates,
  ) async {
    if (candidates.isEmpty) {
      return null;
    }
    final Directory scratch;
    try {
      scratch = await Directory(
        _file('$_keyCheckPrefix${_stamp()}-${_randomHex()}').path,
      ).create();
    } on FileSystemException catch (error) {
      throw _KeyCheckFailed(error);
    }
    try {
      final copy = File(
        '${scratch.path}${Platform.pathSeparator}$databaseFileName',
      );
      final journal = File('${file.path}-journal');

      Future<void> copyIn({required bool withJournal}) async {
        try {
          for (final suffix in _companions) {
            final stale = File('${copy.path}$suffix');
            if (stale.existsSync()) {
              stale.deleteSync();
            }
          }
          await file.copy(copy.path);
          if (withJournal) {
            await journal.copy('${copy.path}-journal');
          }
          _afterStep?.call(DatabaseStep.keyCheckCopied);
        } on FileSystemException catch (error) {
          throw _KeyCheckFailed(error);
        }
      }

      await copyIn(withJournal: false);
      ({int index, _Opens opens})? found;
      for (var index = 0; index < candidates.length; index++) {
        final opens = _opens(copy, candidates[index], readOnly: true);
        if (opens != _Opens.no) {
          found = (index: index, opens: opens);
          break;
        }
      }
      if (found?.opens == _Opens.yes || !_exists(journal.path)) {
        return found;
      }
      final retry = switch (found) {
        (:final index, opens: _) => [index],
        null => [for (var index = 0; index < candidates.length; index++) index],
      };
      for (final index in retry) {
        await copyIn(withJournal: true);
        if (_opens(copy, candidates[index]) == _Opens.yes) {
          return (index: index, opens: _Opens.yes);
        }
      }
      return found;
    } finally {
      try {
        scratch.deleteSync(recursive: true);
      } on FileSystemException {
        // The next open deletes it.
      }
    }
  }

  /// `yyyyMMddTHHmmss` in a set-aside file's name, as UTC.
  static DateTime? _setAsideTime(String name) {
    final match = RegExp(
      r'^.+\.set-aside-(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})-',
    ).firstMatch(name);
    if (match == null) {
      return null;
    }
    final [year, month, day, hour, minute, second] = [
      for (var group = 1; group <= 6; group++) int.parse(match.group(group)!),
    ];
    return DateTime.utc(year, month, day, hour, minute, second);
  }

  bool exists(String name) => _exists(_file(name).path);

  /// The file's size with its journals.
  int sizeOf(String name) => [
    for (final suffix in ['', ..._companions])
      if (_file('$name$suffix') case final file when file.existsSync())
        file.lengthSync(),
  ].fold(0, (sum, length) => sum + length);

  /// The key entry and key that open the set-aside [file], or throws
  /// [SetAsideNotRestorable]. Changes nothing.
  Future<({String name, DatabaseKey key})> restorableKey(
    DatabaseKeyRecord record,
    String file,
    KeyStore keys,
  ) async {
    final entry = record.setAside.where((entry) => entry.file == file);
    if (entry.isEmpty || !exists(file)) {
      throw const SetAsideNotRestorable(SetAsideRestoreProblem.gone);
    }
    final name = entry.first.key;
    if (name == null) {
      throw const SetAsideNotRestorable(SetAsideRestoreProblem.noKey);
    }
    final key = switch (await keys.read(name)) {
      SecretUnreadable(:final platformCode) => throw SetAsideNotRestorable(
        SetAsideRestoreProblem.keyUnreadable,
        platformCode,
      ),
      SecretAbsent() => null,
      SecretPresent(:final value) => DatabaseKey.tryParse(value),
    };
    if (key == null) {
      throw const SetAsideNotRestorable(SetAsideRestoreProblem.noKey);
    }
    final target = _file(file);
    if (_isPlaintext(target)) {
      throw const SetAsideNotRestorable(SetAsideRestoreProblem.keyDoesNotOpen);
    }
    final ({int index, _Opens opens})? found;
    try {
      found = await _firstOpening(target, [key]);
    } on _KeyCheckFailed catch (failed) {
      throw failed.cause;
    }
    switch (found?.opens) {
      case _Opens.yes:
        return (name: name, key: key);
      case _Opens.damaged:
        throw const SetAsideNotRestorable(SetAsideRestoreProblem.damaged);
      case _Opens.no || null:
        throw const SetAsideNotRestorable(
          SetAsideRestoreProblem.keyDoesNotOpen,
        );
    }
  }

  /// Deletes a set-aside file's journals, then the file.
  Future<void> deleteFiles(String name) async {
    for (final suffix in [..._companions, '']) {
      final file = _file('$name$suffix');
      if (_exists(file.path)) {
        await file.delete();
        _afterStep?.call(DatabaseStep.fileDeleted);
      }
    }
  }

  /// A new random key under a new entry, read back before it's used. An
  /// existing entry is never overwritten.
  static Future<({String name, DatabaseKey key})> _newKey(KeyStore keys) async {
    final name = 'db.key.${_stamp()}.${_randomHex()}';
    switch (await keys.read(name)) {
      case SecretAbsent():
        break;
      case SecretUnreadable(:final platformCode):
        throw DatabaseUnavailable(
          DatabaseUnavailableReason.keyUnreadable,
          platformCode,
        );
      case SecretPresent():
        throw StateError('A new key entry name is already taken.');
    }
    final key = DatabaseKey.generate();
    await keys.write(name, key.hex);
    final stored = await keys.read(name);
    if (stored is! SecretPresent || stored.value != key.hex) {
      throw const DatabaseUnavailable(
        DatabaseUnavailableReason.keyUnreadable,
        'write:verify',
      );
    }
    return (name: name, key: key);
  }
}

/// `yyyyMMddTHHmmss`, UTC.
String _stamp() => clock
    .now()
    .toUtc()
    .toIso8601String()
    .replaceAll(RegExp('[^0-9T]'), '')
    .substring(0, 15);

String _randomHex() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 4; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

QueryExecutor _executor(File file, DatabaseKey key) =>
    NativeDatabase.createInBackground(
      file,
      setup: (database) {
        unlockConnection(database, key);
        configureConnection(database);
      },
    );

/// The plaintext SQLite header. An encrypted file never starts with it
/// (ADR-0002 spike).
const _plaintextHeader = 'SQLite format 3\u0000';

/// Proves [key] opens [file], or throws the classified reason. A plaintext
/// file is refused without being opened.
void _check(File file, DatabaseKey key, {bool readOnly = false}) {
  if (_isPlaintext(file)) {
    throw const DatabaseUnavailable(
      DatabaseUnavailableReason.fileDamaged,
      'plaintext',
    );
  }
  final database = sqlite3.open(
    file.path,
    mode: readOnly ? OpenMode.readOnly : OpenMode.readWriteCreate,
  );
  try {
    unlockConnection(database, key);
  } finally {
    database.close();
  }
}

bool _isPlaintext(File file) {
  final handle = file.openSync();
  try {
    final header = handle.readSync(_plaintextHeader.length);
    return String.fromCharCodes(header) == _plaintextHeader;
  } finally {
    handle.closeSync();
  }
}

enum _Opens { yes, damaged, no }

/// What [key] does to the encrypted [file], which is always a scratch copy
/// ([_DatabaseFolder._firstOpening]): `SQLITE_NOTADB` is `no`,
/// `SQLITE_CORRUPT` `damaged`; other errors are thrown. What `damaged`
/// proves depends on the copy: without a journal, that the key is the right
/// one (it got past page 1); with one, nothing (a wrong key fails a journal
/// record that way). [readOnly] for a copy without a journal, so the copy is
/// never written and serves every key.
_Opens _opens(File file, DatabaseKey key, {bool readOnly = false}) {
  try {
    _check(file, key, readOnly: readOnly);
    return _Opens.yes;
  } on SqliteException catch (error) {
    return switch (error.resultCode) {
      SqlError.SQLITE_NOTADB => _Opens.no,
      SqlError.SQLITE_CORRUPT => _Opens.damaged,
      _ => throw error,
    };
  }
}

/// A key check couldn't make its scratch copy; the real files are untouched.
/// [cause] is reported like any other open failure.
final class _KeyCheckFailed implements Exception {
  const new(this.cause);

  final FileSystemException cause;
}
