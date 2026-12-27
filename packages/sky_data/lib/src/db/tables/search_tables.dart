import 'package:drift/drift.dart';

/// One row per recent search query: an entry of v2's `search_history` list in
/// `settings_box`, a list of strings kept most recent first
/// (`storage_service.dart:401-415`, `search_history_provider.dart:41-79`).
///
/// [folded] is the key: the trimmed query lower-cased with Dart's
/// `toLowerCase()`, which two queries share when they differ only in case.
/// [query] is the trimmed query as it was typed last, the text the list shows.
///
/// v2 kept no times, only the order of the list, so [usedAtMs] is new and
/// holds that order: the larger, the more recent. The store gives no two of its
/// rows the same time, so the order never depends on a tie.
///
/// The table holds at most the store's bound, 50 queries, so it has no index on
/// the time.
@DataClassName('SearchHistoryRow')
class SearchHistory extends Table {
  TextColumn get folded => text()();
  TextColumn get query => text()();
  IntColumn get usedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {folded};
}
