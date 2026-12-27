// What the grid's tests share (plan 3B: Task 3B-4, the tasks after it, and the
// final fix wave's Ruling 3B-68): a GridSource whose pages the test answers,
// or that answers or fails each page at once, and which records every page it
// is asked for; items to answer with; and the frames that let an answer land
// on a grid page. Every address is synthetic.
import 'dart:async';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';

/// One page a [FakeGridSource] was asked for: its request, and the
/// [completer] the test answers it by.
final class FakeGridFetch {
  FakeGridFetch(this.request);

  /// The request the page came with.
  final GridRequest request;

  /// What [GridSource.fetch] returned the future of, for a source whose pages
  /// the test answers.
  final Completer<GridBatch> completer = Completer<GridBatch>();

  /// Whether the page has been answered.
  bool get answered => completer.isCompleted;

  /// Answers [items], with [more] when a page comes after them, and [sent]
  /// when the service sent another count of entries.
  void answer(List<BrowseItem> items, {bool more = false, int? sent}) =>
      completer.complete(GridBatch(items: items, more: more, sent: sent));

  /// Fails with [failure].
  void fail(Object failure) => completer.completeError(failure);
}

/// How a [FakeGridSource] answers each page it is asked for.
enum _Answers { byTheTest, atOnce, throwsAtOnce }

/// [GridSource], faked: what the layout reads is what it was made with, and
/// every page asked for is recorded in [fetches].
///
/// It answers in one of three modes:
/// - **by the test,** the default: each [fetch] waits until the test answers
///   its [FakeGridFetch], or is answered at once with [ready] while that is
///   set;
/// - **at once** ([FakeGridSource.answersAtOnce]): each page is answered as
///   it is asked for, with a `SynchronousFuture`, as a source with the page in
///   its cache may answer: [atOnceItems], and always more;
/// - **throwing at once** ([FakeGridSource.throwsAtOnce]): each [fetch] throws
///   `GridUnavailable` as it is called, as a source's plain method can, rather
///   than in the future it returns.
final class FakeGridSource implements GridSource {
  FakeGridSource({
    this.title,
    this.subtitle,
    this.filters = const [],
    this.initialFilter,
    this.captionLines = 2,
  }) : _answers = _Answers.byTheTest;

  /// A source that answers every page at once ([atOnceItems], always more).
  FakeGridSource.answersAtOnce({
    this.title,
    this.subtitle,
    this.filters = const [],
    this.initialFilter,
    this.captionLines = 2,
  }) : _answers = _Answers.atOnce;

  /// A source whose every fetch throws `GridUnavailable` as it is called.
  FakeGridSource.throwsAtOnce({
    this.title,
    this.subtitle,
    this.filters = const [],
    this.initialFilter,
    this.captionLines = 2,
  }) : _answers = _Answers.throwsAtOnce;

  @override
  final String? title;

  @override
  final String? subtitle;

  @override
  final List<GridFilter> filters;

  @override
  final String? initialFilter;

  @override
  final int captionLines;

  final _Answers _answers;

  /// Every page asked for, in order, each with its completer.
  final fetches = <FakeGridFetch>[];

  /// What a source whose pages the test answers gives each page at once, with
  /// a `SynchronousFuture`, as one with the page in its cache does; null, the
  /// default, for nothing.
  GridBatch? ready;

  /// Every request [fetch] was given, in order.
  List<GridRequest> get requests => [
    for (final fetch in fetches) fetch.request,
  ];

  /// The items a source that answers at once gives for [page] under
  /// [filter]: two a page, numbered by the page, and from 100 under a filter.
  static List<BrowseItem> atOnceItems(int page, String? filter) =>
      gridItems(2, from: (filter == null ? 0 : 100) + 2 * page);

  @override
  Future<GridBatch> fetch(GridRequest request) {
    final fetch = FakeGridFetch(request);
    fetches.add(fetch);
    switch (_answers) {
      case _Answers.byTheTest:
        final ready = this.ready;
        if (ready == null) return fetch.completer.future;
        fetch.completer.complete(ready);
        return SynchronousFuture(ready);
      case _Answers.atOnce:
        final batch = GridBatch(
          items: atOnceItems(request.page, request.filter),
          more: true,
        );
        fetch.completer.complete(batch);
        return SynchronousFuture(batch);
      case _Answers.throwsAtOnce:
        throw const GridUnavailable();
    }
  }
}

/// The plugin every item's title is from.
const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.grid');

/// Item [index]: a film of [_plugin] at an address of its own, with a year,
/// and a poster only when [poster] is true. A router test leaves it out:
/// `pumpRouterApp` has no `NfArtworkScope` (Ruling 3B-33, M3).
BrowseItem gridItem(int index, {bool poster = false}) => BrowseItem(
  title: 'Title $index',
  target: ProviderTitle(
    _plugin,
    'https://site.test/title/$index',
    name: 'Title $index',
  ),
  posterUrl: poster ? 'https://img.test/poster/$index.jpg' : null,
  type: MultimediaContentType.movie,
  year: 2000 + index,
);

/// [count] items ([gridItem]), numbered from [from].
List<BrowseItem> gridItems(int count, {int from = 0, bool posters = false}) => [
  for (var i = from; i < from + count; i++) gridItem(i, poster: posters),
];

/// Lets what an answer to a grid page's fetch changed land, then page 0's
/// fade, a focus ring's growth and a TV's scale run out.
///
/// The answer resumes the page's controller in a microtask, at the end of the
/// first pump; the second draws the frame that builds it, and that frame's own
/// work after it, the pager's look below the grid included, runs at its end.
/// Then 300 ms, and a frame. Frames, and no settle, as the footer's spinner
/// turns for as long as a next page loads.
Future<void> settleGridPage(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}
