// Plan 3I (Task 3I-1a, decision 24): the shape of Home's rows, as Home's feed
// holds it. A section's source tells it, or its first poster, once the row has
// asked for it; it stays over a new answer until another first poster is
// judged; and the stored home keeps it, written once for all that rows told, so
// that the next start shows each row in its shape from the first frame.
//
// - Each case is a testWidgets, the clock fixed at 2026-11-26 10:00.
// - The feed runs over homeContainer, with the real snapshot store over a
//   database in memory, which notes each save asked of it (_Store).
//
// Every package, plugin, provider, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show AppDatabase, HomeSnapshot, HomeSnapshotSection, HomeSnapshotStore;
import 'package:sky_extensions/sky_extensions.dart' show ExtensionTimedOut;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';

import 'support/feed_helpers.dart';
import 'support/home_fakes.dart';

/// The real snapshot store over a database in memory, its worker inline, noting
/// each [save] asked of it.
final class _Store extends HomeSnapshotStore {
  _Store(super.db) : super(runInWorker: inlineWorker);

  final saves = <HomeSnapshot>[];
  final _writes = <Future<void>>[];

  @override
  Future<bool> save(HomeSnapshot snapshot) {
    saves.add(snapshot);
    final saved = super.save(snapshot);
    _writes.add(saved.then<void>((_) {}));
    return saved;
  }

  /// Ends once every save asked so far has ended.
  Future<void> settled() => Future.wait(_writes);
}

_Store _store() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  return _Store(db);
}

/// The CloudStream provider's home as a case drives it.
final class _Home {
  _Home._(this.container, this.sources, this.views) {
    _shown = container.listen(
      homeFeedProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
  }

  /// Home shown over [store], and the view resolving the choice ready, so its
  /// load is asked.
  static Future<_Home> show(WidgetTester tester, _Store store) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final home = _Home._(
      homeContainer(
        preferences: await chosen(homeCs),
        sources: sources,
        snapshots: store,
        providers: views.stream,
      ),
      sources,
      views,
    );
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    return home;
  }

  final ProviderContainer container;
  final FakeHomeSources sources;
  final StreamController<HomeProviders> views;
  final states = <HomeFeedState>[];
  late final ProviderSubscription<HomeFeedState> _shown;

  HomeFeed get feed => container.read(homeFeedProvider.notifier);

  /// Each section's shape as the feed shows it, by key.
  Map<String, RowShape?> get shapes => {
    for (final section in shownIn(container).sections)
      section.key: section.shape,
  };

  /// The poster that has yet to tell [key]'s shape.
  String? wants(String key) => feed.toJudge(key)?.posterUrl;

  /// Answers the fetch asked last with [sections], a request each, and ends it.
  Future<void> answer(WidgetTester tester, List<HomeSection> sections) async {
    for (final (request, section) in sections.indexed) {
      sources.answer(HomeAnswer(request, [section]));
    }
    sources.close();
    await settle(tester);
  }

  /// [key]'s row tells [shape] of the poster asked for.
  void tell(String key, RowShape shape) =>
      feed.judged(key, picture: wants(key)!, shape: shape);

  void leave() => _shown.close();
}

/// [key]'s live section with [first] as its first title.
HomeSection _live(String key, {int first = 1}) => HomeSection(
  key,
  homeSection(key, 3, of: homeCs).items.sublist(first - 1),
  live: true,
);

/// What [store] holds for the provider: each section's shape, and whether it is
/// to be judged again.
Future<Map<String, (bool?, bool)>> _kept(_Store store) async {
  await store.settled();
  return {
    for (final HomeSnapshotSection(:key, :wide, :judgeAgain)
        in (await store.read(homeCs.id))!.sections)
      key: (wide, judgeAgain),
  };
}

void main() {
  feedTest(
    'a poster tells its row\'s shape: one new state when that changes the '
    'row, none when it doesn\'t',
    (tester) async {
      final home = await _Home.show(tester, _store());
      await home.answer(tester, [_live('A'), _live('B')]);
      expect(home.shapes, {'A': null, 'B': null});
      final states = home.states.length;

      home.tell('A', RowShape.wide);
      expect(home.shapes, {'A': RowShape.wide, 'B': null});
      expect(home.states, hasLength(states + 1));
      expect(home.wants('A'), isNull);

      // Posters is what a row shows while nobody knows.
      home.tell('B', RowShape.posters);
      expect(home.states, hasLength(states + 1));
      expect(home.wants('B'), isNull, reason: 'it has told all the same');
      await tester.pump(kHomeShapesSaveAfter);
    },
  );

  feedTest(
    'an answer for a section that has gone, or for a poster it no longer '
    'shows first, is dropped',
    (tester) async {
      final store = _store();
      final home = await _Home.show(tester, store);
      await home.answer(tester, [_live('A'), _live('B')]);
      final (a, b) = (home.wants('A')!, home.wants('B')!);

      unawaited(home.feed.refresh());
      await settle(tester);
      await home.answer(tester, [_live('A', first: 2)]);
      final states = home.states.length;
      final saves = store.saves.length;
      home.feed
        ..judged('A', picture: a, shape: RowShape.wide)
        ..judged('B', picture: b, shape: RowShape.wide);

      expect(home.shapes, {'A': null});
      expect(home.wants('A'), isNot(a));
      expect(home.states, hasLength(states));
      await tester.pump(kHomeShapesSaveAfter);
      expect(store.saves, hasLength(saves));
    },
  );

  feedTest(
    'a section that lands anew keeps its shape, and is judged again only '
    'for another first poster',
    (tester) async {
      final home = await _Home.show(tester, _store());
      await home.answer(tester, [_live('A'), _live('B')]);
      home
        ..tell('A', RowShape.wide)
        ..tell('B', RowShape.wide);

      unawaited(home.feed.refresh());
      await settle(tester);
      await home.answer(tester, [_live('A'), _live('B', first: 2)]);

      expect(home.shapes, {'A': RowShape.wide, 'B': RowShape.wide});
      expect(home.wants('A'), isNull);
      expect(home.wants('B'), _live('B', first: 2).items.first.posterUrl);

      home.tell('B', RowShape.posters);
      expect(home.shapes, {'A': RowShape.wide, 'B': RowShape.posters});
      await tester.pump(kHomeShapesSaveAfter);
    },
  );

  feedTest(
    'a shape that the source tells is not judged, and goes before the one '
    'of before',
    (tester) async {
      final home = await _Home.show(tester, _store());
      await home.answer(tester, [_live('A')]);
      home.tell('A', RowShape.posters);

      unawaited(home.feed.refresh());
      await settle(tester);
      final items = _live('A').items;
      await home.answer(tester, [
        HomeSection(
          'A',
          items,
          live: true,
          shape: RowShape.wide,
          judgedBy: items.first.posterUrl,
        ),
      ]);

      expect(home.shapes, {'A': RowShape.wide});
      expect(home.wants('A'), isNull);
    },
  );

  feedTest(
    'a section whose picture tells its shape still goes on where it said',
    (tester) async {
      final home = await _Home.show(tester, _store());
      const paging = (request: 0, hasNext: true);
      await home.answer(tester, [
        HomeSection('A', _live('A').items, live: true, paging: paging),
      ]);
      home.tell('A', RowShape.wide);
      expect(home.shapes, {'A': RowShape.wide});
      expect(shownIn(home.container).sections.single.paging, paging);
      await tester.pump(kHomeShapesSaveAfter);
    },
  );

  feedTest(
    'what the rows told is stored once, 2 s after the last, with the home '
    'as it was',
    (tester) async {
      final store = _store();
      final home = await _Home.show(tester, store);
      await home.answer(tester, [_live('A'), _live('B'), _live('C')]);
      expect(store.saves, hasLength(1), reason: 'the fetch wrote its home');

      home.tell('A', RowShape.wide);
      await tester.pump(const Duration(milliseconds: 1500));
      home.tell('B', RowShape.posters);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(store.saves, hasLength(1), reason: 'the last told 1.5 s ago');
      await tester.pump(const Duration(milliseconds: 500));

      expect(store.saves, hasLength(2));
      expect(await _kept(store), {
        'A': (true, false),
        'B': (false, false),
        'C': (null, false),
      });
      expect(store.saves.last.savedAtMs, store.saves.first.savedAtMs);
      expect(
        [for (final section in store.saves.last.sections) section.items],
        [for (final section in store.saves.first.sections) section.items],
      );

      await tester.pump(const Duration(minutes: 1));
      expect(store.saves, hasLength(2), reason: 'nothing more was told');
    },
  );

  feedTest(
    'it is stored as Home is left, as the feed drops and as its build ends, '
    'if a row told something',
    (tester) async {
      final store = _store();
      final home = await _Home.show(tester, store);
      await home.answer(tester, [_live('A'), _live('B'), _live('C')]);
      home.tell('A', RowShape.wide);
      home.leave();
      await settle(tester);
      expect(store.saves, hasLength(2));
      expect((await _kept(store))['A'], (true, false));

      // A row that a page covers may still hear its poster.
      home.tell('B', RowShape.wide);
      home.feed.release();
      await settle(tester);
      expect(store.saves, hasLength(3));
      expect((await _kept(store))['B'], (true, false));

      final next = await _Home.show(tester, store);
      next.tell('C', RowShape.wide);
      next.container.dispose();
      await settle(tester);
      expect(store.saves, hasLength(4));
      expect((await _kept(store))['C'], (true, false));
    },
  );

  feedTest(
    'a shape told of a new first poster while the refresh still runs marks '
    'nothing in the home stored before it',
    (tester) async {
      final store = _store();
      final home = await _Home.show(tester, store);
      await home.answer(tester, [_live('A'), _live('B')]);

      unawaited(home.feed.refresh());
      await settle(tester);
      home.sources.answer(HomeAnswer(0, [_live('A', first: 2)]));
      await settle(tester);
      expect(home.wants('A'), _live('A', first: 2).items.first.posterUrl);
      home.tell('A', RowShape.wide);
      expect(home.shapes['A'], RowShape.wide);
      await tester.pump(kHomeShapesSaveAfter);

      // The refresh never ends: the stored home is the one of before it.
      home.container.dispose();
      expect(store.saves, hasLength(1));
      expect(await _kept(store), {'A': (null, false), 'B': (null, false)});
    },
  );

  feedTest('nothing is stored for a provider that left meanwhile', (
    tester,
  ) async {
    final store = _store();
    final home = await _Home.show(tester, store);
    await home.answer(tester, [_live('A')]);
    home.tell('A', RowShape.wide);

    home.views.add(const HomeProviders([]));
    await settle(tester);
    expect(home.states.last, isA<HomeFeedUnavailable>());
    home.leave();
    await tester.pump(kHomeShapesSaveAfter);

    expect(store.saves, hasLength(1));
  });

  feedTest(
    'the next start shows each row in its shape at once; one whose first '
    'poster had changed since is judged again',
    (tester) async {
      final store = _store();
      final first = await _Home.show(tester, store);
      await first.answer(tester, [_live('A'), _live('B')]);
      first
        ..tell('A', RowShape.wide)
        ..tell('B', RowShape.wide);
      unawaited(first.feed.refresh());
      await settle(tester);
      // B's row isn't on screen, so nobody asks for its new poster.
      await first.answer(tester, [_live('A'), _live('B', first: 2)]);
      first.container.dispose();
      expect(await _kept(store), {'A': (true, false), 'B': (true, true)});

      final next = await _Home.show(tester, store);
      expect(shownIn(next.container).sections.map((s) => s.live), [
        false,
        false,
      ]);
      expect(next.shapes, {'A': RowShape.wide, 'B': RowShape.wide});
      expect(next.wants('A'), isNull);
      expect(next.wants('B'), _live('B', first: 2).items.first.posterUrl);
    },
  );

  feedTest(
    'a load that fails leaves what the rows told of the stored home to be '
    'stored',
    (tester) async {
      final store = _store();
      await store.save(snapshotOf(homeCs, [storedSection('A', homeCs)]));
      store.saves.clear();
      final home = await _Home.show(tester, store);
      home.tell('A', RowShape.wide);
      home.sources.fail(
        ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 30)),
      );
      await settle(tester);
      await tester.pump(kHomeShapesSaveAfter);

      expect(await _kept(store), {'A': (true, false)});
      expect(store.saves.single.savedAtMs, nine.millisecondsSinceEpoch);
    },
  );

  test('a section says its shape in a log, and no address', () {
    final section = HomeSection(
      'Row',
      _live('Row').items,
      shape: RowShape.wide,
      judgedBy: 'https://img.home.test/secret.jpg',
    );
    expect('$section', 'HomeSection(Row, 3 titles, wide)');
  });
}
