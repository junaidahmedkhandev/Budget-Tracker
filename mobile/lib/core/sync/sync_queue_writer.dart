import 'dart:collection';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:uuid/uuid.dart';

/// The scope a synced row belongs to (sync-protocol §1).
enum SyncScopeType {
  user,
  book;

  String get wire => name;
}

/// One field's change, in wire values (JSON: string, number, boolean, map,
/// list or null): the value when the edit began, and the value now. For a
/// keyed-map key, `null` means the key is absent.
typedef FieldChange = ({Object? base, Object? value});

/// Writes `sync_queue` entries for local changes (PLAN §8, sync-protocol
/// §8.1). Call it inside the Drift transaction that changes the row, so the
/// row and its entry are written together.
///
/// Coalescing joins a change to the row's latest entry that isn't in a batch
/// yet:
/// - create + update: the create's data takes the new values.
/// - update + update: the first `base` and the last `new` are kept, fields
///   and map keys whose `new == base` are dropped, and an entry with nothing
///   left is deleted.
///
/// Anything else (no entry, or an entry that is in a batch, a delete or a
/// restore) gets a new entry. Deletes, restores and sets arrive with the
/// entities that have them (Phase 3 and 4); Phase 3's engine sends the
/// entries.
///
/// Entries store `fields_json` as `{field: {base, new}}`; a create holds
/// every field with `base` null, and its `data` is the `new` values. Keyed
/// maps of an update go to `collections_json` as `{map: {set: {key: {base,
/// new}}}}`.
final class SyncQueueWriter {
  new(this._db);

  final AppDatabase _db;

  static const _uuid = Uuid();

  /// Queues the create of a new row with its full wire [data].
  Future<void> create({
    required SyncScopeType scopeType,
    required String scopeId,
    required String entity,
    required String entityId,
    required Map<String, Object?> data,
  }) => _db.transaction(() async {
    if (await _pending(entity, entityId) != null) {
      throw StateError('$entity $entityId already has a queued change');
    }
    await _db
        .into(_db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            changeId: _uuid.v7(),
            scopeType: scopeType.wire,
            scopeId: scopeId,
            entity: entity,
            entityId: entityId,
            op: 'create',
            fieldsJson: Value(
              _encode({
                for (final MapEntry(:key, :value) in data.entries)
                  key: (base: null, value: value),
              }),
            ),
            createdAt: clock.now().toUtc(),
          ),
        );
  });

  /// Queues an update of the row at [baseVersion] (its `server_version`).
  /// [fields] holds scalar and unit fields; [maps] holds keyed maps, per
  /// key. Changes whose value equals their base are ignored.
  Future<void> update({
    required SyncScopeType scopeType,
    required String scopeId,
    required String entity,
    required String entityId,
    required int baseVersion,
    Map<String, FieldChange> fields = const {},
    Map<String, Map<String, FieldChange>> maps = const {},
  }) => _db.transaction(() async {
    final changedFields = _withoutNoOps(fields);
    final changedMaps = {
      for (final MapEntry(:key, :value) in maps.entries)
        if (_withoutNoOps(value) case final keys when keys.isNotEmpty)
          key: keys,
    };
    if (changedFields.isEmpty && changedMaps.isEmpty) {
      return;
    }

    final pending = await _pending(entity, entityId);
    switch (pending?.op) {
      case 'create':
        await _updateCreate(pending!, changedFields, changedMaps);
      case 'update':
        await _mergeUpdate(pending!, changedFields, changedMaps);
      case _:
        await _db
            .into(_db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                changeId: _uuid.v7(),
                scopeType: scopeType.wire,
                scopeId: scopeId,
                entity: entity,
                entityId: entityId,
                op: 'update',
                baseVersion: Value(baseVersion),
                fieldsJson: Value(_encodeFields(changedFields)),
                collectionsJson: Value(_encodeMaps(changedMaps)),
                createdAt: clock.now().toUtc(),
              ),
            );
    }
  });

  /// The row's latest entry that isn't in a batch yet.
  Future<SyncQueueEntry?> _pending(String entity, String entityId) =>
      (_db.select(_db.syncQueue)
            ..where(
              (q) =>
                  q.entity.equals(entity) &
                  q.entityId.equals(entityId) &
                  q.batchId.isNull(),
            )
            ..orderBy([
              (q) => OrderingTerm.desc(q.createdAt),
              (q) => OrderingTerm.desc(q.changeId),
            ])
            ..limit(1))
          .getSingleOrNull();

  Future<void> _updateCreate(
    SyncQueueEntry pending,
    Map<String, FieldChange> fields,
    Map<String, Map<String, FieldChange>> maps,
  ) async {
    final data = _decodeFields(pending.fieldsJson);
    for (final MapEntry(:key, :value) in fields.entries) {
      data[key] = (base: null, value: value.value);
    }
    for (final MapEntry(key: field, value: keys) in maps.entries) {
      final map = {...?(data[field]?.value as Map<String, Object?>?)};
      for (final MapEntry(:key, :value) in keys.entries) {
        if (value.value == null) {
          map.remove(key);
        } else {
          map[key] = value.value;
        }
      }
      data[field] = (base: null, value: map);
    }
    await _write(pending, fields: data, maps: const {});
  }

  Future<void> _mergeUpdate(
    SyncQueueEntry pending,
    Map<String, FieldChange> fields,
    Map<String, Map<String, FieldChange>> maps,
  ) async {
    final mergedFields = _merge(_decodeFields(pending.fieldsJson), fields);
    final existingMaps = _decodeMaps(pending.collectionsJson);
    final mergedMaps = {
      for (final field in {...existingMaps.keys, ...maps.keys})
        if (_merge(existingMaps[field] ?? {}, maps[field] ?? const {})
            case final keys when keys.isNotEmpty)
          field: keys,
    };
    if (mergedFields.isEmpty && mergedMaps.isEmpty) {
      await (_db.delete(
        _db.syncQueue,
      )..where((q) => q.changeId.equals(pending.changeId))).go();
      return;
    }
    await _write(pending, fields: mergedFields, maps: mergedMaps);
  }

  Future<void> _write(
    SyncQueueEntry pending, {
    required Map<String, FieldChange> fields,
    required Map<String, Map<String, FieldChange>> maps,
  }) =>
      (_db.update(
        _db.syncQueue,
      )..where((q) => q.changeId.equals(pending.changeId))).write(
        SyncQueueCompanion(
          fieldsJson: Value(_encodeFields(fields)),
          collectionsJson: Value(_encodeMaps(maps)),
        ),
      );

  /// The first base and the last value of each field, without the fields
  /// that end where they began.
  static Map<String, FieldChange> _merge(
    Map<String, FieldChange> earlier,
    Map<String, FieldChange> later,
  ) => _withoutNoOps({
    ...earlier,
    for (final MapEntry(:key, :value) in later.entries)
      key: (
        base: earlier.containsKey(key) ? earlier[key]!.base : value.base,
        value: value.value,
      ),
  });

  static Map<String, FieldChange> _withoutNoOps(
    Map<String, FieldChange> changes,
  ) => {
    for (final MapEntry(:key, :value) in changes.entries)
      if (canonicalJson(value.base) != canonicalJson(value.value)) key: value,
  };

  static String? _encodeFields(Map<String, FieldChange> fields) =>
      fields.isEmpty ? null : _encode(fields);

  static String? _encodeMaps(Map<String, Map<String, FieldChange>> maps) =>
      maps.isEmpty
      ? null
      : jsonEncode({
          for (final MapEntry(:key, :value) in maps.entries)
            key: {'set': _wireChanges(value)},
        });

  static String _encode(Map<String, FieldChange> changes) =>
      jsonEncode(_wireChanges(changes));

  static Map<String, Object?> _wireChanges(Map<String, FieldChange> changes) =>
      {
        for (final MapEntry(:key, :value) in changes.entries)
          key: {'base': value.base, 'new': value.value},
      };

  static Map<String, FieldChange> _decodeFields(String? json) => json == null
      ? {}
      : _changesFrom(jsonDecode(json) as Map<String, Object?>);

  static Map<String, Map<String, FieldChange>> _decodeMaps(String? json) => {
    if (json != null)
      for (final MapEntry(:key, :value)
          in (jsonDecode(json) as Map<String, Object?>).entries)
        key: _changesFrom(
          (value! as Map<String, Object?>)['set']! as Map<String, Object?>,
        ),
  };

  static Map<String, FieldChange> _changesFrom(Map<String, Object?> wire) => {
    for (final MapEntry(:key, :value) in wire.entries)
      key: switch (value) {
        {'base': final base, 'new': final next} => (base: base, value: next),
        _ => throw FormatException('A queued change of $key has no base/new.'),
      },
  };
}

/// [value] as JSON with every map's keys sorted, so equal values compare
/// equal whatever their key order.
String canonicalJson(Object? value) => jsonEncode(_sorted(value));

Object? _sorted(Object? value) => switch (value) {
  Map<Object?, Object?>() => SplayTreeMap<String, Object?>.of({
    for (final MapEntry(:key, value: inner) in value.entries)
      key! as String: _sorted(inner),
  }),
  List<Object?>() => [for (final item in value) _sorted(item)],
  _ => value,
};
