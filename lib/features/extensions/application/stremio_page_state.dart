import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubWork;
import 'package:skystream/features/extensions/domain/stremio_rows.dart';

/// What Stremio's page shows beside the status line and the rest that every
/// system's hub has (`HubState`), as `StremioPageController` gives it.
///
/// **Each part is watched by itself,** with a `select`: the list [rows], a row
/// its own add-on or its own work.
@immutable
final class StremioPageState {
  const StremioPageState({
    this.rows = const StremioRows(),
    this.tab = StremioTab.addons,
    this.works = const {},
    this.query = '',
  });

  final StremioRows rows;

  /// The part of the page that shows.
  final StremioTab tab;

  /// The last thing the person had done with one of Discover's entries, by its
  /// token: it is being added, or couldn't be.
  final Map<String, HubWork> works;

  /// What the search holds, as it was typed.
  final String query;

  /// How many add-ons a search looks through; 0 while that isn't known.
  int get searchable => rows.searchableIn(tab);

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is StremioPageState &&
          other.rows == rows &&
          other.tab == tab &&
          mapEquals(other.works, works) &&
          other.query == query;

  @override
  int get hashCode => Object.hash(rows, tab, works.length, query);

  @override
  String toString() =>
      'StremioPageState($rows, ${tab.name}, $searchable to search'
      '${query.isEmpty ? '' : ', searching'})';
}
