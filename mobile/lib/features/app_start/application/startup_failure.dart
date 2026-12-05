import 'dart:io';

import 'package:flutter/services.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:sqlite3/sqlite3.dart';

/// Where the startup sequence was when it failed (PLAN §3.4).
enum StartupStage {
  /// Building the crash backend from the build's configuration.
  config,

  /// Finding the app's files folder.
  files,

  /// Opening the database and reading the local settings.
  database,

  /// Reading the app's own version.
  appInfo,
}

/// Why the app couldn't start (ADR-0002, owner, Phase 1 review). It's what
/// the error screen shows and what the crash report carries: a stable
/// [code], never a message (ADR-0003).
final class StartupFailure implements Exception, ErrorWithCode {
  const new _({required this.code, this.databaseReason});

  /// What [error], thrown at [stage], means. Anything from the database
  /// stage is classified by `databaseFailureOf`.
  factory of(Object error, StartupStage stage) {
    if (stage == StartupStage.database || error is DatabaseUnavailable) {
      final failure = databaseFailureOf(error);
      return StartupFailure._(
        code: failure.code,
        databaseReason: failure.reason,
      );
    }
    return StartupFailure._(
      code: ['startup_failed', stage.name, _typeCode(error)].join(':'),
    );
  }

  @override
  final String code;

  /// Null when the failure isn't about the database.
  final DatabaseUnavailableReason? databaseReason;

  /// How many failed retries come before "start fresh" is offered; null
  /// when it never is (ADR-0002), because setting the data aside wouldn't
  /// help:
  /// - a failure outside the database;
  /// - a full disk: setting the data aside frees nothing, and the new
  ///   database needs space too;
  /// - an unexpected error: most likely a bug that an update fixes.
  int? get startFreshAfterFailedRetries => switch (databaseReason) {
    null ||
    DatabaseUnavailableReason.diskFull ||
    DatabaseUnavailableReason.unexpected => null,
    DatabaseUnavailableReason.fileDamaged => 0,
    DatabaseUnavailableReason.temporary => 3,
    DatabaseUnavailableReason.keyUnreadable ||
    DatabaseUnavailableReason.keyDamaged ||
    DatabaseUnavailableReason.keyMismatch => 2,
  };

  @override
  String toString() => 'StartupFailure($code)';
}

String _typeCode(Object error) => switch (error) {
  PlatformException(:final code) => 'platform:$code',
  MissingPluginException() => 'missingPlugin',
  FileSystemException(:final osError) => 'fs:${osError?.errorCode ?? 'none'}',
  SqliteException(:final extendedResultCode) => 'sqlite:$extendedResultCode',
  FormatException() => 'format',
  _ => errorTypeCode(error),
};
