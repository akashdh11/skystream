import 'dart:async' show FutureOr;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_extensions/sky_extensions.dart'
    show ShelfInstalled, ShelfItem, ShelfRepository, ShelfView, shelfText;
import 'package:skystream/features/extensions/domain/hub_facts.dart';

/// What a search looks for when a person has typed [typed]: cleaned as the
/// shelf's own texts are, on one line, in lower case. Empty when there is
/// nothing to look for. Two texts with one query are one search.
String hubQueryOf(String typed) =>
    (shelfText(typed, max: _longestQuery) ?? '').toLowerCase();

/// Longer than any line of an extension's search text, so that what is cut off
/// can't have been found either.
const int _longestQuery = 1000;

/// One extension as one repository lists it.
@immutable
final class HubListing {
  const HubListing({
    required this.repository,
    required this.id,
    required this.key,
  });

  /// The repository's token.
  final String repository;

  final ExtensionId id;

  /// What tells its row from that of the same extension at another repository:
  /// the two tokens.
  final String key;

  @override
  bool operator ==(Object other) =>
      other is HubListing && other.key == key && other.id == id;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'HubListing($key)';
}

/// What a search found, the best first.
@immutable
final class HubFound {
  const HubFound({
    required this.query,
    required this.installed,
    required this.listed,
    required this.repositories,
  });

  /// The query ([hubQueryOf]).
  final String query;

  /// The installed extensions.
  final List<ExtensionId> installed;

  /// What the repositories list, one for each that lists it. What is installed
  /// is not said again of the repository it came from.
  final List<HubListing> listed;

  /// The tokens of the repositories and the collections.
  final List<String> repositories;

  bool get isEmpty =>
      installed.isEmpty && listed.isEmpty && repositories.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is HubFound &&
      other.query == query &&
      listEquals(other.installed, installed) &&
      listEquals(other.listed, listed) &&
      listEquals(other.repositories, repositories);

  @override
  int get hashCode =>
      Object.hash(query, installed.length, listed.length, repositories.length);

  @override
  String toString() =>
      'HubFound(${installed.length} installed, ${listed.length} listed, '
      '${repositories.length} repositories)';
}

/// The name [item] is sorted by: in lower case, as its search text begins.
String hubSortName(ShelfItem item) {
  final text = item.searchText;
  final end = text.indexOf('\n');
  return end < 0 ? text : text.substring(0, end);
}

/// A to Z by [hubSortName], and by id where two have one name, so that their
/// order never changes.
int compareHubNames(String a, ExtensionId idOfA, String b, ExtensionId idOfB) {
  final byName = a.compareTo(b);
  return byName != 0 ? byName : idOfA.id.compareTo(idOfB.id);
}

/// One search over a shelf, in slices (plan 6C-6, §4): [step] does one, and
/// between two of them the isolate is free. [HubSearcher] runs one to its end.
///
/// The best first: the name starts with the query, the name contains it, an
/// author, a language, the package id, the description, the repository's name;
/// those of one kind by name.
final class HubSearch {
  /// [query] is one of [hubQueryOf], and not empty.
  ///
  /// [onlyInstalled] leaves out what the repositories list, and themselves: their
  /// names still find what is installed from them.
  HubSearch(
    ShelfView shelf,
    String query, {
    this._also = const {},
    this._onlyInstalled = false,
  }) : _query = query {
    _work = _run(shelf).iterator;
  }

  final String _query;

  /// What else finds an extension, in small letters: the names of its providers
  /// (plan 6D-6).
  final Map<ExtensionId, String> _also;
  final bool _onlyInstalled;
  late final Iterator<void> _work;
  HubFound? _found;
  int _spent = 0;

  /// What it found; null before its end.
  HubFound? get found => _found;

  /// Does the next slice; false once there is nothing left to do.
  bool step() => _work.moveNext();

  /// Whether a slice is full after [cost] more, counted in characters compared
  /// at the worst.
  bool _full(int cost) {
    _spent += cost;
    if (_spent < _aSlice) return false;
    _spent = 0;
    return true;
  }

  Iterable<void> _run(ShelfView shelf) sync* {
    final repositories = shelf.repositories ?? const <ShelfRepository>[];
    final names = <String, String>{
      for (final one in repositories)
        one.token: (HubName.of(one).shown ?? '').toLowerCase(),
    };

    final own = <ExtensionId, ShelfInstalled>{};
    final installed = _Hits<ExtensionId>(_ranks);
    for (final one in shelf.installed) {
      final item = one.item;
      own[item.id] = one;
      if (_full(_costOfItem(item))) yield null;
      final rank =
          _rankOfItem(item) ?? _rankOfRepository(names[one.repository] ?? '');
      if (rank != null) installed.add(rank, item, item.id);
    }

    final searched = _onlyInstalled ? const <ShelfRepository>[] : repositories;
    final listed = _Hits<HubListing>(_ranks);
    for (final one in searched) {
      final atAll = _rankOfRepository(names[one.token]!);
      for (final item in one.items ?? const <ShelfItem>[]) {
        if (_full(_costOfItem(item))) yield null;
        final rank = _rankOfItem(item) ?? atAll;
        if (rank == null) continue;
        final copy = own[item.id];
        if (copy != null && copy.fromOwn && copy.repository == one.token) {
          continue;
        }
        listed.add(
          rank,
          item,
          HubListing(
            repository: one.token,
            id: item.id,
            key: '${one.token}-${item.token}',
          ),
        );
      }
    }

    final found = [for (var i = 0; i < _repositoryRanks; i++) <String>[]];
    for (final one in searched) {
      if (_full(_costOf(one.description ?? ''))) yield null;
      final name = names[one.token]!;
      final rank = name.startsWith(_query)
          ? 0
          : name.contains(_query)
          ? 1
          : (one.host ?? '').contains(_query)
          ? 2
          : (one.description ?? '').toLowerCase().contains(_query)
          ? 3
          : null;
      if (rank != null) found[rank].add(one.token);
    }

    yield* installed.sort(_full);
    yield* listed.sort(_full);
    _found = HubFound(
      query: _query,
      installed: List.unmodifiable(installed.sorted),
      listed: List.unmodifiable(listed.sorted),
      repositories: List.unmodifiable([for (final some in found) ...some]),
    );
  }

  /// What looking through [text] can cost: a text of one letter over and over
  /// is compared with the whole query at each of its places.
  int _costOf(String text) =>
      _anItem + text.length * (1 + (_query.length >> 2));

  int _costOfItem(ShelfItem item) => switch (_also[item.id]) {
    final also? => _costOf(item.searchText) + _costOf(also),
    null => _costOf(item.searchText),
  };

  /// How good the best hit in [item] is; null for none. The name of a provider
  /// it brings is worth as much as an author's.
  int? _rankOfItem(ShelfItem item) {
    final own = _rankOf(item.searchText);
    if (own != null && own <= _byAuthor) return own;
    return _also[item.id]?.contains(_query) ?? false ? _byAuthor : own;
  }

  /// How good the best hit in an extension's [text] is; null for none. Its
  /// lines stand in the order of their worth (`ShelfItem.searchText`).
  int? _rankOf(String text) {
    final at = text.indexOf(_query);
    if (at < 0) return null;
    if (at == 0) return 0;
    var rank = 1;
    for (
      var end = text.indexOf('\n');
      end >= 0 && end < at;
      end = text.indexOf('\n', end + 1)
    ) {
      rank++;
    }
    return rank;
  }

  int? _rankOfRepository(String name) =>
      name.contains(_query) ? _ranks - 1 : null;
}

/// Name starts, name contains, author, language, package id, description,
/// repository.
const int _ranks = 7;
const int _byAuthor = 2;

/// Name starts, name contains, host, description.
const int _repositoryRanks = 4;

/// What one slice may cost ([HubSearch._costOf]).
const int _aSlice = 120000;

/// What an extension costs beside its text, and one comparison of a merge.
const int _anItem = 100;
const int _aComparison = 60;

typedef _Hit<T> = ({String name, ExtensionId id, T what});

/// Hits by rank, and in each rank by name.
///
/// The lists of a shelf are in order already, or nearly, so what is kept is
/// runs in order, which are merged: no more work than there is, and a pause can
/// come at any place in it.
final class _Hits<T> {
  _Hits(int ranks) : _runs = [for (var i = 0; i < ranks; i++) []];

  final List<List<List<_Hit<T>>>> _runs;

  /// What there is, once [sort] has ended.
  final List<T> sorted = [];

  void add(int rank, ShelfItem item, T what) {
    final hit = (name: hubSortName(item), id: item.id, what: what);
    final runs = _runs[rank];
    if (runs.isEmpty || _compare(runs.last.last, hit) > 0) {
      runs.add([hit]);
    } else {
      runs.last.add(hit);
    }
  }

  Iterable<void> sort(bool Function(int cost) full) sync* {
    for (var runs in _runs) {
      while (runs.length > 1) {
        final merged = <List<_Hit<T>>>[];
        for (var i = 0; i < runs.length; i += 2) {
          if (i + 1 == runs.length) {
            merged.add(runs[i]);
            continue;
          }
          final (a, b) = (runs[i], runs[i + 1]);
          final into = <_Hit<T>>[];
          var (x, y) = (0, 0);
          while (x < a.length || y < b.length) {
            if (full(_aComparison)) yield null;
            // The same extension at two repositories: theirs is the order.
            final first =
                y == b.length || (x < a.length && _compare(a[x], b[y]) <= 0);
            into.add(first ? a[x++] : b[y++]);
          }
          merged.add(into);
        }
        runs = merged;
      }
      if (runs.isNotEmpty) sorted.addAll(runs.single.map((hit) => hit.what));
    }
  }

  int _compare(_Hit<T> a, _Hit<T> b) =>
      compareHubNames(a.name, a.id, b.name, b.id);
}

/// Runs the newest search, and only that one.
final class HubSearcher {
  /// [pause] is what it waits for between two slices: the next turn of the
  /// isolate's loop.
  HubSearcher({this._pause = _nextTurn});

  final FutureOr<void> Function() _pause;
  int _asked = 0;

  static Future<void> _nextTurn() => Future<void>.delayed(Duration.zero);

  /// What [shelf] has for [typed]; null when there is nothing to look for, and
  /// when a newer search or [stop] came before its end.
  /// [also] is what else finds an extension, in small letters, and
  /// [onlyInstalled] as [HubSearch] has it.
  Future<HubFound?> find(
    ShelfView shelf,
    String typed, {
    Map<ExtensionId, String> also = const {},
    bool onlyInstalled = false,
  }) async {
    final mine = ++_asked;
    final query = hubQueryOf(typed);
    if (query.isEmpty) return null;
    final search = HubSearch(
      shelf,
      query,
      also: also,
      onlyInstalled: onlyInstalled,
    );
    while (search.step()) {
      await _pause();
      if (mine != _asked) return null;
    }
    return search.found;
  }

  /// Drops the search that runs: the field was emptied, or the page left.
  void stop() => _asked++;
}
