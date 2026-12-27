/// One search history (plan 3G, Ruling 3G-2; R3-57): the person's recent
/// queries on sky_data's store, which Search and Explore search (3S) share,
/// and v2's two rules for what a panel shows of them.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show searchHistoryStoreProvider;

part 'search_history.g.dart';

/// How many recents a panel shows with the field empty (v2's, R3-57).
const int kSearchHistoryEmptyFieldLimit = 10;

/// How many recents a panel shows above the suggestions while typing (v2's,
/// R3-57): few, so that the suggestions stay in view.
const int kSearchHistoryTypingLimit = 4;

/// v2's rule (`search_history_provider.dart:98-125`): the head of the list for
/// a blank query; else the entries that start with it, then those that hold
/// it, lower-cased, at most [limit].
List<String> matchingSearchHistory(
  List<String> history,
  String query, {
  required int limit,
}) {
  if (limit <= 0) return const [];
  final folded = query.trim().toLowerCase();
  if (folded.isEmpty) return history.take(limit).toList(growable: false);
  final starting = <String>[];
  final holding = <String>[];
  for (final entry in history) {
    final entryFolded = entry.toLowerCase();
    if (entryFolded.startsWith(folded)) {
      starting.add(entry);
    } else if (entryFolded.contains(folded)) {
      holding.add(entry);
    }
  }
  return [...starting, ...holding].take(limit).toList(growable: false);
}

/// [suggestions] without any entry of [shown], lower-cased (v2's, `:131-140`).
List<String> withoutDuplicatedHistory(
  List<String> suggestions,
  List<String> shown,
) {
  if (shown.isEmpty) return suggestions;
  final folded = {for (final entry in shown) entry.toLowerCase()};
  return suggestions
      .where((suggestion) => !folded.contains(suggestion.toLowerCase()))
      .toList(growable: false);
}

/// The one search history (R3-57): the queries searched, newest first, on
/// sky_data's `SearchHistoryStore`, which keeps v2's rules and its bound of
/// 50. Search and Explore search (3S) read the one store, so a query searched
/// in one is a recent in the other. It holds queries alone: no result,
/// provider or address.
///
/// Auto-dispose: it keeps nothing of its own, and its next reader reads the
/// store again.
@riverpod
class SearchHistory extends _$SearchHistory {
  /// `searchHistoryStoreProvider`'s `watchRecent()`: newest first, at most 50.
  @override
  Stream<List<String>> build() =>
      ref.watch(searchHistoryStoreProvider).watchRecent();

  /// Trimmed; a blank query is ignored; the store folds a repeat to the front.
  Future<void> add(String query) {
    // The store keeps v2's rules: it trims, drops a blank query, and moves a
    // repeat in another case to the front with the casing just typed.
    return ref.read(searchHistoryStoreProvider).add(query);
  }

  /// Removes the query that folds to the same text as [query], trimmed,
  /// whatever its casing.
  Future<void> remove(String query) =>
      ref.read(searchHistoryStoreProvider).remove(query);

  /// Removes every query.
  Future<void> clear() => ref.read(searchHistoryStoreProvider).clear();
}
