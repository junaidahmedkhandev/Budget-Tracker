import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/settings/user_settings.dart';
import 'package:kitaab/core/sync/sync_queue_writer.dart';

/// Reads and changes the `user_settings` row (PLAN §8). Every change is one
/// Drift transaction: the row and its `sync_queue` entry (sync-protocol
/// §8.1). There is no row until the first change: the defaults apply until
/// then, and the first change creates the row.
final class UserSettingsRepository {
  new(this._db);

  final AppDatabase _db;

  static const entity = 'userSettings';

  Future<UserSettings?> read(String userId) async {
    final row = await (_db.select(
      _db.userSettingsRows,
    )..where((s) => s.userId.equals(userId))).getSingleOrNull();
    return row == null ? null : UserSettings.fromRow(row);
  }

  /// Applies [change] to [userId]'s settings and returns the result. A
  /// change that changes nothing writes nothing.
  Future<UserSettings> update(
    String userId,
    UserSettings Function(UserSettings current) change,
  ) => _db.transaction(() async {
    final queue = SyncQueueWriter(_db);
    final now = clock.now().toUtc();
    final current = await read(userId);

    if (current == null) {
      final created = change(UserSettings.defaults(userId));
      await _db
          .into(_db.userSettingsRows)
          .insert(
            _values(created, updatedAt: now).copyWith(
              id: Value(created.id),
              userId: Value(userId),
              createdAt: Value(now),
            ),
          );
      await queue.create(
        scopeType: SyncScopeType.user,
        scopeId: userId,
        entity: entity,
        entityId: created.id,
        data: {...created.toWire(), 'createdAt': now.toIso8601String()},
      );
      return created;
    }

    final next = change(current);
    final before = current.toWire();
    final after = next.toWire();
    if (canonicalJson(before) == canonicalJson(after)) {
      return current;
    }

    await (_db.update(_db.userSettingsRows)
          ..where((s) => s.id.equals(current.id)))
        .write(_values(next, updatedAt: now));
    await queue.update(
      scopeType: SyncScopeType.user,
      scopeId: userId,
      entity: entity,
      entityId: current.id,
      baseVersion: current.serverVersion,
      fields: {
        for (final name in after.keys)
          if (!UserSettings.mapFields.contains(name))
            name: (base: before[name], value: after[name]),
      },
      maps: {
        for (final name in UserSettings.mapFields)
          name: _keyChanges(
            before[name]! as Map<String, Object?>,
            after[name]! as Map<String, Object?>,
          ),
      },
    );
    return next;
  });

  /// The row's setting columns from [settings].
  static UserSettingsRowsCompanion _values(
    UserSettings settings, {
    required DateTime updatedAt,
  }) => UserSettingsRowsCompanion(
    language: Value(settings.language),
    theme: Value(settings.theme),
    numberGrouping: Value(settings.numberGroupingWire),
    currencyDisplay: Value(settings.currencyDisplay.name),
    decimalsByCurrency: Value(jsonEncode(settings.decimalsByCurrency)),
    dateFormat: Value(settings.dateFormat),
    defaultAccountByBook: Value(jsonEncode(settings.defaultAccountByBook)),
    updatedAt: Value(updatedAt),
  );

  static Map<String, FieldChange> _keyChanges(
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) => {
    for (final key in {...before.keys, ...after.keys})
      key: (base: before[key], value: after[key]),
  };
}
