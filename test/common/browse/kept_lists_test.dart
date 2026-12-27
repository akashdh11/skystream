// Plan 3E (Task 3E-1a; Ruling 3E-2; Review Focus 2 and 5): the kept lists,
// each pushed grid's loaded list by its page's route key, kept across a tab
// return. Eight lists and 1,000 items at most, the least recently kept going
// first; a list past 1,000 items is not kept; a critical memory warning drops
// every list, and a background one none.
//
// The store is the app's own provider, keep-alive, over a container with the
// app's own memory-pressure bus, told through its emit. The bus needs a
// binding, so the file starts one.
//
// Every title, target and address is made up.
import 'package:flutter/foundation.dart' show ValueKey, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MemoryPressureLevel, ProviderSectionGrid;
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/grid_fakes.dart';

const _target = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending',
);

/// 2026-11-27 10:00: when every list here landed.
final _ten = DateTime(2026, 11, 27, 10);

/// The route key of page [name], as go_router names a page.
ValueKey<String> _key(String name) => ValueKey<String>(name);

/// A list of [count] items numbered from [from], with posters, as a grid
/// keeps it: one page, more to come, under the filter `drama`.
KeptList _list(int count, {int from = 0}) => KeptList(
  target: _target,
  items: gridItems(count, from: from, posters: true),
  pages: 1,
  more: true,
  filter: 'drama',
  fetchedAt: _ten,
);

/// The app's kept lists, in a container of their own.
KeptLists _lists() => ProviderContainer.test().read(keptListsProvider);

/// Tells [container]'s memory-pressure bus a warning at [level], as the
/// platform does, with talker's line for it kept off the console.
void _warn(ProviderContainer container, MemoryPressureLevel level) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    container.read(memoryPressureBusProvider).emit(level, source: 'test');
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("a list kept under a route's key reads back, and another key reads "
      'none', () {
    final container = ProviderContainer.test();
    final lists = container.read(keptListsProvider);
    expect(lists.read(_key('k1')), isNull);
    expect((lists.length, lists.itemCount), (0, 0));

    final list = _list(10);
    lists.keep(_key('k1'), list);
    expect(lists.read(_key('k1')), same(list));
    expect(lists.read(_key('k2')), isNull);
    expect((lists.length, lists.itemCount), (1, 10));
    // By the key's value, as go_router builds its page keys anew when it
    // parses a location again.
    expect(lists.read(ValueKey<String>(['k', '1'].join())), same(list));

    // A hand-written value, equal by every field, its items one by one.
    expect(_list(10), list);
    expect(_list(10).hashCode, list.hashCode);
    final others = <String, KeptList>{
      'other items': _list(10, from: 1),
      'another target': KeptList(
        target: const ProviderSectionGrid('home-providers', 'popular'),
        items: list.items,
        pages: 1,
        more: true,
        filter: 'drama',
        fetchedAt: _ten,
      ),
      'another next page': KeptList(
        target: _target,
        items: list.items,
        pages: 2,
        more: true,
        filter: 'drama',
        fetchedAt: _ten,
      ),
      'no more': KeptList(
        target: _target,
        items: list.items,
        pages: 1,
        more: false,
        filter: 'drama',
        fetchedAt: _ten,
      ),
      'another filter': KeptList(
        target: _target,
        items: list.items,
        pages: 1,
        more: true,
        fetchedAt: _ten,
      ),
      'another time': KeptList(
        target: _target,
        items: list.items,
        pages: 1,
        more: true,
        filter: 'drama',
        fetchedAt: _ten.add(const Duration(minutes: 1)),
      ),
    };
    for (final MapEntry(key: what, value: other) in others.entries) {
      expect(other, isNot(list), reason: what);
    }

    // One store for the container's life: keep-alive, and the same each read.
    expect(keptListsProvider.isAutoDispose, isFalse);
    expect(container.read(keptListsProvider), same(lists));
  });

  test('keeping a key again replaces its list and makes it the newest', () {
    final lists = _lists();
    for (var i = 1; i <= 8; i++) {
      lists.keep(_key('k$i'), _list(10, from: 10 * i));
    }
    final again = _list(5, from: 500);
    lists.keep(_key('k1'), again);
    expect(lists.read(_key('k1')), same(again));
    expect((lists.length, lists.itemCount), (8, 75));

    // So the ninth list makes k2 go, the least recently kept now, and not k1.
    lists.keep(_key('k9'), _list(10, from: 90));
    expect(lists.read(_key('k1')), same(again));
    expect(lists.read(_key('k2')), isNull);
    expect((lists.length, lists.itemCount), (8, 75));
  });

  test('a ninth list makes the least recently kept go', () {
    final lists = _lists();
    final kept = [for (var i = 1; i <= 9; i++) _list(10, from: 10 * i)];
    for (var i = 1; i <= 8; i++) {
      lists.keep(_key('k$i'), kept[i - 1]);
    }
    expect(lists.length, 8, reason: 'eight lists fit');
    // A read is no keep: k1 stays the least recently kept.
    expect(lists.read(_key('k1')), same(kept[0]));
    lists.keep(_key('k9'), kept[8]);
    expect(lists.read(_key('k1')), isNull);
    expect(lists.length, 8);
    expect(lists.itemCount, 80);
    for (var i = 2; i <= 9; i++) {
      expect(lists.read(_key('k$i')), same(kept[i - 1]), reason: 'k$i');
    }
  });

  test('past 1,000 items in all, the least recently kept lists go until the '
      'rest fit', () {
    final lists = _lists();
    lists
      ..keep(_key('k1'), _list(400))
      ..keep(_key('k2'), _list(400, from: 400))
      ..keep(_key('k3'), _list(400, from: 800));
    expect(lists.read(_key('k1')), isNull);
    expect(lists.read(_key('k2')), isNotNull);
    expect(lists.read(_key('k3')), isNotNull);
    expect((lists.length, lists.itemCount), (2, 800));

    // As many go as it takes: a list of 1,000 leaves room for no other.
    final whole = _list(1000, from: 2000);
    lists.keep(_key('k4'), whole);
    expect(lists.read(_key('k2')), isNull);
    expect(lists.read(_key('k3')), isNull);
    expect(lists.read(_key('k4')), same(whole));
    expect((lists.length, lists.itemCount), (1, 1000));
  });

  test("a list of more than 1,000 items is not kept, and its key's older list "
      'goes', () {
    final lists = _lists();
    lists
      ..keep(_key('k1'), _list(10))
      ..keep(_key('k2'), _list(10, from: 10));
    lists.keep(_key('k1'), _list(1001, from: 100));
    expect(lists.read(_key('k1')), isNull, reason: 'neither list');
    expect(lists.read(_key('k2')), isNotNull, reason: 'another key keeps its');
    expect((lists.length, lists.itemCount), (1, 10));

    // 1,000 is kept.
    lists.keep(_key('k1'), _list(1000, from: 100));
    expect(lists.read(_key('k1')), isNotNull);
    expect((lists.length, lists.itemCount), (1, 1000));
  });

  test("forget drops one key's list, and clear drops every list", () {
    final lists = _lists();
    lists
      ..keep(_key('k1'), _list(10))
      ..keep(_key('k2'), _list(20, from: 10))
      ..keep(_key('k3'), _list(30, from: 30));
    lists.forget(_key('k2'));
    expect(lists.read(_key('k2')), isNull);
    expect(lists.read(_key('k1')), isNotNull);
    expect(lists.read(_key('k3')), isNotNull);
    expect((lists.length, lists.itemCount), (2, 40));
    lists.forget(_key('never kept'));
    expect((lists.length, lists.itemCount), (2, 40));

    lists.clear();
    expect(lists.read(_key('k1')), isNull);
    expect(lists.read(_key('k3')), isNull);
    expect((lists.length, lists.itemCount), (0, 0));
    lists.keep(_key('k1'), _list(10));
    expect((lists.length, lists.itemCount), (1, 10), reason: 'it keeps again');
  });

  test('a critical memory warning drops every list; a background one keeps '
      'them', () {
    final container = ProviderContainer.test();
    final lists = container.read(keptListsProvider);
    lists
      ..keep(_key('k1'), _list(10))
      ..keep(_key('k2'), _list(20, from: 10));
    // The store hears the bus itself: nothing watches it, nor needs to.
    _warn(container, MemoryPressureLevel.background);
    expect((lists.length, lists.itemCount), (2, 30));
    expect(lists.read(_key('k1')), isNotNull);

    _warn(container, MemoryPressureLevel.critical);
    expect(lists.read(_key('k1')), isNull);
    expect(lists.read(_key('k2')), isNull);
    expect((lists.length, lists.itemCount), (0, 0));

    lists.keep(_key('k3'), _list(10, from: 30));
    expect(lists.length, 1, reason: 'it keeps again after a drop');
    _warn(container, MemoryPressureLevel.critical);
    expect(lists.length, 0, reason: 'and drops again at the next');
  });

  // Ruling 3E-31 (Task 3E-1a's review, M1): the store's handler goes with the
  // store, removed from the bus as it is disposed, as 3D's feed's is.
  test('a store that is gone is told of no warning: its handler went with '
      'it', () {
    final container = ProviderContainer.test();
    final old = container.read(keptListsProvider)..keep(_key('k1'), _list(10));
    container.invalidate(keptListsProvider);
    final fresh = container.read(keptListsProvider)
      ..keep(_key('k2'), _list(10, from: 10));
    expect(fresh, isNot(same(old)));
    _warn(container, MemoryPressureLevel.critical);
    expect(old.length, 1, reason: "the old store's handler went with it");
    expect(fresh.length, 0, reason: "the new store's hears it");
  });

  test('toString counts lists and items, and names no title or address', () {
    final lists = _lists()
      ..keep(_key('k1'), _list(10))
      ..keep(_key('k2'), _list(10, from: 10));
    final list = _list(10);
    final texts = {'the store': '$lists', 'a list': '$list'};
    expect(texts['the store'], 'KeptLists(2 lists, 20 items)');
    expect(texts['a list'], contains('10 items'));
    for (final MapEntry(key: what, value: text) in texts.entries) {
      for (final private in [
        'Title',
        'https',
        'site.test',
        'img.test',
        'trending',
        'Trending',
        'home-providers',
        'k1',
      ]) {
        expect(text, isNot(contains(private)), reason: '$what: $private');
      }
    }
  });
}
