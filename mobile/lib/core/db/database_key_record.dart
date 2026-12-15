import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

/// The key entry of every database created before the key record existed
/// (ADR-0002). It's never overwritten or deleted.
const legacyDatabaseKeyName = 'db.key.v1';

/// The key record's file name, in the database folder (`db/`), which backup
/// and device transfer exclude.
const databaseKeyRecordFileName = 'database-keys.json';

/// Why a database file was set aside.
enum SetAsideReason {
  /// The user chose and confirmed "start fresh".
  startFresh,

  /// Its key entry was truly absent, so a new database started.
  keyAbsent,

  /// Set aside by a version from before the key record; its key was lost
  /// then.
  legacy,

  /// Set aside when the user restored another set-aside file in its place.
  replaced,

  /// Found in the folder when a damaged key record was rebuilt (its reason
  /// was in the damaged record).
  recordRebuilt,
}

/// A database file that was set aside, never deleted, and the key entry
/// that opens it (null when that key was already lost).
@immutable
final class SetAsideDatabase {
  const new({
    required this.file,
    required this.key,
    required this.reason,
    this.at,
  });

  factory fromJson(Map<String, Object?> json) => SetAsideDatabase(
    file: json['file']! as String,
    key: json['key'] as String?,
    reason: SetAsideReason.values.byName(json['reason']! as String),
    at: switch (json['at']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
  );

  /// The file's name in the database folder.
  final String file;
  final String? key;
  final SetAsideReason reason;
  final DateTime? at;

  Map<String, Object?> toJson() => {
    'file': file,
    'key': key,
    'reason': reason.name,
    'at': at?.toUtc().toIso8601String(),
  };
}

/// A set-aside that was recorded but may not have finished: the next open
/// finishes it before anything opens the database (ADR-0002).
@immutable
final class PendingSetAside {
  const new({
    required this.target,
    required this.oldKey,
    required this.newKey,
    required this.reason,
    required this.at,
    this.restoreFrom,
  });

  factory fromJson(Map<String, Object?> json) => PendingSetAside(
    target: json['target']! as String,
    oldKey: json['oldKey'] as String?,
    newKey: json['newKey']! as String,
    reason: SetAsideReason.values.byName(json['reason']! as String),
    at: DateTime.parse(json['at']! as String),
    restoreFrom: json['restoreFrom'] as String?,
  );

  /// The name the current database file gets.
  final String target;

  /// The key entry of the database being set aside (null when unknown).
  final String? oldKey;

  /// The key entry of the database that becomes current: a new, empty one
  /// (written before this), or the restored file's ([restoreFrom]).
  final String newKey;
  final SetAsideReason reason;
  final DateTime at;

  /// The set-aside file that becomes current once the current one is set
  /// aside (a restore), or null (start fresh, a lost key).
  final String? restoreFrom;

  Map<String, Object?> toJson() => {
    'target': target,
    'oldKey': oldKey,
    'newKey': newKey,
    'reason': reason.name,
    'at': at.toUtc().toIso8601String(),
    if (restoreFrom != null) 'restoreFrom': restoreFrom,
  };
}

/// Which key entry opens which database file (ADR-0002). It lives outside
/// the encrypted database because it's needed exactly when that database
/// can't be opened. It holds entry names only, never keys.
@immutable
final class DatabaseKeyRecord {
  const new({
    required this.currentKey,
    this.setAside = const [],
    this.pending,
    this.restoring,
  });

  factory fromJson(Map<String, Object?> json) {
    if (json['format'] != format) {
      throw const FormatException('Unknown key record format.');
    }
    return DatabaseKeyRecord(
      currentKey: json['currentKey']! as String,
      setAside: [
        for (final entry in json['setAside']! as List<Object?>)
          SetAsideDatabase.fromJson(entry! as Map<String, Object?>),
      ],
      pending: switch (json['pending']) {
        final Map<String, Object?> pending => PendingSetAside.fromJson(pending),
        _ => null,
      },
      restoring: json['restoring'] as String?,
    );
  }

  static const format = 1;

  /// The key entry of the current database file (`kitaab.db`).
  final String currentKey;
  final List<SetAsideDatabase> setAside;
  final PendingSetAside? pending;

  /// A restored file that's still being moved to `kitaab.db`: the current
  /// one is already set aside, and [currentKey] is the restored file's key.
  /// The next open finishes the move before anything opens the database.
  final String? restoring;

  Map<String, Object?> toJson() => {
    'format': format,
    'currentKey': currentKey,
    'setAside': [for (final entry in setAside) entry.toJson()],
    'pending': pending?.toJson(),
    if (restoring != null) 'restoring': restoring,
  };
}

/// The key record exists but can't be read as one.
final class DatabaseKeyRecordDamaged implements Exception {
  const new();

  @override
  String toString() => 'DatabaseKeyRecordDamaged';
}

/// The key record's file in [folder]. Every write is atomic: a temporary
/// file is written and flushed, then renamed over the record, so a killed
/// process leaves either the old record or the new one.
final class DatabaseKeyRecordFile {
  new(this.folder);

  final Directory folder;

  File get _file =>
      File('${folder.path}${Platform.pathSeparator}$databaseKeyRecordFileName');

  /// The record, or null when there's none yet (an install from before the
  /// record, or a new one). Throws [DatabaseKeyRecordDamaged] when it can't
  /// be read as one.
  DatabaseKeyRecord? read() {
    final file = _file;
    if (!file.existsSync()) {
      return null;
    }
    // An I/O error reading it is thrown as is (it may be temporary); only
    // content that isn't a record counts as damaged.
    final text = file.readAsStringSync();
    try {
      return DatabaseKeyRecord.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
    } on Object {
      // Bad JSON, a missing field or a field of the wrong type.
      throw const DatabaseKeyRecordDamaged();
    }
  }

  Future<void> write(DatabaseKeyRecord record) async {
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode(record.toJson()), flush: true);
    await temporary.rename(_file.path);
  }

  /// Copies a damaged record to `database-keys.json.damaged-<name>`, never
  /// deleting it. It's copied, not moved, so the folder is never without a
  /// record: the record that replaces it is written atomically over it, and
  /// a process killed in between finds the damaged record again (with no
  /// record at all, the next open would take `db.key.v1` as the current key).
  Future<void> copyDamagedAside(String name) async {
    final copy = File('${_file.path}.damaged-$name');
    if (copy.existsSync()) {
      throw StateError('The damaged record copy already exists.');
    }
    await _file.copy(copy.path);
  }
}
