import 'package:drift/drift.dart';

/// One row per value the tracking sync keeps, keyed by the service it belongs
/// to and a key of its own.
///
/// The first value is v2's outbox: the one JSON string of queued tracking
/// writes that `HiveSyncOutboxStore` kept in `settings_box` under
/// `tracking_sync_outbox_v1` (`sync_outbox.dart:81-104`). It lives here under
/// the service `outbox` and that same key. Values for a single service, such as
/// a sync marker, are further rows.
///
/// [value] is any text, the empty string included; a missing value has no row.
/// [updatedAtMs] is new: v2 kept no time.
///
/// [value] is the last column, on purpose. SQLite keeps a row's columns in the
/// order they are declared, and the outbox, which can run to hundreds of
/// kilobytes, continues on overflow pages, so a column declared after it can
/// only be reached by following them.
@DataClassName('TrackerSyncRow')
class TrackerSync extends Table {
  TextColumn get service => text()();
  TextColumn get key => text()();
  IntColumn get updatedAtMs => integer()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {service, key};
}
