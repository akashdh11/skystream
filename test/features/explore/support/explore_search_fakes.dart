/// What the tests of Explore's search page share (plan 3S, Task 3S-11): a
/// history in memory, and suggestions the case answers.
library;

import 'dart:async';

import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/search/search_history.dart';

/// The one search history, in memory: it adds as the store does, a repeat to
/// the front, and tells its listeners at each write.
final class HistoryLog {
  HistoryLog([List<String> entries = const []]) : entries = [...entries];

  /// The recents, newest first.
  final List<String> entries;

  /// Every query added, in order.
  final added = <String>[];

  /// Whether each write fails.
  bool failing = false;

  /// Whether it can't be read.
  bool unreadable = false;

  final _changes = StreamController<List<String>>.broadcast(sync: true);

  Stream<List<String>> watch() async* {
    if (unreadable) throw StateError('no read of the made-up history');
    yield [...entries];
    yield* _changes.stream;
  }

  Future<void> _write(void Function() change) async {
    if (failing) throw StateError('no write of the made-up history');
    change();
    _changes.add([...entries]);
  }
}

/// [SearchHistory] over a [HistoryLog].
final class LoggedHistory extends SearchHistory {
  LoggedHistory(this._log);

  final HistoryLog _log;

  @override
  Stream<List<String>> build() => _log.watch();

  @override
  Future<void> add(String query) => _log._write(() {
    _log
      ..added.add(query)
      ..entries.removeWhere(
        (entry) => entry.toLowerCase() == query.toLowerCase(),
      )
      ..entries.insert(0, query);
  });

  @override
  Future<void> remove(String query) =>
      _log._write(() => _log.entries.remove(query));

  @override
  Future<void> clear() => _log._write(_log.entries.clear);
}

/// One ask of a [FakeSuggester].
final class SuggesterAsk {
  SuggesterAsk(this.search, this.scope);

  final ExploreSearchGrid search;
  final CallScope scope;
  final _answers = StreamController<List<BrowseItem>>(sync: true);

  /// The list so far, which [last] ends.
  void answer(List<BrowseItem> titles, {bool last = true}) {
    _answers.add(titles);
    if (last) unawaited(_answers.close());
  }

  /// Fails, and ends.
  void fail() {
    _answers.addError(StateError('no answer to the made-up search'));
    unawaited(_answers.close());
  }
}

/// Suggestions as the case answers them, each ask noted. With [always] it
/// answers every ask at once.
final class FakeSuggester {
  FakeSuggester({this.always});

  final List<BrowseItem>? always;

  final asks = <SuggesterAsk>[];

  /// The words asked for, in order.
  List<String> get queries => [for (final ask in asks) ask.search.query];

  Stream<List<BrowseItem>> call(ExploreSearchGrid search, CallScope scope) {
    final ask = SuggesterAsk(search, scope);
    asks.add(ask);
    if (always case final titles?) ask.answer(titles);
    return ask._answers.stream;
  }
}
