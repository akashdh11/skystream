// Plan 3S (Task 3S-9, decision 25): what a grid's controller tells its source
// of the list it builds.
//
// - How many entries the source has been sent so far travels from each page to
//   the next one's request, over a filter change, a failed page, a tab switch
//   and a background refresh.
// - A request says whether its list has a title already (`holds`): the list
//   that shows for a person's page, and the new list, never the one that
//   shows, for a background refresh.
//
// The source is faked at the provider level, and the kept lists are the app's
// own, whose memory-pressure bus needs a binding. The clock stands at 10:00
// until a case moves it. Every title and address is made up.
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/extensions/failure_reason.dart';

import '../../support/grid_fakes.dart';

const _target = ProviderSectionGrid('home-providers', 'trending');
const _page = ValueKey<String>('p1');

/// 2026-12-22 10:00: when each case starts.
final _ten = DateTime(2026, 12, 22, 10);

/// Runs [body] with the clock at 10:00, until it calls its `at` with how many
/// minutes past that it is.
Future<void> _atTen(Future<void> Function(void Function(int) at) body) {
  var now = _ten;
  return withClock(
    Clock(() => now),
    () => body((minutes) => now = _ten.add(Duration(minutes: minutes))),
  );
}

/// [_target]'s grid from [source], with its page listening as the app's does.
final class _Grid {
  _Grid(this.source)
    : container = ProviderContainer.test(
        overrides: [gridSourceProvider.overrideWith((ref, target) => source)],
      ) {
    show();
  }

  final FakeGridSource source;
  final ProviderContainer container;
  late ProviderSubscription<GridPageState> _shown;

  GridPageState get state =>
      container.read(gridPageControllerProvider(_target, _page));

  GridPageController get controller =>
      container.read(gridPageControllerProvider(_target, _page).notifier);

  /// The list kept for the page.
  KeptList? get kept => container.read(keptListsProvider).read(_page);

  /// The last request the source was given.
  GridRequest get asked => source.requests.last;

  void show() => _shown = container.listen(
    gridPageControllerProvider(_target, _page),
    (_, _) {},
  );

  /// A tab switch away and back: the controller goes, and a new one comes.
  Future<void> switchTabs() async {
    _shown.close();
    await pumpEventQueue();
    show();
  }

  /// Answers the page in flight.
  Future<void> answer(
    List<BrowseItem> items, {
    bool more = true,
    int? sent,
  }) async {
    source.fetches.last.answer(items, more: more, sent: sent);
    await pumpEventQueue();
  }

  /// Fails the page in flight.
  Future<void> fail() async {
    source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
    await pumpEventQueue();
  }
}

/// What [request] asked: its page, the items before it and the entries sent.
(int, int, int) _counts(GridRequest request) =>
    (request.page, request.loaded, request.sent);

/// Which of the items numbered 0 to [count] - 1 [request] holds.
List<int> _held(GridRequest request, int count) => [
  for (var at = 0; at < count; at++)
    if (request.holds(gridItem(at).target)) at,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each page is asked with the entries sent before it, those that gave '
      'no item too', () async {
    final grid = _Grid(FakeGridSource());
    expect(_counts(grid.asked), (0, 0, 0));
    await grid.answer(gridItems(97), sent: 100);
    grid.controller.loadMore();
    expect(_counts(grid.asked), (1, 97, 100));
    await grid.answer(gridItems(20, from: 97), sent: 20);
    grid.controller.loadMore();
    expect(_counts(grid.asked), (2, 117, 120));
    // A page that counts nothing itself is counted by its items.
    await grid.answer(gridItems(5, from: 117));
    grid.controller.loadMore();
    expect(_counts(grid.asked), (3, 122, 125));
  });

  test('a page that fails counts nothing: Retry asks with the same count, and '
      'a filter starts from none', () async {
    final grid = _Grid(FakeGridSource());
    await grid.answer(gridItems(9), sent: 10);
    grid.controller.loadMore();
    await grid.fail();
    grid.controller.retry();
    expect(_counts(grid.asked), (1, 9, 10));
    await grid.answer(gridItems(9, from: 9), sent: 10);

    grid.controller.selectFilter('drama');
    expect(_counts(grid.asked), (0, 0, 0));
    await grid.fail();
    grid.controller.retry();
    expect(_counts(grid.asked), (0, 0, 0));
    await grid.answer(gridItems(4), sent: 5);
    grid.controller.loadMore();
    expect(_counts(grid.asked), (1, 4, 5));
  });

  test('the count is kept over a tab switch: the next page is asked with '
      'it', () {
    return _atTen((at) async {
      final grid = _Grid(FakeGridSource());
      await grid.answer(gridItems(97), sent: 100);
      grid.controller.loadMore();
      await grid.answer(gridItems(18, from: 97), sent: 20);
      expect(grid.kept?.sent, 120);

      await grid.switchTabs();
      expect(grid.source.fetches, hasLength(2), reason: 'no page asked');
      grid.controller.loadMore();
      expect(_counts(grid.asked), (2, 115, 120));
    });
  });

  test('a background refresh counts from none, and its list pages on with its '
      'own count; one that fails leaves the old count', () {
    return _atTen((at) async {
      final grid = _Grid(FakeGridSource());
      await grid.answer(gridItems(8), sent: 10);
      grid.controller.loadMore();
      await grid.answer(gridItems(8, from: 8), sent: 10);

      // It fails at its second page, over the old list.
      at(31);
      await grid.switchTabs();
      expect(grid.asked.background, isTrue);
      expect(_counts(grid.asked), (0, 0, 0));
      await grid.answer(gridItems(6, from: 100), sent: 9);
      expect(_counts(grid.asked), (1, 6, 9));
      await grid.fail();
      expect(grid.kept?.sent, 20);
      grid.controller.loadMore();
      expect(_counts(grid.asked), (2, 16, 20));
      await grid.answer(gridItems(1, from: 16), sent: 3);

      // It lands, over three pages now.
      at(40);
      await grid.switchTabs();
      await grid.answer(gridItems(6, from: 100), sent: 9);
      await grid.answer(gridItems(5, from: 106), sent: 9);
      await grid.answer(gridItems(4, from: 111), sent: 7);
      expect(grid.state.items, gridItems(15, from: 100));
      expect(grid.kept?.sent, 25);
      grid.controller.loadMore();
      expect(_counts(grid.asked), (3, 15, 25));
    });
  });

  test("a person's page holds the titles that show, whatever a title is "
      'called now', () {
    return _atTen((at) async {
      final grid = _Grid(FakeGridSource());
      final first = grid.asked;
      expect(_held(first, 10), isEmpty, reason: 'page 0');
      await grid.answer(gridItems(3));
      grid.controller.loadMore();
      expect(_held(grid.asked, 10), [0, 1, 2]);
      final ProviderTitle(:plugin, :address) =
          gridItem(1).target as ProviderTitle;
      expect(
        grid.asked.holds(ProviderTitle(plugin, address, name: 'New')),
        isTrue,
        reason: 'one title under another name',
      );
      await grid.answer(gridItems(2, from: 3));
      grid.controller.loadMore();
      final third = grid.asked;
      expect(_held(third, 10), [0, 1, 2, 3, 4]);

      // A tab switch keeps what the list holds.
      await grid.switchTabs();
      grid.controller.loadMore();
      expect(_held(grid.asked, 10), [0, 1, 2, 3, 4]);

      // Another filter's list holds none of it, and the page it cancelled
      // asks about its own.
      final before = grid.asked;
      grid.controller.selectFilter('drama');
      expect(_held(grid.asked, 10), isEmpty);
      await grid.answer(gridItems(2, from: 6));
      grid.controller.loadMore();
      expect(_held(grid.asked, 10), [6, 7]);
      expect(_held(before, 10), [0, 1, 2, 3, 4]);
    });
  });

  test("a background refresh's pages hold the new list's titles, never those "
      'of the list that shows', () {
    return _atTen((at) async {
      final grid = _Grid(FakeGridSource());
      await grid.answer(gridItems(3));
      grid.controller.loadMore();
      await grid.answer(gridItems(3, from: 3));
      at(31);
      await grid.switchTabs();
      expect(grid.state.items, gridItems(6), reason: 'the old list shows');
      expect(_held(grid.asked, 10), isEmpty, reason: 'its page 0');
      await grid.answer([gridItem(5), gridItem(0)]);
      expect(_held(grid.asked, 10), [0, 5], reason: 'its page 1');
      await grid.answer([gridItem(8)]);

      // Landed, the next page holds the new list's.
      expect(grid.state.items, [gridItem(5), gridItem(0), gridItem(8)]);
      grid.controller.loadMore();
      expect(_held(grid.asked, 10), [0, 5, 8]);
    });
  });

  test('a background refresh that fails leaves what the old list holds', () {
    return _atTen((at) async {
      final grid = _Grid(FakeGridSource());
      await grid.answer(gridItems(3));
      at(31);
      await grid.switchTabs();
      await grid.fail();
      grid.controller.loadMore();
      expect(grid.asked.background, isFalse);
      expect(_held(grid.asked, 10), [0, 1, 2]);
    });
  });
}
