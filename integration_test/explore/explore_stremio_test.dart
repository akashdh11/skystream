/// Explore's Stremio page and Explore's own search on a device (plan 3S, Task
/// 3S-13): `EXPLORE-STREMIO`, the real app driven as a person drives it, by the
/// D-pad on a TV, by touch on a phone and a tablet, and by the pointer on
/// macOS.
///
/// It is `explore_screen_test.dart`'s companion, over the same steps
/// (`integration_test/support/explore_suite_steps.dart`), and runs as that
/// does: the preview app alone (`expectPreviewApp`), on a fresh install,
/// everything it asks served by the suite's own process on the loopback.
/// `ExploreSteps` serves TMDB, AniList and the pictures, and [ExploreAddons]
/// two add-ons that are nobody's: one with films, series, wide pictures and a
/// catalog for searches, and one whose three catalogs are empty, slow and
/// failing.
///
/// **The steps**, the same on every target; a TV's presses, or a tap or a
/// click:
/// 1. **`rows`:** the two add-ons are added through the app's own store of
///    add-ons, Explore opens, and Stremio is picked by the header's source.
///    Each catalog has its row, in the add-ons' order: posters, series, wide
///    cards; the empty one goes; the slow one loads; the failing one says so.
///    On a TV the walk down the page enters each, and a row that goes from
///    under focus hands it on to the row that takes its place.
/// 2. **`mended`:** the slow add-on answers, and its row shows. The failing
///    catalog is mended, and Retry in its row shows its titles.
/// 3. **`grid`:** View all of the first row, by its end tile on a TV and its
///    heading elsewhere: the catalog's own page, its genres as chips. A genre asks
///    the add-on for it, and the page shows its titles alone. Back returns to
///    where it was opened from.
/// 4. **`title`:** the first row's first card opens the add-on's title, loaded
///    from its page, and Back returns to the card with Explore's place kept.
/// 5. **`search`:** in Stremio, Anime, then Movies & Shows, the header's Search
///    opens the page over that source; a word typed, by the letter grid on a
///    TV, finds its titles; it asks that source and no other; and Back returns
///    to Explore, whose source hasn't changed.
///
/// It prints one line, `EXPLORE-STREMIO {…}`, whatever it found: counts, states
/// and flags alone, null for a step not reached. No address, no word typed and
/// no title is in it: an add-on's address can hold a person's key, and a suite
/// that prints one here would teach the next one to.
///
/// ## Running it
///
/// As `explore_screen_test.dart` runs, on the same targets, with this file's
/// name in its place: from the app's folder, on a fresh install of the preview
/// app, uninstalled first. A TV and a phone are held as they boot, a phone
/// upright:
///
/// ```bash
/// flutter test integration_test/explore/explore_stremio_test.dart \
///   -d DEVICE --flavor preview \
///   --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true
/// ```
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nightfall/nightfall.dart' show NfPosterCard, NfWideCard;
import 'package:sky_core/sky_core.dart' show StremioCatalogGrid, StremioTitle;
import 'package:sky_test/sky_test.dart'
    show findStop, focusedStopId, letterGridPath, letterGridPresses, press;
import 'package:skystream/common/data/data_providers.dart'
    show searchHistoryStoreProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/explore/application/explore_view_state.dart'
    show ExplorePage, ExploreRowShape, ExploreRowStatus, ExploreRowView;
import 'package:skystream/features/explore/explore.dart' show ExploreSearchPage;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;
import 'package:skystream/features/title/title.dart'
    show TitleScreen, titlePageOf;

import '../perf/support/explore_addons.dart'
    show ExploreAddons, exploreAddonGenres;
import '../perf/support/explore_steps.dart' show ExploreSteps;
import '../support/device_steps.dart' show keepAwake, typeWithAction;
import '../support/explore_suite_steps.dart';
import '../support/plain_app.dart' show expectPreviewApp;
import '../support/suite_steps.dart' show SuiteSteps;

/// How far apart two places are that count as one.
const _slack = 0.5;

/// How long a page over Explore may take to open and show what it is of.
const _openBound = Duration(seconds: 60);

/// The stops of the page's header and of the pages over it.
const _heroStop = 'explore-hero.art';
const _searchStop = 'explore-search';
const _fieldStop = 'search-field';
const _letters = 'explore-search-letters';
const _found = 'explore-search-grid';

/// What is searched for in each source, in the order they are searched: a word
/// that its titles' names hold.
const _words = {
  ExploreMode.stremio: 'film',
  ExploreMode.anime: 'anime',
  ExploreMode.tmdb: 'film',
};

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "Explore's Stremio page over two add-ons: a row in each state, a mended "
    'one, View all and a genre, a title and Back; then a search in each of '
    "Explore's three sources",
    (tester) async {
      final line = <String, Object?>{
        'form': null,
        'rows': null,
        'mended': null,
        'grid': null,
        'title': null,
        'search': <String, Object?>{
          for (final mode in _words.keys) mode.name: null,
        },
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      ExploreSteps? steps;
      ExploreAddons? addons;
      ProviderContainer? app;
      keepAwake();
      try {
        await expectPreviewApp();
        final served = steps = await ExploreSteps.serve();
        final given = addons = await ExploreAddons.serveStates(
          art: served.addonArt,
        );
        final container = app = await startRealApp(tester, served.overrides);
        await _Run(tester, container, served, given, line).run();
      } finally {
        print('EXPLORE-STREMIO ${jsonEncode(line)}');
        if (app != null) {
          await _forgetSearches(app);
          await addons?.remove(app);
          await steps?.reset(app);
        }
        await addons?.close();
        await steps?.close();
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// Takes [_words] off the app's one history of searches again. It never throws:
/// what could not be taken off is printed, by its type alone.
Future<void> _forgetSearches(ProviderContainer app) async {
  for (final word in {..._words.values}) {
    try {
      await app
          .read(searchHistoryStoreProvider)
          .remove(word)
          .timeout(const Duration(seconds: 10));
    } on Object catch (error) {
      print('EXPLORE-STREMIO could not forget a search (${error.runtimeType})');
    }
  }
}

final class _Run with SuiteSteps, ExploreSuiteSteps {
  _Run(this.tester, this.container, this.steps, this.addons, this.line);

  @override
  final WidgetTester tester;
  @override
  final ProviderContainer container;
  final ExploreSteps steps;
  final ExploreAddons addons;

  /// The EXPLORE-STREMIO line.
  final Map<String, Object?> line;

  @override
  late final SuiteForm suiteForm;

  bool get _tv => suiteForm == SuiteForm.tv;

  Future<void> run() async {
    suiteForm = formDriven();
    line['form'] = suiteForm.name;
    expectMotionAndNoReader();
    if (suiteForm == SuiteForm.phone) expectUpright();
    await addons.install(container);
    await until(
      () => addons.installed(container),
      'both add-ons served by the app',
      within: _openBound,
    );
    await openExplore();
    await _pickSource(ExploreMode.stremio);
    await _rows();
    await _mend();
    await _viewAll();
    await _title();
    for (final MapEntry(key: mode, value: word) in _words.entries) {
      if (modeShown() != mode) await _pickSource(mode);
      await _search(mode, word);
    }
  }

  // -- The page ---------------------------------------------------------------

  /// The page's rows, in the add-ons' order; none in a state of the page's.
  List<ExploreRowView> _pageRows() => switch (exploreView().body) {
    ExplorePage(:final rows) => rows,
    _ => const [],
  };

  /// The row of the catalog called [id] by its add-on, of [type].
  ExploreRowView _row(String id, {String type = 'movie'}) =>
      _pageRows().singleWhere(
        (row) =>
            row.catalog?.catalog.id == id && row.catalog?.catalog.type == type,
        orElse: () =>
            fail("Explore's page has no row of the catalog $type/$id"),
      );

  String _group(ExploreRowView row) => 'explore-stremio.${row.id}';

  /// Picks [mode] by the header's source, and waits for what its page first
  /// shows. On a TV from anywhere on the page: Up until the header has focus.
  Future<void> _pickSource(ExploreMode mode) async {
    if (!_tv) {
      await _toHeader();
      await chooseSource(mode);
    } else {
      await _toHeader();
      if (focusedStopId() != kSourceStop) {
        await move('L', kSourceStop, 'Left from Search reaches the source');
      }
      final shown = modeShown()!;
      await press(tester, 'O');
      await focusOn(
        sourceRow(shown),
        'OK on the source opens its picker, on the source shown',
      );
      final by = mode.index - shown.index;
      await press(tester, (by < 0 ? 'U' : 'D') * by.abs());
      await focusOn(sourceRow(mode), 'the picker lists ${mode.name}');
      await press(tester, 'O');
      await until(
        () =>
            modeShown() == mode && findStop(sourceRow(mode)).evaluate().isEmpty,
        '${mode.name} picked, and the picker closed',
      );
      await focusOn(kSourceStop, 'the picker hands focus back to the source');
    }
    await until(
      () => _pageRows().any((row) => row.status == ExploreRowStatus.shown),
      "a row of ${mode.name}'s page shown",
      within: _openBound,
    );
  }

  /// The page at its top, its header in reach: by Up on a TV, a press at a time
  /// until focus is on one of its stops.
  Future<void> _toHeader() async {
    if (!_tv) {
      explorePosition(modeShown()!).jumpTo(0);
      await tester.pump();
      return;
    }
    bool there() => const {kSourceStop, _searchStop}.contains(focusedStopId());
    for (var i = 0; i < _pageRows().length + 2 && !there(); i++) {
      final from = focusedStopId();
      await press(tester, 'U');
      await until(() => focusedStopId() != from, 'Up from $from to go up');
      await _still();
    }
    expect(
      there(),
      isTrue,
      reason:
          'Up goes to the header, and it is on '
          '${focusedStopId()}',
    );
  }

  /// Down from the header to the first row's first card, through the hero.
  Future<void> _tvToRowOne() async {
    await _toHeader();
    await until(
      () => switch (exploreView().body) {
        ExplorePage(:final hero) => hero.slides.isNotEmpty,
        _ => false,
      },
      "the hero's slides, of the first catalog with backgrounds",
    );
    await move('D', _heroStop, 'Down from the header reaches the hero');
    await move(
      'D',
      '${_group(_row('popular'))}.0',
      "Down from the hero reaches row 1's first card",
    );
  }

  /// Waits until the page has held still for four frames of 100 ms.
  Future<void> _still() async {
    final mode = modeShown()!;
    var last = exploreOffset(mode);
    var still = 0;
    await until(() {
      final now = exploreOffset(mode);
      still = (now - last).abs() <= _slack ? still + 1 : 0;
      last = now;
      return still >= 4;
    }, 'the page to hold still');
  }

  /// Scrolls the page down, half its view at a time, until [row] is built, then
  /// into reach, and lets the page rest, which a catalog's row waits for to
  /// ask.
  Future<void> _bring(ExploreRowView row) async {
    const mode = ExploreMode.stremio;
    final slot = find.byWidgetPredicate(
      (widget) => widget is ExploreRowSlot && widget.row.id == row.id,
      skipOffstage: false,
      description: 'the slot of the row ${row.id}',
    );
    for (var i = 0; i < 20 && slot.evaluate().isEmpty; i++) {
      final position = explorePosition(mode);
      if (position.pixels >= position.maxScrollExtent - _slack) break;
      position.jumpTo(
        math.min(
          position.pixels + position.viewportDimension / 2,
          position.maxScrollExtent,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
    if (slot.evaluate().isEmpty) return;
    await Scrollable.ensureVisible(tester.element(slot), alignment: 0.5);
    await _still();
  }

  // -- 1: the rows ------------------------------------------------------------

  /// Step 1: each catalog's row as it answers.
  Future<void> _rows() async {
    expect(
      [for (final row in _pageRows()) row.catalog?.catalog.id],
      ['popular', 'running', 'wide', 'empty', 'slow', 'failing'],
      reason:
          "a row for each catalog a person can browse, in the add-ons' order: "
          'none for the one that only a search asks',
    );
    if (_tv) {
      await _tvToRowOne();
      await move(
        'D',
        '${_group(_row('running', type: 'series'))}.0',
        "Down from row 1 reaches the series' first card",
      );
      await move(
        'D',
        '${_group(_row('wide'))}.0',
        "Down reaches the wide row's first card",
      );
      await press(tester, 'D');
      await focusOn(
        '${_group(_row('slow'))}.0',
        'Down goes to the empty row while it loads, and as that one goes, to '
            'the row that takes its place',
      );
      await until(
        () => _row('slow').status == ExploreRowStatus.loading,
        'the slow row loading',
      );
      await press(tester, 'D');
      await until(
        () => focusedStopId() == '${_group(_row('failing'))}.retry',
        "Down reaches the failing row's Retry",
      );
    } else {
      for (final id in ['popular', 'wide', 'empty', 'slow', 'failing']) {
        await _bring(_row(id));
      }
    }
    await until(
      () =>
          _row('empty').status == ExploreRowStatus.empty &&
          _row('failing').status == ExploreRowStatus.failed,
      'the empty catalog and the failing one answered',
    );
    await until(
      () => addons.others.waiting > 0,
      'the slow add-on asked, and waiting',
    );
    final wide = _row('wide');
    line['rows'] = {
      for (final status in ExploreRowStatus.values)
        status.name: _pageRows().where((row) => row.status == status).length,
      'wide': wide.shape == ExploreRowShape.wide,
    };
    expect(
      wide.shape,
      ExploreRowShape.wide,
      reason: "a catalog of wide pictures has wide cards: $wide",
    );
    expect(
      _row('slow').status,
      ExploreRowStatus.loading,
      reason: 'an add-on that answers late holds its own row alone',
    );
    expect(
      _row('empty').shape,
      ExploreRowShape.gone,
      reason: 'a catalog with no title has no row',
    );
  }

  // -- 2: what comes back -----------------------------------------------------

  /// Step 2: the slow catalog answers, and Retry brings the mended one.
  Future<void> _mend() async {
    addons.others.release('movie/slow');
    await until(
      () => _row('slow').status == ExploreRowStatus.shown,
      'the slow row, once its add-on answered',
    );
    addons.others.mend('movie/failing');
    final retry = '${_group(_row('failing'))}.retry';
    if (_tv) {
      await focusOn(
        retry,
        'a row that lands above leaves focus on the Retry it was on',
      );
      await press(tester, 'O');
    } else {
      await hit(retry);
    }
    await until(
      () => _row('failing').status == ExploreRowStatus.shown,
      "Retry to show the mended catalog's titles",
    );
    if (_tv) {
      await focusOn(
        '${_group(_row('failing'))}.0',
        'Retry hands focus to the first card of what it brought',
      );
    }
    line['mended'] = _pageRows()
        .where((row) => row.status == ExploreRowStatus.shown)
        .length;
  }

  // -- 3: View all ------------------------------------------------------------

  /// Step 3: the first row's page, a genre of it, and Back.
  Future<void> _viewAll() async {
    final row = _row('popular');
    final group = _group(row);
    if (_tv) {
      await _tvToRowOne();
      for (var card = 1; card < row.items.length; card++) {
        await move('R', '$group.$card', 'Right goes along the row');
      }
      await move('R', '$group.end', "Right reaches the row's end tile");
      await press(tester, 'O');
    } else {
      await _toHeader();
      await hit('$group.viewAll');
    }
    final page = find.byType(GridPage);
    await until(
      () => opened(page) && _cardsOf(page).isNotEmpty,
      "View all to open the catalog's page, with its titles",
      within: _openBound,
    );
    final target = tester.widget<GridPage>(page).target;
    expect(
      target is StremioCatalogGrid &&
          target.type == 'movie' &&
          target.id == 'popular' &&
          target.addonRef == row.catalog!.addonRef,
      isTrue,
      reason: "View all is of the row's catalog",
    );
    final all = _cardsOf(page).first;

    // The second genre: All is the first chip, and the first title is of the
    // first genre, so what the page shows changes.
    const chip = 'grid-filters.2';
    if (_tv) {
      await focusOn('grid.0', "the page takes focus on its first title");
      await press(tester, 'U');
      await until(
        () => focusedStopId()?.startsWith('grid-filters.') ?? false,
        'Up from the titles to reach the genres',
      );
      while (focusedStopId() != chip) {
        final from = focusedStopId();
        await press(tester, 'R');
        await until(() => focusedStopId() != from, 'Right along the genres');
      }
      await press(tester, 'O');
    } else {
      await hit(chip);
    }
    await until(
      () => _cardsOf(page).isNotEmpty && _cardsOf(page).first != all,
      'the genre to show its own titles',
    );
    expect(
      addons.films.requests.where(
        (ask) =>
            Uri.decodeQueryComponent(ask.path)
                .contains('genre=${exploreAddonGenres[1]}'),
      ),
      isNotEmpty,
      reason: 'the genre is asked of the add-on, by its name',
    );
    expect(_cardsOf(page).first, 'Stand-in Film 2', reason: "the genre's own");
    line['grid'] = {'genre': true, 'titles': _cardsOf(page).length};
    await _back(page, "the catalog's page");
    if (_tv) {
      await focusOn(
        '$group.end',
        'Back returns to the tile it was opened from',
      );
      // The row keeps the card focus left it on, for the next Down into it.
      for (var card = row.items.length - 1; card >= 0; card--) {
        await move('L', '$group.$card', 'Left goes back along the row');
      }
    }
  }

  /// The titles of the cards that [page] shows, as they are built.
  List<String> _cardsOf(Finder page) => [
    for (final element
        in find
            .descendant(
              of: page,
              matching: find.byWidgetPredicate(
                (widget) => widget is NfPosterCard || widget is NfWideCard,
              ),
            )
            .evaluate())
      switch (element.widget) {
        NfPosterCard(:final title) => title,
        NfWideCard(:final title) => title,
        _ => '',
      },
  ];

  // -- 4: a title -------------------------------------------------------------

  /// Step 4: the first row's first card opens its title; Back, and the page is
  /// where it was.
  Future<void> _title() async {
    final card = '${_group(_row('popular'))}.0';
    if (_tv) {
      await _tvToRowOne();
      await _still();
    } else {
      await revealStop(card, "row 1's first card");
    }
    final before = exploreOffset(ExploreMode.stremio);
    final item = _row('popular').items.first;
    if (_tv) {
      await press(tester, 'O');
    } else {
      await hit(card);
    }
    final title = find.byType(TitleScreen);
    await until(() => opened(title), "the card to open its title's page");
    final page = titlePageOf(tester.element(title));
    await until(
      () => container.read(page.load) is TitleLoaded,
      "the title loaded from its add-on's page",
      within: _openBound,
    );
    final target = tester.widget<TitleScreen>(title).target;
    final loaded = container.read(page.load) as TitleLoaded;
    line['title'] = {
      'kind': target is StremioTitle ? target.type : '${target.runtimeType}',
      'named': loaded.title.item.title == item.title,
    };
    final own = item.target;
    expect(
      target is StremioTitle &&
          own is StremioTitle &&
          target.type == own.type &&
          target.id == own.id &&
          target.addonRef == own.addonRef,
      isTrue,
      reason: "the card opens its own title, with its add-on's ref",
    );
    expect(loaded.title.item.title, item.title, reason: 'the title it names');
    await _back(title, "the title's page");
    if (_tv) await focusOn(card, 'Back returns to the card');
    expect(
      exploreOffset(ExploreMode.stremio),
      moreOrLessEquals(before, epsilon: _slack),
      reason: "Back keeps Explore's place",
    );
  }

  // -- 5: the searches --------------------------------------------------------

  /// Step 5: [word] searched for in [mode], the source shown.
  Future<void> _search(ExploreMode mode, String word) async {
    await _toHeader();
    if (_tv && focusedStopId() != _searchStop) {
      await move('R', _searchStop, 'Right from the source reaches Search');
    }
    final before = await _asked();
    if (_tv) {
      await press(tester, 'O');
    } else {
      await hit(_searchStop);
    }
    final page = find.byType(ExploreSearchPage);
    await until(() => opened(page), "Search to open Explore's own search");
    if (_tv) {
      await focusOn(_fieldStop, 'the page opens on its field');
      await move('D', '$_letters.a', 'Down from the field reaches the letters');
      await press(tester, letterGridPresses(word));
      await press(
        tester,
        letterGridPath(word.substring(word.length - 1), 'submit'),
      );
      await focusOn('$_letters.submit', "along the letters to Search's key");
      await press(tester, 'O');
    } else {
      await typeWithAction(
        tester,
        findStop(_fieldStop),
        word,
        TextInputAction.search,
      );
    }
    await until(
      () =>
          findStop('$_found.0').evaluate().isNotEmpty &&
          _cardsOf(page).isNotEmpty,
      'the titles found in ${mode.name}',
      within: _openBound,
    );
    final titles = _cardsOf(page);
    (line['search']! as Map<String, Object?>)[mode.name] = titles.length;
    expect(
      titles.where((title) => !title.toLowerCase().contains(word)),
      isEmpty,
      reason: "each title found is ${mode.name}'s, with the word in its name",
    );
    final after = await _asked();
    expect(
      after[mode],
      greaterThan(before[mode]!),
      reason: '${mode.name} is asked',
    );
    expect(
      {...after}..remove(mode),
      {...before}..remove(mode),
      reason: 'a search in ${mode.name} asks no other source',
    );
    if (_tv) {
      await press(tester, 'R');
      await until(
        () => focusedStopId()?.startsWith('$_found.') ?? false,
        'Right from the letters to reach what was found',
      );
    }
    await _back(page, "Explore's search");
    if (_tv) await focusOn(_searchStop, 'Back returns to the header');
    expect(modeShown(), mode, reason: 'a search leaves the source as it was');
  }

  /// How many requests each source has answered, once none has answered one for
  /// 3 s: a page that was left may still wait for its rows, and AniList's
  /// client leaves 2 s between two.
  Future<Map<ExploreMode, int>> _asked() async {
    Map<ExploreMode, int> now() => {
      for (final mode in ExploreMode.values)
        mode: mode == ExploreMode.stremio
            ? addons.requests
            : steps.requestsOf(mode),
    };
    var last = now();
    final quiet = Stopwatch()..start();
    await until(() {
      final counts = now();
      if (!mapEquals(counts, last)) quiet.reset();
      last = counts;
      return quiet.elapsed >= const Duration(seconds: 3);
    }, 'every source to have answered');
    return last;
  }

  /// Back from [page], [what], to Explore.
  Future<void> _back(Finder page, String what) async {
    if (_tv) {
      await press(tester, 'B');
    } else {
      await back();
    }
    await until(
      () => page.evaluate().isEmpty && routeAtRest(explorePage(modeShown()!)),
      '$what to close on Back',
    );
  }
}
