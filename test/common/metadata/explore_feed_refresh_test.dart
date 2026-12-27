// Plan 3S, Task 3S-5 (decisions 14 and 17): when Explore's feed asks its lists
// again.
// - The page tells it which slots are built; a slot that is built asks its
//   row when nothing has, or when its list is due.
// - By itself: on the return to Explore, or to the app over it, the lists on
//   the page that are 30 minutes old, from drift while it holds them.
// - By hand, in Movies & Shows: every row on the page and the hero, past what
//   drift holds and past every call on its way, one call for a list that both
//   show; any other row when its slot is next built.
// - What shows stays until the answer comes, an equal answer tells nobody, and
//   a list that fails changes nothing, offline too.
//
// Every case runs over the stand-ins on the loopback, through the app's own
// providers (support/explore_app.dart), its clock moved ahead by the case.
import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:dio/dio.dart'
    show CancelToken, Dio, Options, ProgressCallback, Response;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel, TmdbConfig;
import 'package:sky_data/sky_data.dart' show TmdbClient, TmdbList;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider, tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import 'support/explore_app.dart';

const _tmdb = ExploreMode.tmdb;
const _anime = ExploreMode.anime;

/// Films 1, 21 and 41 and series 1001 and 1021 are of it.
const _year = ExploreFilters(year: 2007);

const _nothing = <String, Object?>{};

/// The platform's steps out of the app.
void _away() => const [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
].forEach(TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged);

/// The platform's steps back to the app.
void _back() => const [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
].forEach(TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged);

void main() {
  late ExploreStandIns standIns;
  setUp(() async => standIns = await ExploreStandIns.start());

  /// Movies & Shows with [filters], its hero and the slots of [rows] built,
  /// and all of it landed. What it asked is forgotten.
  Future<ExploreApp> opened(
    List<int> rows, {
    ExploreFilters filters = const ExploreFilters(),
  }) async {
    final app = await standIns.open();
    app.feed.applyFilters(_tmdb, filters);
    app.feed.wantHero(_tmdb);
    app.build(rows);
    await until(
      () => rows.every(
        (row) =>
            app.tmdb.rows[row] is! ExploreRowIdle ||
            !exploreHasTmdbRow(row, narrowed: !filters.isEmpty),
      ),
    );
    await app.untilLanded();
    return app..forgetAsks();
  }

  /// Movies & Shows with the slots of [rows] built, its hero on the day's
  /// trending: the Explore language has two titles, under the least.
  Future<ExploreApp> onTrending(List<int> rows) async {
    final app = await standIns.open({'explore_language': 'kn-IN'});
    app.wire
      ..answer('popularMovies', page([5]))
      ..answer('popularTv', page([1002], series: true));
    app.feed.wantHero(_tmdb);
    app.build(rows);
    await until(
      () => rows.every(
        (row) =>
            app.tmdb.rows[row] is! ExploreRowIdle ||
            !exploreHasTmdbRow(row, narrowed: true),
      ),
    );
    await app.untilLanded();
    expect(app.slidesOf(), hasLength(5), reason: "the day's trending");
    return app..forgetAsks();
  }

  /// Movies & Shows with the slots of [rows] built, its hero on the lists by
  /// date: they alone have titles of the rating.
  Future<ExploreApp> onNewest(List<int> rows) async {
    final app = await standIns.open();
    app.feed.applyFilters(_tmdb, const ExploreFilters(rating: 9));
    app.wire
      ..answer('popularMovies', page([]))
      ..answer('popularTv', page([]))
      ..answer('nowPlayingMovies', page([5]))
      ..answer('airingTodayTv', page([1002, 1004], series: true));
    app.feed.wantHero(_tmdb);
    app.build(rows);
    await app.untilLanded();
    await settle();
    expect(app.slidesOf(), ['film 5', 'series 1002', 'series 1004']);
    return app..forgetAsks();
  }

  group('a slot', () {
    test('asks its row a microtask on, so that a frame may build it, and '
        'nothing once it is gone', () async {
      final app = await standIns.open();
      final heard = app.states.length;
      app
        ..build([0, 1])
        ..scrollAway([1]);
      expect(app.states, hasLength(heard), reason: 'nothing within the call');
      await until(() => app.tmdb.rows[0] is ExploreRowShown);
      await settle();
      expect(app.asks, ['popularMovies']);
      expect(app.tmdb.rows[1], const ExploreRowIdle());

      // Built again, its row shows.
      app
        ..scrollAway([0])
        ..build([0]);
      await settle();
      expect(app.asks, hasLength(1));
    });

    test('of a row that is gone while a filter narrows the page asks '
        'nothing, now and on every return', () async {
      await withTime((pass) async {
        final app = await opened([0, 1, 4], filters: _year);
        expect(app.tmdb.rows[1], const ExploreRowIdle());
        expect(app.tmdb.rows[4], const ExploreRowIdle());
        pass(const Duration(minutes: 30));
        app
          ..leave()
          ..show();
        await until(() => app.asks.length == 2);
        await app.feed.refresh();
        await settle();
        expect(app.asks.toSet(), {'popularMovies', 'popularTv'});
        expect(app.tmdb.rows[1], const ExploreRowIdle());
        expect(app.tmdb.rows[4], const ExploreRowIdle());
      });
    });
  });

  // The review of 3S-5: a call that is cut throws by itself, so what is left
  // open are the few microtasks from an answer's arrival to its row.
  test("an answer that is there as the filters change never lands in the new "
      "ones' row, whichever microtask they change in", () async {
    void Function()? answered;
    final app = await standIns.open(const {}, [
      tmdbClientProvider.overrideWith(
        (ref) => TmdbClient(
          dio: () =>
              _TellingDio(ref.read(skyDioProvider), () => answered?.call()),
          apiKey: () => TmdbConfig.apiKey,
          endpoints: ref.watch(tmdbEndpointsProvider),
        ),
      ),
    ]);
    for (var microtasks = 0; ; microtasks++) {
      expect(microtasks, lessThan(100), reason: 'the answer lands');
      final changed = Completer<bool>();
      answered = () {
        answered = null;
        _after(microtasks, () {
          final landed = app.tmdb.rows[0] is! ExploreRowLoading;
          app.feed.applyFilters(_tmdb, ExploreFilters(year: 1920 + microtasks));
          changed.complete(landed);
        });
      };
      app.feed.want(_tmdb, 0);
      final landed = await changed.future;
      await pumpEventQueue();
      expect(
        app.tmdb.rows[0],
        const ExploreRowIdle(),
        reason: '$microtasks microtasks after the answer',
      );
      if (landed) {
        expect(microtasks, greaterThan(0), reason: 'it was once on its way');
        break;
      }
    }
  });

  group('by itself', () {
    test('the return asks the lists on the page once they are 30 minutes old, '
        'and the rest when their slots are next built', () async {
      await withTime((pass) async {
        final app = await opened([0, 1, 2]);
        app.scrollAway([2]);
        // Row 2's slot made anew within a frame: the new one comes before the
        // old one goes, and the row stays on the page.
        app
          ..build([1])
          ..scrollAway([1]);
        final shown = app.live;
        final heard = app.states.length;

        pass(const Duration(minutes: 29));
        app
          ..leave()
          ..show();
        await settle();
        expect(app.asks, isEmpty, reason: '29 minutes');

        pass(const Duration(minutes: 1));
        app
          ..leave()
          ..show();
        await until(() => app.asks.length == 3);
        await settle();
        // From the top, the hero last. drift holds each for 3 hours, so none
        // goes to the network, and the same titles tell nobody.
        expect(app.asks, ['popularMovies', 'trendingTv', 'trendingAll']);
        expect(app.wire.calls, isEmpty);
        expect(app.states, hasLength(heard));
        expect(app.live, shown);

        // They are young again; row 3, off the page then, is still old.
        app
          ..leave()
          ..show();
        await settle();
        expect(app.asks, hasLength(3));
        app.build([2]);
        await until(() => app.asks.length == 4);
        expect(app.asks.last, 'popularTv');
      });
    });

    // The review of 3S-5 (A3): with rows 1 to 3 on the page the hero's first
    // lists are on their way with them, and only as they land does it come to
    // read the day's trending.
    for (final rows in [
      <int>[],
      [0, 1, 2],
    ]) {
      test("the return asks the day's trending under a language too, once, "
          'rows $rows on the page', () async {
        await withTime((pass) async {
          final app = await onTrending(rows);
          pass(const Duration(hours: 4));
          app.wire.answer('trendingAll', page([7, 8, 9]));
          app
            ..leave()
            ..show();
          await until(() => app.slidesOf().first == 'film 7');
          expect(app.slidesOf(), ['film 7', 'film 8', 'film 9']);
          await settle();
          expect(app.timesAsked('trendingAll'), 1);
          app
            ..leave()
            ..show();
          await settle();
          expect(app.timesAsked('trendingAll'), 1, reason: 'it is young now');
        });
      });
    }

    test('what shows stays until the answer comes, and only new titles ask '
        'for their art', () async {
      await withTime((pass) async {
        final app = await opened([0, 2], filters: _year);
        final art = _artOf(app);
        final slides = app.slidesOf();
        // Past drift's 3 hours too, films 1 and 5 and series 1001 are the
        // year's.
        pass(const Duration(hours: 4));
        app.wire
          ..answer('popularMovies', page([1, 5]))
          ..answer('popularTv', page([1001], series: true))
          ..hold('popularMovies');
        final heard = app.states.length;
        app
          ..leave()
          ..show();
        await until(() => app.titlesOf(2).length == 1);
        await settle();
        expect(app.states, hasLength(heard + 1), reason: 'row 3 alone');
        expect(app.titlesOf(0), hasLength(3));
        expect(app.slidesOf(), slides, reason: 'one change, for both lists');

        app.wire.release('popularMovies');
        await until(() => app.slidesOf().length == 3);
        expect(app.titlesOf(0), ['film 1', 'film 5']);
        expect(app.slidesOf(), ['film 1', 'series 1001', 'film 5']);
        expect(
          [
            for (final slide in (app.tmdb.hero as ExploreHeroShown).slides)
              (slide as ExploreTmdbSlide).item.title,
          ],
          everyElement(startsWith('Made-up title')),
          reason: 'each title as the new answer has it',
        );
        expect(app.asks.where(isArt), ['movie 5']);
        final now = _artOf(app);
        expect(now['film 1'], art['film 1']);
        expect(now['film 1'], isNotNull);
        expect(now['film 5'], isNotNull);
        expect(
          app.states
              .skip(heard)
              .whereType<ExploreFeedLive>()
              .any((state) => state.tmdb.hero is! ExploreHeroShown),
          isFalse,
          reason: 'the hero never emptied',
        );
      });
    });

    test('the app back over Explore asks as the return does, and nothing '
        'while Explore is left', () async {
      await withTime((pass) async {
        final app = await opened([0]);
        pass(const Duration(minutes: 29));
        _away();
        _back();
        await settle();
        expect(app.asks, isEmpty);

        pass(const Duration(minutes: 1));
        _away();
        await settle();
        expect(app.asks, isEmpty, reason: 'the app is left');
        _back();
        await until(() => app.asks.length == 2);
        await settle();
        expect(app.asks, ['popularMovies', 'trendingAll']);

        pass(const Duration(minutes: 30));
        app.leave();
        _away();
        _back();
        await settle();
        expect(app.asks, hasLength(2), reason: 'Explore is left');
      });
    });

    test('the app back while a list and a slide are on their way asks '
        'nothing twice', () async {
      final app = await standIns.open();
      app.wire
        ..hold('popularMovies')
        ..hold('movie 1');
      app.feed.wantHero(_tmdb);
      app.build([0]);
      await until(
        () => app.wire.calls.toSet().containsAll(['popularMovies', 'movie 1']),
      );
      _away();
      _back();
      await settle();
      app.wire
        ..release('popularMovies')
        ..release('movie 1');
      await app.untilLanded();
      expect(app.slidesOf(), hasLength(5));
      expect(app.asks, hasLength(7), reason: 'two lists and five details');
    });

    test('a row built while Explore is hidden is forgotten once the other '
        'mode is chosen', () async {
      final app = await opened([0]);
      app
        ..leave()
        ..build([1]);
      await settle();
      app.feed.setMode(_anime);
      app.show();
      await settle();
      expect(app.asks, isEmpty);
    });

    test('an empty row is asked again after 30 minutes, and comes back with '
        'titles', () async {
      await withTime((pass) async {
        final app = await opened([
          0,
          2,
        ], filters: const ExploreFilters(genre: ExploreGenre('101', 'Action')));
        expect(app.tmdb.rows[2], const ExploreRowEmpty());
        app.wire.answer('popularTv', page([1002], series: true));
        // drift still holds that there are none.
        pass(const Duration(minutes: 30));
        app
          ..leave()
          ..show();
        await until(() => app.asks.length == 2);
        await settle();
        expect(app.tmdb.rows[2], const ExploreRowEmpty());

        pass(const Duration(hours: 3));
        app
          ..leave()
          ..show();
        await until(() => app.tmdb.rows[2] is ExploreRowShown);
        expect(app.titlesOf(2), ['series 1002']);
        await until(() => app.slidesOf().contains('series 1002'));
      });
    });

    test('a list that fails keeps its titles, and is asked again on the next '
        'return', () async {
      await withTime((pass) async {
        final app = await opened([0]);
        final shown = app.live;
        final heard = app.states.length;
        pass(const Duration(hours: 4));
        app.wire.answer('popularMovies', _nothing, status: 404);
        app
          ..leave()
          ..show();
        await until(() => app.asks.length == 2);
        await settle();
        expect(app.states, hasLength(heard));
        expect(app.live, shown);

        app.wire.answer('popularMovies', page([5]));
        app
          ..leave()
          ..show();
        await until(() => app.titlesOf(0).length == 1);
        expect(app.wire.count('popularMovies'), 2);
      });
    });

    test('a list that failed waits for its Retry, though it had answered '
        'under other filters', () async {
      await withTime((pass) async {
        final app = await opened([5]);
        app.wire.answer('topRatedMovies', _nothing, status: 404);
        app.feed
          ..applyFilters(_tmdb, _year)
          ..wantHero(_tmdb);
        app
          ..scrollAway([5])
          ..build([5]);
        await until(() => app.tmdb.rows[5] is ExploreRowFailed);
        await app.untilLanded();
        app.forgetAsks();

        pass(const Duration(minutes: 30));
        app
          ..leave()
          ..show();
        await until(() => app.asks.length == 2);
        await settle();
        expect(app.asks, ['popularMovies', 'popularTv'], reason: "the hero's");
      });
    });

    // AniList takes a request every 2 seconds.
    test('in Anime, one request for the hero and its row, and none for a row '
        'off the page or for the other mode', () async {
      await withTime((pass) async {
        final app = await opened([0]);
        app.scrollAway([0]);
        app.feed
          ..setMode(_anime)
          ..wantHero(_anime);
        app.build([0, 2], mode: _anime);
        await until(() => app.anime.rows[2] is ExploreRowShown);
        await app.untilLanded(_anime);
        app
          ..scrollAway([2], mode: _anime)
          ..forgetAsks();
        final heard = app.states.length;

        pass(const Duration(minutes: 30));
        app
          ..leave()
          ..show();
        await until(() => app.wire.calls.isNotEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        expect(app.asks, ['section trending']);
        expect(app.states, hasLength(heard), reason: 'the same titles');
      });
    });
  });

  group('by hand', () {
    test("every row on the page and the hero get past drift's copy, by one "
        'call for a list both show; any other row does when its slot is next '
        'built', () async {
      await withTime((pass) async {
        final app = await opened([0, 2, 3, 5], filters: _year);
        app.scrollAway([3, 5]);
        final shown = app.live;
        final heard = app.states.length;

        pass(const Duration(minutes: 10));
        await app.feed.refresh();
        expect(app.asks, unorderedEquals(['popularMovies', 'popularTv']));
        expect(app.wire.calls, unorderedEquals(app.asks));
        expect(app.states, hasLength(heard), reason: 'the same titles');
        expect(app.live, shown);

        pass(const Duration(minutes: 10));
        app.build([3]);
        await until(() => app.wire.calls.length == 3);
        expect(app.wire.calls.last, 'nowPlayingMovies');
        await settle();

        // Once past it, drift's new copy is good for its 3 hours: no pull is
        // paid for twice.
        app
          ..scrollAway([3])
          ..build([3]);
        await settle();
        expect(app.asks, hasLength(3));
      });
    });

    test("a list the hero's call brought isn't asked again by its "
        'row', () async {
      await withTime((pass) async {
        final app = await opened([], filters: _year);
        pass(const Duration(minutes: 10));
        await app.feed.refresh();
        app.build([0, 2]);
        await settle();
        expect(app.asks, unorderedEquals(['popularMovies', 'popularTv']));
        expect(app.wire.calls, hasLength(2));
      });
    });

    test('no call that was on its way before it is shared, another '
        "page's neither", () async {
      await withTime((pass) async {
        final app = await opened([]);
        pass(const Duration(hours: 4));
        app.wire.hold('trendingAll');
        // As View all's page 1 would.
        final other = app.container
            .read(tmdbClientProvider)
            .list(TmdbList.trendingAll);
        await until(() => app.wire.calls.length == 1);
        final refreshed = app.feed.refresh();
        await until(() => app.wire.calls.length == 2);
        app.wire.release('trendingAll');
        await refreshed;
        await other;
        expect(app.wire.calls, ['trendingAll', 'trendingAll']);
      });
    });

    test(
      'with nothing on the page it asks nothing, and ends at once',
      () async {
        final app = await standIns.open();
        app.build([0]);
        await until(() => app.tmdb.rows[0] is ExploreRowShown);
        app
          ..scrollAway([0])
          ..forgetAsks();
        await app.feed.refresh();
        await settle();
        expect(app.asks, isEmpty, reason: 'nor a hero that nothing asked for');
      },
    );

    test('what loads is cancelled: a row on the page is asked anew, and one '
        'that is off it waits for its slot, as one that failed does', () async {
      final app = await opened([0]);
      app.wire
        ..hold('trendingTv')
        ..hold('popularTv')
        ..answer('nowPlayingMovies', _nothing, status: 404);
      app.build([1, 2, 3]);
      await until(() => app.wire.calls.length == 3);
      await until(() => app.tmdb.rows[3] is ExploreRowFailed);
      app.scrollAway([2, 3]);

      final refreshed = app.feed.refresh();
      await until(() => app.wire.cancelled.length == 2);
      expect(app.tmdb.rows[1], const ExploreRowLoading());
      expect(app.tmdb.rows[2], const ExploreRowIdle());
      expect(app.tmdb.rows[3], const ExploreRowIdle());
      await until(() => app.wire.count('trendingTv') == 2);
      app.wire
        ..release('trendingTv')
        ..release('popularTv');
      await refreshed;
      expect(app.titlesOf(1), hasLength(20));
      expect(app.tmdb.rows[2], const ExploreRowIdle());
      expect(app.wire.count('popularTv'), 1);

      app.build([2]);
      await until(() => app.tmdb.rows[2] is ExploreRowShown);
    });

    test('offline, nothing changes, and the refresh still ends; the lists are '
        'asked again once their slots are built or on the return', () async {
      await withTime((pass) async {
        final app = await opened([0, 1]);
        // Row 2 has failed, and row 3 has none.
        app.wire
          ..answer('popularTv', _nothing, status: 404)
          ..answer('nowPlayingMovies', page([]));
        app.build([2, 3]);
        await until(() => app.tmdb.rows[3] is ExploreRowEmpty);
        await app.untilLanded();
        final shown = app.live;
        expect(shown.tmdb.rows[2], const ExploreRowFailed(FailureReason.other));
        final heard = app.states.length;
        app.forgetAsks();

        pass(const Duration(minutes: 10));
        app.wire.down = true;
        await app.feed.refresh();
        expect(app.asks, [
          'popularMovies',
          'trendingTv',
          'popularTv',
          'nowPlayingMovies',
          'trendingAll',
        ]);
        expect(app.states, hasLength(heard));
        expect(app.live, shown);
        app.forgetAsks();

        app.wire
          ..down = false
          ..restore('nowPlayingMovies');
        app.build([0]);
        await until(() => app.wire.calls.contains('popularMovies'));
        app
          ..leave()
          ..show();
        await until(() => app.tmdb.rows[3] is ExploreRowShown);
        await settle();
        // Row 3 failed before: Retry is its way back.
        expect(app.asks.toSet(), {
          'popularMovies',
          'trendingTv',
          'nowPlayingMovies',
          'trendingAll',
        });
      });
    });

    test('offline, a row that comes onto the page later shows what drift '
        'holds', () async {
      await withTime((pass) async {
        final app = await opened([0]);
        await app.container
            .read(tmdbClientProvider)
            .list(TmdbList.topRatedMovies);
        pass(const Duration(minutes: 10));
        app.wire.down = true;
        await app.feed.refresh();
        app.build([5]);
        await until(() => app.tmdb.rows[5] is ExploreRowShown);
      });
    });

    test('a failed row says so until the answer comes, and its Retry '
        'meanwhile asks no second time', () async {
      final app = await opened([0]);
      app.wire.answer('trendingTv', _nothing, status: 404);
      app.build([1]);
      await until(() => app.tmdb.rows[1] is ExploreRowFailed);
      app
        ..wire.restore('trendingTv')
        ..wire.hold('trendingTv')
        ..forgetAsks();

      final refreshed = app.feed.refresh();
      await until(() => app.wire.calls.contains('trendingTv'));
      expect(app.tmdb.rows[1], const ExploreRowFailed(FailureReason.other));
      app.feed.retryRow(_tmdb, 1);
      expect(app.tmdb.rows[1], const ExploreRowLoading());
      app.wire.release('trendingTv');
      await refreshed;
      expect(app.titlesOf(1), hasLength(20));
      expect(app.wire.count('trendingTv'), 1);
    });

    test('a refused key changes nothing that shows, and is told once a list '
        'with nothing to show meets it', () async {
      final app = await opened([0]);
      app.wire
        ..answer('trendingAll', page([7]))
        ..answer('movie 7', _nothing, status: 401);
      await app.feed.refresh();
      expect(app.slidesOf(), ['film 7'], reason: 'without its art');
      app.forgetAsks();

      final shown = app.live;
      for (final list in ['popularMovies', 'trendingAll', 'trendingTv']) {
        app.wire.answer(list, _nothing, status: 401);
      }
      await app.feed.refresh();
      expect(app.asks, unorderedEquals(['popularMovies', 'trendingAll']));
      expect(app.live, shown);

      app.build([1]);
      await until(() => app.tmdb.key == ExploreKeyState.refused);
      expect(app.tmdb.rows, everyElement(const ExploreRowIdle()));
      expect(app.tmdb.hero, const ExploreHeroIdle());

      app.forgetAsks();
      await app.feed.refresh();
      await settle();
      expect(app.asks, isEmpty, reason: 'no pull until Retry');
    });

    test("the hero's Retry while a pull brings its slides waits for "
        'them', () async {
      final app = await standIns.open();
      app.wire.answer('trendingAll', _nothing, status: 404);
      app.feed.wantHero(_tmdb);
      await app.untilLanded();
      app.wire
        ..restore('trendingAll')
        ..hold('movie 1');
      app.forgetAsks();

      final refreshed = app.feed.refresh();
      await until(() => app.wire.calls.contains('movie 1'));
      expect(app.tmdb.hero, const ExploreHeroNone(ExploreNoSlides.failed));
      app.feed.retryHero(_tmdb);
      expect(app.tmdb.hero, const ExploreHeroLoading());
      app.wire.release('movie 1');
      await refreshed;
      expect(app.slidesOf(), hasLength(5));
      expect(app.asks, hasLength(6), reason: 'nothing twice');
    });

    test('a second pull is the one that runs; a leave ends it, and the return '
        'asks what it cut', () async {
      await withTime((pass) async {
        final app = await opened([0, 1]);
        pass(const Duration(minutes: 10));
        app.wire
          ..hold('popularMovies')
          ..answer('trendingTv', page([1001], series: true))
          ..answer('trendingAll', page([1]));
        final first = app.feed.refresh();
        await until(
          () => app.titlesOf(1).length == 1 && app.slidesOf().length == 1,
        );
        final second = app.feed.refresh();
        await settle();
        expect(app.asks, ['popularMovies', 'trendingTv', 'trendingAll']);

        app.leave();
        await [first, second].wait;
        await until(() => app.wire.cancelled.contains('popularMovies'));
        app.forgetAsks();
        app
          ..wire.release('popularMovies')
          ..show();
        await until(() => app.wire.calls.isNotEmpty);
        await settle();
        // The two that had come are young.
        expect(app.wire.calls, ['popularMovies']);
      });
    });

    test('new slides on their way when Explore is left come with the '
        'return', () async {
      await withTime((pass) async {
        final app = await opened([0], filters: _year);
        pass(const Duration(minutes: 10));
        app.wire
          ..answer('popularMovies', page([5]))
          ..hold('movie 5');
        unawaited(app.feed.refresh());
        await until(() => app.wire.calls.contains('movie 5'));
        app.leave();
        app.forgetAsks();
        await settle();
        expect(app.slidesOf(), hasLength(5), reason: 'the slides it had');

        app
          ..show()
          ..wire.release('movie 5');
        await until(() => app.slidesOf().contains('film 5'));
        expect(app.asks, ['movie 5']);

        // And with the mode, chosen again.
        app.wire
          ..answer('popularMovies', page([6]))
          ..hold('movie 6');
        pass(const Duration(minutes: 10));
        unawaited(app.feed.refresh());
        await until(() => app.wire.calls.contains('movie 6'));
        app.feed
          ..setMode(_anime)
          ..setMode(_tmdb);
        app.wire.release('movie 6');
        app.feed.wantHero(_tmdb);
        await until(() => app.slidesOf().contains('film 6'));
      });
    });

    test('a slide whose art had failed asks for it again, and no other '
        'does', () async {
      await withTime((pass) async {
        final app = await standIns.open();
        app.wire
          ..answer('movie 2', _nothing, status: 404)
          // Its details have come: it has no logo.
          ..answer('movie 3', {
            'id': 3,
            'title': 'Made-up title 3',
            'genres': [
              {'id': 1, 'name': 'Made-up genre'},
            ],
          });
        app.feed.wantHero(_tmdb);
        await app.untilLanded();
        final slides = app.slidesOf();
        expect(slides, containsAll(['film 2', 'film 3']));
        expect(_artOf(app)['film 2'], isNull);
        expect(_artOf(app)['film 3'], isNull);

        app.wire.restore('movie 2');
        app.forgetAsks();
        app
          ..leave()
          ..show()
          ..build([0]);
        await until(() => app.tmdb.rows[0] is ExploreRowShown);
        await settle();
        expect(app.asks, ['popularMovies'], reason: 'its list is young');

        app
          ..scrollAway([0])
          ..forgetAsks();
        pass(const Duration(minutes: 10));
        await app.feed.refresh();
        expect(app.asks, ['trendingAll', 'movie 2']);
        expect(app.slidesOf(), slides);
        expect(_artOf(app)['film 2'], isNotNull);
      });
    });

    // Either asks the hero's lists that are due, and none is: the pull has just
    // brought them.
    final lookAgain = <String, void Function(ExploreApp app)>{
      "the hero's slot is built again": (app) => app.feed.wantHero(_tmdb),
      'the app comes back over Explore': (_) {
        _away();
        _back();
      },
    };
    for (final MapEntry(key: event, value: look) in lookAgain.entries) {
      test('while the art of a slide that had none is on its way, $event: the '
          'art still comes, and the pull ends', () async {
        await withTime((pass) async {
          final app = await standIns.open();
          app.wire.answer('movie 2', _nothing, status: 404);
          app.feed.wantHero(_tmdb);
          await app.untilLanded();
          expect(_artOf(app)['film 2'], isNull);

          app.wire
            ..restore('movie 2')
            ..hold('movie 2');
          app.forgetAsks();
          pass(const Duration(minutes: 10));
          var ended = false;
          unawaited(app.feed.refresh().whenComplete(() => ended = true));
          await until(() => app.wire.calls.contains('movie 2'));
          look(app);
          await settle();
          expect(ended, isFalse, reason: 'the art is still on its way');
          expect(app.wire.cancelled, isEmpty);

          app.wire.release('movie 2');
          await until(() => ended);
          expect(_artOf(app)['film 2'], isNotNull);
          expect(app.asks, ['trendingAll', 'movie 2']);

          // So the next pull is one of its own.
          pass(const Duration(minutes: 10));
          await app.feed.refresh();
          expect(app.wire.count('trendingAll'), 2);
        });
      });
    }

    test('a film and a series with one id keep their own art', () async {
      await withTime((pass) async {
        final app = await standIns.open();
        app.wire
          ..answer('popularMovies', page([1]))
          ..answer('popularTv', page([1], series: true))
          ..answer('tv 1', _nothing, status: 404);
        app.feed
          ..applyFilters(_tmdb, _year)
          ..wantHero(_tmdb);
        await app.untilLanded();
        final art = _artOf(app);
        expect(art['film 1'], isNotNull);
        expect(art['series 1'], isNull);

        pass(const Duration(minutes: 10));
        await app.feed.refresh();
        expect(_artOf(app), art);
        expect(app.wire.count('tv 1'), greaterThan(1), reason: 'asked again');
      });
    });

    test('a hero with nothing is asked again', () async {
      await withTime((pass) async {
        final app = await opened(
          [],
          filters: const ExploreFilters(genre: ExploreGenre('999', 'None')),
        );
        expect(
          app.tmdb.hero,
          const ExploreHeroNone(ExploreNoSlides.nothingMatches),
        );
        pass(const Duration(minutes: 10));
        app.wire.answer('airingTodayTv', page([1002], series: true));
        await app.feed.refresh();
        expect(app.slidesOf(), ['series 1002']);
        expect(
          app.lists,
          unorderedEquals([
            'popularMovies',
            'popularTv',
            'nowPlayingMovies',
            'airingTodayTv',
          ]),
        );
      });
    });

    test("a language's hero over the day's trending asks for the language's "
        'own titles too', () async {
      await withTime((pass) async {
        final app = await standIns.open({'explore_language': 'kn-IN'});
        app.feed.wantHero(_tmdb);
        await app.untilLanded();
        expect(app.slidesOf(), hasLength(5));
        app.forgetAsks();
        pass(const Duration(minutes: 10));
        app.wire.answer('popularMovies', page([5, 6, 7]));
        await app.feed.refresh();
        expect(
          app.lists,
          unorderedEquals(['popularMovies', 'popularTv', 'trendingAll']),
        );
        expect(app.slidesOf(), ['film 5', 'film 6', 'film 7']);
      });
    });

    // The review of 3S-5 (A1, A2, F): with rows 1 to 3 on the page the hero's
    // first lists are on their way as the pull begins, and only as they land
    // does it come to read its others. Each is asked once all the same.
    for (final rows in [
      <int>[],
      [0, 1, 2],
    ]) {
      test("the day's trending under a language, rows $rows on the page, is "
          'asked too', () async {
        await withTime((pass) async {
          final app = await onTrending(rows);
          pass(const Duration(minutes: 10));
          app.wire.answer('trendingAll', page([7, 8, 9]));
          await app.feed.refresh();
          expect(app.timesAsked('trendingAll'), 1);
          expect(app.slidesOf(), ['film 7', 'film 8', 'film 9']);
        });
      });

      test(
        'the lists by date under a rating, rows $rows on the page, are asked '
        'too',
        () async {
          await withTime((pass) async {
            final app = await onNewest(rows);
            pass(const Duration(minutes: 10));
            app.wire
              ..answer('nowPlayingMovies', page([6]))
              ..answer('airingTodayTv', page([1006], series: true));
            await app.feed.refresh();
            expect(app.timesAsked('nowPlayingMovies'), 1);
            expect(app.timesAsked('airingTodayTv'), 1);
            expect(app.slidesOf(), ['film 6', 'series 1006']);
          });
        },
      );
    }

    test("a list of the hero's that had failed, its row off the page, is asked "
        'too', () async {
      await withTime((pass) async {
        final app = await standIns.open();
        app.feed.applyFilters(_tmdb, const ExploreFilters(rating: 9));
        app.wire
          ..answer('popularMovies', page([]))
          ..answer('popularTv', page([]))
          ..answer('nowPlayingMovies', page([]))
          ..answer('airingTodayTv', _nothing, status: 404);
        app.feed.wantHero(_tmdb);
        app.build([0, 1, 2]);
        await app.untilLanded();
        expect(app.tmdb.hero, const ExploreHeroNone(ExploreNoSlides.failed));
        pass(const Duration(minutes: 10));
        app.wire
          ..answer('nowPlayingMovies', page([5]))
          ..answer('airingTodayTv', page([1002], series: true));
        await app.feed.refresh();
        expect(app.slidesOf(), ['film 5', 'series 1002']);
      });
    });

    test("offline, each of the hero's lists is asked once, those it comes to "
        'read later too, and the pull ends', () async {
      await withTime((pass) async {
        final app = await onTrending([0, 1, 2]);
        final hero = app.slidesOf();
        pass(const Duration(minutes: 10));
        app.wire.down = true;
        await app.feed.refresh();
        await settle();
        expect(app.timesAsked('trendingAll'), 1);
        expect(app.slidesOf(), hero);
      });
    });

    test('its moment outlives a drop at a memory warning', () async {
      await withTime((pass) async {
        final app = await opened([0, 3]);
        app.scrollAway([3]);
        pass(const Duration(minutes: 10));
        await app.feed.refresh();
        app
          ..leave()
          ..forgetAsks();
        app.container
            .read(memoryPressureBusProvider)
            .emit(MemoryPressureLevel.critical);
        app.show();
        app.build([3]);
        await until(() => app.tmdb.rows[3] is ExploreRowShown);
        expect(app.wire.calls, ['nowPlayingMovies']);
      });
    });

    test('there is none in Anime, nor while Explore is left', () async {
      final app = await opened([0]);
      app.leave();
      await app.feed.refresh();
      app.show();
      await settle();
      app.feed.setMode(_anime);
      await app.feed.refresh();
      await settle();
      expect(app.asks, isEmpty);
    });
  });
}

/// Runs [then] [microtasks] microtasks from now, at once for none.
void _after(int microtasks, void Function() then) {
  if (microtasks == 0) return then();
  scheduleMicrotask(() => _after(microtasks - 1, then));
}

/// The app's client, whose every answer is [_told] of in the turn it hands it
/// on: all that TMDB's client asks of it is a GET.
final class _TellingDio implements Dio {
  _TellingDio(this._inner, this._told);

  final Dio _inner;
  final void Function() _told;

  @override
  Future<Response<T>> getUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    final response = await _inner.getUri<T>(
      uri,
      data: data,
      options: options,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    );
    _told();
    return response;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The logo of each slide of [app]'s hero, by its title.
Map<String, String?> _artOf(ExploreApp app) => {
  for (final slide in (app.tmdb.hero as ExploreHeroShown).slides)
    nameOf(slide): (slide as ExploreTmdbSlide).logoUrl,
};
