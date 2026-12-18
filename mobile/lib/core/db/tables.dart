import 'package:drift/drift.dart';

/// Device-local settings that are never synced (PLAN §8), as key and text
/// value. Keys are listed in `SettingsKeys`.
@DataClassName('KvSetting')
class KvSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};

  @override
  String get tableName => 'kv_settings';
}

/// The user's settings (PLAN §7 `userdata.user_settings`, synced in the user
/// scope from Phase 3). One row per user: the ID is UUIDv5(userId,
/// `user-settings`). In 2D the "user" is the install's local owner ID
/// (`guest.id`), also after a sign-in; Phase 3 re-keys the row (PLAN §19
/// Phase 3 item 5).
///
/// The keyed maps are JSON objects in text, as on the wire:
/// `decimals_by_currency` `{"PKR": true}`, `default_account_by_book`
/// `{"<bookId>": "<accountId>"}`.
@DataClassName('UserSettingsRow')
class UserSettingsRows extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().unique()();
  TextColumn get language => text().withDefault(const Constant('en'))();
  TextColumn get theme => text().withDefault(const Constant('system'))();
  TextColumn get numberGrouping =>
      text().withDefault(const Constant('international'))();
  TextColumn get currencyDisplay => text().withDefault(const Constant('rs'))();
  TextColumn get decimalsByCurrency =>
      text().withDefault(const Constant('{}'))();
  TextColumn get dateFormat => text().withDefault(const Constant('dmy'))();
  TextColumn get defaultAccountByBook =>
      text().withDefault(const Constant('{}'))();

  // Sync columns (PLAN §8: `server_version` 0 means never synced).
  IntColumn get serverVersion => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get updatedBy => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get deletedBy => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The same value sets as the server's checks (PLAN §7).
  @override
  List<String> get customConstraints => const [
    "CHECK (theme IN ('system', 'light', 'dark'))",
    "CHECK (number_grouping IN ('international', 'south_asian'))",
    "CHECK (currency_display IN ('rs', 'code', 'symbol'))",
  ];

  @override
  String get tableName => 'user_settings';
}

/// Consent records (PLAN §7 `userdata.consent_records`, SPEC F37):
/// append-only, synced in the user scope from Phase 3. The ID is a UUIDv7.
@DataClassName('ConsentRecordRow')
class ConsentRecords extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get feature => text()();
  BoolColumn get granted => boolean()();
  TextColumn get policyVersion => text()();
  DateTimeColumn get recordedAt => dateTime()();

  // Sync columns.
  IntColumn get serverVersion => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get updatedBy => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get deletedBy => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  /// The server's feature list (PLAN §7).
  @override
  List<String> get customConstraints => const [
    '''
CHECK (feature IN ('analytics', 'ai', 'notification_access', 'sms_access'))''',
  ];

  @override
  String get tableName => 'consent_records';
}

/// The changes waiting to be pushed (PLAN §8, sync-protocol §8.1). Every
/// local write of a synced row upserts its entry in the same Drift
/// transaction. Phase 3's engine batches and sends them; until then they
/// only accumulate, coalesced.
///
/// - `fields_json`: `{field: {base, new}}`. A `create` holds every field of
///   the new row with `base` null; Phase 3 builds its `data` from the `new`
///   values.
/// - `collections_json`: `{field: {add: [], remove: []}}` for sets and
///   `{field: {set: {key: {base, new}}}}` for keyed maps (`null` = absent).
@DataClassName('SyncQueueEntry')
@TableIndex(name: 'ix_sync_queue_scope', columns: {#scopeId, #createdAt})
@TableIndex(name: 'ix_sync_queue_entity', columns: {#entity, #entityId})
class SyncQueue extends Table {
  TextColumn get changeId => text()();
  TextColumn get scopeType => text()();
  TextColumn get scopeId => text()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  TextColumn get op => text()();
  IntColumn get baseVersion => integer().nullable()();
  TextColumn get fieldsJson => text().nullable()();
  TextColumn get collectionsJson => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get batchId => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastErrorCode => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {changeId};

  @override
  List<String> get customConstraints => const [
    "CHECK (scope_type IN ('user', 'book'))",
    "CHECK (op IN ('create', 'update', 'delete', 'restore'))",
  ];

  @override
  String get tableName => 'sync_queue';
}

/// Analytics events waiting to be sent (ADR-0004 amendment): device-only,
/// written only after consent, capped by the analytics client, and emptied
/// when analytics is turned off. `uuid` is the event's UUIDv7; `props_json`
/// holds only the allowed properties (PLAN §14.2, §14.3).
@DataClassName('AnalyticsEventRow')
class AnalyticsEvents extends Table {
  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get propsJson => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {uuid};

  @override
  String get tableName => 'analytics_events';
}
