import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';
import 'package:kitaab/core/db/app_database.dart';

/// The events waiting to be sent: the device-only `analytics_events` table
/// (PLAN §8), never synced. It holds at most [capacity] events; past that
/// the oldest are dropped.
class AnalyticsQueue {
  new(this._db, {this.capacity = 1000});

  final AppDatabase _db;
  final int capacity;

  Future<void> add(QueuedEvent event) => _db.transaction(() async {
    await _db
        .into(_db.analyticsEvents)
        .insert(
          AnalyticsEventsCompanion.insert(
            uuid: event.uuid,
            name: event.name,
            propsJson: jsonEncode(event.properties),
            createdAt: event.createdAt,
          ),
        );
    final count = await this.count();
    if (count > capacity) {
      final oldest =
          await (_db.selectOnly(_db.analyticsEvents)
                ..addColumns([_db.analyticsEvents.uuid])
                ..orderBy([
                  OrderingTerm.asc(_db.analyticsEvents.createdAt),
                  OrderingTerm.asc(_db.analyticsEvents.uuid),
                ])
                ..limit(count - capacity))
              .map((row) => row.read(_db.analyticsEvents.uuid)!)
              .get();
      await remove(oldest);
    }
  });

  Future<int> count() async {
    final counted = _db.analyticsEvents.uuid.count();
    final row = await (_db.selectOnly(
      _db.analyticsEvents,
    )..addColumns([counted])).getSingle();
    final value = row.read(counted);
    return value ?? 0;
  }

  /// The [limit] oldest events.
  Future<List<QueuedEvent>> oldest(int limit) async {
    final rows =
        await (_db.select(_db.analyticsEvents)
              ..orderBy([
                (e) => OrderingTerm.asc(e.createdAt),
                (e) => OrderingTerm.asc(e.uuid),
              ])
              ..limit(limit))
            .get();
    return rows.map(_event).toList();
  }

  /// The events with these uuids that are still queued, oldest first.
  Future<List<QueuedEvent>> byUuids(Iterable<String> uuids) async {
    final rows =
        await (_db.select(_db.analyticsEvents)
              ..where((e) => e.uuid.isIn(uuids))
              ..orderBy([
                (e) => OrderingTerm.asc(e.createdAt),
                (e) => OrderingTerm.asc(e.uuid),
              ]))
            .get();
    return rows.map(_event).toList();
  }

  Future<void> remove(Iterable<String> uuids) =>
      (_db.delete(_db.analyticsEvents)..where((e) => e.uuid.isIn(uuids))).go();

  Future<void> clear() => _db.delete(_db.analyticsEvents).go();

  static QueuedEvent _event(AnalyticsEventRow row) => (
    uuid: row.uuid,
    name: row.name,
    properties: jsonDecode(row.propsJson) as Map<String, Object?>,
    createdAt: row.createdAt,
  );
}
