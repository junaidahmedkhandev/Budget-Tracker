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
  return switch (cause) {
    DatabaseUnavailable() => cause,
    KeyStoreWriteFailed(:final platformCode) => DatabaseUnavailable(
      DatabaseUnavailableReason.keyUnreadable,
      'write:$platformCode',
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

/// The steps of a set-aside or a new install, for tests that stop the
/// process between any two of them (ADR-0002).
enum DatabaseStep {
  /// A new key entry was written and read back.
  keyWritten,

  /// The key record says which file is about to be set aside (`pending`).
  setAsideRecorded,

  /// One file (a journal, or the database itself) was renamed aside.
  fileMoved,

  /// The key record names the new key as current, with nothing pending.
  recordUpdated,
}

typedef DatabaseStepHook = void Function(DatabaseStep step);

/// Opens the encrypted app database in [filesDirectory] on a background
/// isolate (PLAN §3.4, §8, ADR-0002). The key record says which key entry
/// opens `kitaab.db`; without a record, that's `db.key.v1` (an install from
/// before the record, which opens unchanged).
/// - A set-aside that was interrupted is finished first.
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
  var record = folder.records.read();
  if (record?.pending != null) {
    record = await folder.finishSetAside(record!);
  }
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
/// automatically. A damaged key record is set aside too.
///
/// Throws only [DatabaseUnavailable].
Future<OpenedDatabase> startFreshDatabase({
  required Directory filesDirectory,
  required KeyStore keys,
  @visibleForTesting DatabaseStepHook? debugAfterStep,
}) => _classified(() async {
  final folder = await _DatabaseFolder.open(filesDirectory, debugAfterStep);
  DatabaseKeyRecord? record;
  var recordDamaged = false;
  try {
    record = folder.records.read();
  } on DatabaseKeyRecordDamaged {
    await folder.records.moveDamagedAside(_stamp());
    recordDamaged = true;
  }

  if (record?.pending != null) {
    // A start fresh that was interrupted: finishing it is this start fresh.
    record = await folder.finishSetAside(record!);
    final key = switch (await keys.read(record.currentKey)) {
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

  final key = await folder.replaceDatabase(
    keys,
    record: record ?? folder.legacyRecord(),
    oldKey: recordDamaged
        ? null
        : (record?.currentKey ?? legacyDatabaseKeyName),
    reason: SetAsideReason.startFresh,
  );
  return OpenedDatabase(executor: _executor(folder.database, key));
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
  /// target, then records the result. Safe to run again after any step.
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
        ...record.setAside,
        if (_exists(_file(pending.target).path))
          SetAsideDatabase(
            file: pending.target,
            key: pending.oldKey,
            reason: pending.reason,
            at: pending.at,
          ),
      ],
    );
    await records.write(done);
    _afterStep?.call(DatabaseStep.recordUpdated);
    return done;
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
void _check(File file, DatabaseKey key) {
  if (_isPlaintext(file)) {
    throw const DatabaseUnavailable(
      DatabaseUnavailableReason.fileDamaged,
      'plaintext',
    );
  }
  final database = sqlite3.open(file.path);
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
