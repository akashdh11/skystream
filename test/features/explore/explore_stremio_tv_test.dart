// Plan 3S, Task 3S-10 (decisions 10 to 13, 17 and 19 to 24): Explore's Stremio
// page by a TV's remote. By touch and with a pointer it is
// explore_stremio_screen_test, and what every mode's page does on a TV
// explore_tv_test.
//
// - First focus: the hero, by the header while the catalogs load, on the source
//   where there is no Search; in a state its button, and from there back to the
//   page. The header by the arrows, to Manage add-ons.
// - The row with focus stays on the keyline, in the frame of the change, as
//   rows above it go, come back and turn wide, and as add-ons and the notice
//   come and go; a card is remembered by its row's catalog, not by its place.
// - A row that goes from under focus hands it on; one that lands in another
//   shape, fails, waits at a check or shows again keeps it.
// - A held Down asks for none of the rows it passes.
//
// Each case runs on TV-low and on a 4 GB TV, left to right and right to left
// (Arabic). Every add-on, title and address is made up; nothing is fetched.
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPosterCard, NfWideCard, tvPx;
import 'package:sky_core/sky_core.dart' show DeviceFacts, SettingsPage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, hold, press;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';
import 'package:skystream/features/explore/presentation/explore_notice.dart';

import '../../support/app_golden.dart';
import '../../support/stremio_catalog_fakes.dart';
import 'support/explore_catalogs_fakes.dart';
import 'support/explore_fakes.dart';
import 'support/stremio_page.dart';

const _empty = CatalogRowEmpty();
const _check = CatalogRowFailed(FailureReason.needsCheck, host: 'films.test');

/// The page of an add-on with [count] catalogs, each row with six titles but
/// those [rows] gives by their place.
ExploreCatalogsState _films(
  int count, [
  Map<int, CatalogRowLoad> rows = const {},
]) => catalogsState(
  addons: [addonWith('films.test', count)],
  every: catalogRow(6),
  rows: rows,
);

/// The stop [at] of the row [id]: a card's place, `retry` or `verify`.
String _stop(String id, Object at) => 'explore-stremio.$id.$at';

/// Runs [body] on each TV class, TV-low then a 4 GB TV, each left to right
/// (English) and then right to left (Arabic), with words that say which.
Future<void> _onEachTv(
  Future<void> Function(
    Future<StremioPage> Function(ExploreCatalogsState state) pump,
    ({String start, String end}) keys,
    String why,
  )
  body,
  WidgetTester tester,
) async {
  for (final DeviceFacts facts in const [
    exploreTvLowFacts,
    exploreTvMidFacts,
  ]) {
    for (final code in const ['en', 'ar']) {
      await body(
        (state) => pumpStremioPage(
          tester,
          preset: FormFactorPreset.tv,
          facts: facts,
          locale: Locale(code),
          catalogs: state,
        ),
        code == 'ar' ? (start: 'R', end: 'L') : (start: 'L', end: 'R'),
        '${facts == exploreTvLowFacts ? 'TV-low' : 'a 4 GB TV'}, $code',
      );
    }
  }
}

/// Presses [keys], lets the page settle and expects focus on [stop].
Future<void> _step(
  WidgetTester tester,
  String keys,
  String stop,
  String why,
) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
  expect(focusedStopId(), stop, reason: '$why: after $keys');
}

/// Gives [page] the state [next], and expects the row [id] on the keyline in
/// each frame of it and once it has settled, with focus on its stop [at].
Future<void> _staysOnLine(
  WidgetTester tester,
  StremioPage page,
  ExploreCatalogsState next,
  String id,
  Object at,
  String why,
) async {
  final tops = await page.show(next, watched: id);
  expect(tops, everyElement(moreOrLessEquals(tvPx(96))), reason: why);
  await tester.pumpAndSettle();
  _expectOnKeyline(page, id, why);
  expect(focusedStopId(), _stop(id, at), reason: why);
}

void _expectOnKeyline(StremioPage page, String id, String why) =>
    expect(page.topOf(id), moreOrLessEquals(tvPx(96)), reason: why);

/// Fails unless the row [id] is whole, its foot tvPx(54) over the view's: where
/// the page's row 1 rests, the hero in view over it.
void _expectRowOne(StremioPage page, String id, String why) => expect(
  page.position.viewportDimension - page.placeOf(id).bottom,
  moreOrLessEquals(tvPx(54)),
  reason: why,
);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'focus waits in the header while the catalogs load, on the source '
    'where there is no Search, and goes to the hero as it lands; the arrows '
    'go through the header to Manage add-ons',
    (tester) async {
      await _onEachTv((pump, keys, why) async {
        for (final searches in [true, false]) {
          ExploreCatalogsState state([
            Map<int, CatalogRowLoad> rows = const {},
          ]) => catalogsState(
            addons: [addonWith('films.test', 4, streams: searches)],
            rows: rows,
            searches: searches,
          );
          final waits = searches ? 'explore-search' : 'explore-source';
          final page = await pump(state());
          expect(focusedStopId(), waits, reason: why);
          await page.show(state({1: catalogRow(6)}));
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'explore-hero.art', reason: why);
          expect(page.position.pixels, 0, reason: why);

          await _step(tester, 'U', waits, why);
          if (searches) await _step(tester, keys.start, 'explore-source', why);
          if (searches) await _step(tester, keys.end, waits, why);
          await _step(tester, keys.end, 'explore-addons', why);
          await press(tester, 'O');
          expect(page.navigator.pages, [SettingsPage.stremio], reason: why);
          await _step(tester, 'D', 'explore-hero.art', why);
          await _step(tester, 'D', _stop(page.ids[0], 0), why);
          _expectRowOne(page, page.ids[0], why);
        }
      }, tester);
    },
  );

  testWidgets('in a state focus is on its button, and with none in the header; '
      'as the page comes it goes to the hero, by the header while that loads', (
    tester,
  ) async {
    await _onEachTv((pump, keys, why) async {
      final none = catalogsState(addons: [], searches: false);
      final noCatalogs = catalogsState(
        addons: [
          addonAt('links.test', resources: ['stream']),
        ],
      );
      final page = await pump(none);
      expect(focusedStopId(), 'explore-state.addons', reason: why);
      await press(tester, 'O');
      expect(page.navigator.pages, [SettingsPage.stremioDiscover], reason: why);
      await page.show(noCatalogs);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-state.addons', reason: why);
      await page.show(_films(4));
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-hero.art', reason: why);

      // The last add-on goes from under a card.
      await _step(tester, 'DD', _stop(page.ids[1], 0), why);
      await page.show(none);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-state.addons', reason: why);
      expect(page.position.pixels, 0, reason: why);

      for (final state in [
        catalogsState(every: _empty),
        catalogsState(every: const CatalogRowFailed(FailureReason.offline)),
      ]) {
        final page = await pump(state);
        expect(focusedStopId(), 'explore-state.retry', reason: why);
        await press(tester, 'O');
        expect(page.catalogs.calls, contains('retry'), reason: why);
        await page.show(catalogsState());
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-search', reason: why);
        await page.show(_films(4, {0: _empty}));
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-hero.art', reason: why);
      }

      await pump(const ExploreCatalogsState(catalogs: BrowsableCatalogsOff()));
      expect(focusedStopId(), 'explore-source', reason: why);
    }, tester);
  });

  testWidgets(
    'the row with focus stays on the keyline as rows above it go, come '
    'back and turn wide, and as an add-on comes and goes; each row keeps the '
    'card it was left on',
    (tester) async {
      await _onEachTv((pump, keys, why) async {
        final films = addonWith('films.test', 12);
        final shows = addonWith('shows.test', 3, name: 'Made-up Shows');
        ExploreCatalogsState state([
          Map<int, CatalogRowLoad> rows = const {},
          bool both = false,
        ]) => catalogsState(
          addons: [if (both) shows, films],
          every: catalogRow(6),
          rows: rows,
        );
        final page = await pump(state());
        final ids = page.ids;
        final left = ids[4], seen = ids[5];
        await _step(tester, 'DDDDD${keys.end * 2}', _stop(left, 2), why);
        await _step(tester, 'D', _stop(seen, 0), why);
        _expectOnKeyline(page, seen, why);
        for (final (what, next) in [
          ('a row above goes', state({1: _empty})),
          ('two more go', state({0: _empty, 1: _empty, 3: _empty})),
          ('they come back', state()),
          ('one turns wide', state({2: catalogRow(6, landscape: true)})),
          ('an add-on is switched on', state(const {}, true)),
          ('one of its rows goes', state({1: _empty}, true)),
          ('it is removed', state()),
          ('a row below goes', state({7: _empty})),
        ]) {
          await _staysOnLine(tester, page, next, seen, 0, '$why: $what');
        }
        // The row above, by its name: it was the fifth, and is the third now.
        await page.show(state({0: _empty, 1: _empty}));
        await tester.pumpAndSettle();
        await _step(tester, 'U', _stop(left, 2), why);
        _expectOnKeyline(page, left, why);
      }, tester);
    },
  );

  testWidgets('a row that goes from under focus hands it to the row that takes '
      'its place, or, when it was the last, to the one above; so does an '
      "add-on's", (tester) async {
    await _onEachTv((pump, keys, why) async {
      final page = await pump(_films(6));
      final ids = page.ids;
      await _step(tester, 'DDDD', _stop(ids[3], 0), why);
      await page.show(_films(6, {3: _empty}));
      await tester.pumpAndSettle();
      expect(focusedStopId(), _stop(ids[4], 0), reason: why);
      _expectOnKeyline(page, ids[4], why);

      // Its next one is empty too.
      await page.show(_films(6, {3: _empty, 4: _empty}));
      await tester.pumpAndSettle();
      expect(focusedStopId(), _stop(ids[5], 0), reason: why);
      await page.show(_films(6, {3: _empty, 4: _empty, 5: _empty}));
      await tester.pumpAndSettle();
      expect(focusedStopId(), _stop(ids[2], 0), reason: why);

      final films = addonWith('films.test', 2);
      final shows = addonWith('shows.test', 3, name: 'Made-up Shows');
      final music = addonWith('music.test', 3, name: 'Made-up Music');
      ExploreCatalogsState of(List<Object> addons) =>
          catalogsState(addons: [...addons.cast()], every: catalogRow(6));
      final both = await pump(of([films, shows, music]));
      final named = both.ids;
      await _step(tester, 'DDDD', _stop(named[3], 0), why);
      await both.show(of([films, music]));
      await tester.pumpAndSettle();
      expect(focusedStopId(), _stop(named[5], 0), reason: why);
      await both.show(of([films]));
      await tester.pumpAndSettle();
      expect(focusedStopId(), _stop(named[1], 0), reason: why);
    }, tester);
  });

  testWidgets('a row that loads under focus keeps it as it lands wide, fails, '
      'waits at a check and shows again, on the keyline throughout; Verify is '
      'one press from Retry', (tester) async {
    await _onEachTv((pump, keys, why) async {
      const loading = CatalogRowLoading();
      final page = await pump(_films(8, {3: loading}));
      final id = page.ids[3];
      await _step(tester, 'DDDD', _stop(id, 0), why);
      _expectOnKeyline(page, id, why);
      expect(page.inRow(id, find.byType(NfPosterCard)), findsNothing);

      Future<void> becomes(CatalogRowLoad load, Object at) => _staysOnLine(
        tester,
        page,
        _films(8, {3: load}),
        id,
        at,
        '$why: $load',
      );
      await becomes(catalogRow(6, landscape: true), 0);
      expect(page.inRow(id, find.byType(NfWideCard)), findsWidgets);
      await becomes(loading, 0);
      await becomes(_check, 'retry');
      page.catalogs.calls.clear();
      await press(tester, 'O');
      expect(page.catalogs.calls, ['retryRow $id'], reason: why);
      await _step(tester, keys.end, _stop(id, 'verify'), why);
      await press(tester, 'O');
      expect(page.checks.verifyCalls, ['films.test'], reason: why);
      await _step(tester, keys.start, _stop(id, 'retry'), why);
      await _step(tester, keys.end, _stop(id, 'verify'), why);
      // The person passed it: the row asks again, and lands under Verify.
      await becomes(loading, 0);
      await becomes(catalogRow(6), 0);
      expect(page.inRow(id, find.byType(NfPosterCard)), findsWidgets);
    }, tester);
  });

  testWidgets(
    'a held Down past 60 rows asks for none of those it passes, and for '
    'those it comes to rest on',
    (tester) async {
      await _onEachTv((pump, keys, why) async {
        final page = await pump(
          catalogsState(
            addons: [addonWith('films.test', 60)],
            rows: {0: catalogRow(6)},
          ),
        );
        await tester.pump(const Duration(milliseconds: 150));
        final before = [...page.catalogs.asked];
        final passed = <String>{};
        await hold(
          tester,
          'D',
          repeats: 40,
          wait: (gap) async {
            await tester.pump(gap);
            passed.addAll(page.built);
            expect(page.catalogs.asked, before, reason: why);
          },
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 150));
        expect(passed.length, greaterThan(30), reason: why);
        expect(
          page.catalogs.asked.skip(before.length),
          unorderedEquals([
            for (final id in page.built)
              if (!before.contains(id)) id,
          ]),
          reason: why,
        );
        expect(page.built.length, lessThan(6), reason: why);
      }, tester);
    },
  );

  testWidgets(
    'the notice has no stop, and comes and goes without moving focus or '
    'the row that has it',
    (tester) async {
      await _onEachTv((pump, keys, why) async {
        ExploreCatalogsState state({required bool streams}) => catalogsState(
          addons: [addonWith('films.test', 6, streams: streams)],
          every: catalogRow(6),
        );
        final page = await pump(state(streams: false));
        final ids = page.ids;
        expect(
          find.byType(ExploreNotice, skipOffstage: false),
          findsOneWidget,
          reason: why,
        );
        expect(focusedStopId(), 'explore-hero.art', reason: why);
        for (final streams in [true, false]) {
          await page.show(state(streams: streams));
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'explore-hero.art', reason: why);
          expect(page.position.pixels, 0, reason: why);
        }

        await _step(tester, 'D', _stop(ids[0], 0), why);
        _expectRowOne(page, ids[0], why);
        final top = page.topOf(ids[0]);
        for (final streams in [true, false]) {
          final tops = await page.show(
            state(streams: streams),
            watched: ids[0],
          );
          await tester.pumpAndSettle();
          expect(tops, everyElement(moreOrLessEquals(top)), reason: why);
          _expectRowOne(page, ids[0], why);
          expect(focusedStopId(), _stop(ids[0], 0), reason: why);
        }
        await _step(tester, 'U', 'explore-hero.art', why);
        expect(page.position.pixels, 0, reason: why);

        await _step(tester, 'DDD', _stop(ids[2], 0), why);
        for (final streams in [true, false]) {
          await _staysOnLine(
            tester,
            page,
            state(streams: streams),
            ids[2],
            0,
            '$why: streams $streams',
          );
        }
      }, tester);
    },
  );
}
