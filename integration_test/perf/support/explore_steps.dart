/// Explore's perf steps (plan 3F, Ruling 3F-26): TMDB's stand-in, a poster
/// server of the art, and AniList's stand-in, its art on that server and its
/// titles linked to TMDB's stand-in's, served from the suite's own process on
/// the loopback; the overrides that put the app's TMDB and AniList clients on
/// them; the landing step that lands a mode's rows before a hold or a walk
/// ([ExploreSteps.landRows]; Ruling 3F-33, I4); the step that puts focus on
/// a stop of Explore's ([ExploreSteps.focusOn]); and the clean-up that every
/// suite that shows Explore runs in a `finally` ([ExploreSteps.reset] and
/// [ExploreSteps.close]).
///
/// Every value comes by overrides, through `startApp(overrides:)`, as
/// Search's steps' do, so `memory_tour.sh`'s drive, which passes no define,
/// needs no change. TMDB's stand-in's key is made up, and nothing here prints
/// it or reads a real one.
///
/// [ExploreSteps.landRows] pumps, as Ruling 3F-26 has it, before any window
/// measures, as Search's steps pump to land focus
/// (`SearchSteps._untilFocused`); nothing else here pumps.
// What could not be written back or stopped is printed, as a PERF_EXPLORE
// line.
// ignore_for_file: avoid_print
library;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show Element;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, TmdbStandIn, focusedStopId;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show
        ExploreFeedDropped,
        ExploreFeedLive,
        ExploreFeedState,
        ExploreRowShown,
        exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreMode, kExploreAnimeRows, kExploreTmdbRows;
import 'package:skystream/features/explore/presentation/explore_screen.dart'
    show ExploreScreen;

import 'anilist_override.dart';
import 'perf_report.dart' show pollUntil;
import 'poster_server.dart';
import 'tmdb_override.dart';

/// What each line about the clean-up starts with: clear of the memory tour's
/// `PERF_TOUR ` lines, which memory_tour.sh reads, and of the other steps'
/// `PERF_HOME`, `PERF_SYNCED` and `PERF_SEARCH` ones.
const _undo = 'PERF_EXPLORE';

/// TMDB's stand-in's key: made up, named so, never a real one, and never
/// printed.
const _tmdbKey = 'fake-explore-steps-tmdb-key';

/// Explore's three preferences, in the order [ExploreSteps.reset] writes
/// them back: the mode, the Explore language and Anime mode's title
/// language.
const List<PrefKey<String>> _explorePreferences = [
  PrefKeys.exploreMode,
  PrefKeys.exploreLanguage,
  PrefKeys.exploreAnimeTitleLanguage,
];

/// Explore over its stand-ins, for Explore's suites (Ruling 3F-26):
///
/// - [serve] starts TMDB's stand-in with a made-up key, a [PosterServer] of
///   [posters] posters and [backdrops] backdrops, and AniList's stand-in of
///   [anime] titles, its art under the poster server's AniList root and its
///   titles linked to TMDB's stand-in's by [tmdbIdOf], all on the loopback;
/// - [overrides] put the app's TMDB client on TMDB's stand-in, its art on
///   the poster server, and AniList's endpoints on AniList's stand-in, for
///   `startApp(overrides:)`;
/// - [landRows] lands a mode's rows, before a suite's hold and its walk;
/// - [focusOn] puts focus on a stop of Explore's, where a suite's hold or
///   window starts, on any device: off a TV first focus is nothing;
/// - [reset] writes Explore's three preferences back, and [close] stops the
///   servers, each in the `finally` of every suite that shows Explore,
///   whatever it found. So no later suite on the same install starts in
///   Anime mode and asks the real AniList (EF§6).
final class ExploreSteps {
  ExploreSteps._(this._tmdb, this._posters, this._aniList);

  /// How many films TMDB's stand-in holds: ids 1 to 60.
  static const int films = 60;

  /// How many series TMDB's stand-in holds: ids 1001 to 1030.
  static const int series = 30;

  /// How many titles AniList's stand-in holds: ids 1 to 120.
  static const int anime = 120;

  /// How many posters the poster server draws: a TMDB title's poster and an
  /// anime's cover are poster `id % 105`.
  static const int posters = 105;

  /// How many backdrops the poster server writes: a TMDB title's backdrop,
  /// and an anime's banner and ani.zip's fanart, are backdrop `id % 8`.
  static const int backdrops = 8;

  /// How long [landRows] waits for a mode's rows to show.
  static const Duration landBound = Duration(seconds: 30);

  /// How long [landRows] pumps between its reads of the rows.
  static const Duration _landStep = Duration(milliseconds: 100);

  /// How long each write of [reset] may take.
  static const Duration _undoBound = Duration(seconds: 10);

  /// Serves TMDB's stand-in, with [films] films, [series] series and a
  /// made-up key; a [PosterServer] of [posters] posters and [backdrops]
  /// backdrops; and AniList's stand-in, with [anime] titles, its art under the
  /// poster server's [PosterServer.aniListArt], and ani.zip's TMDB id of each
  /// title [tmdbIdOf]'s. Each is on the loopback.
  ///
  /// A server that fails to start fails it, with those already up stopped.
  static Future<ExploreSteps> serve() async {
    TmdbStandIn? tmdb;
    PosterServer? art;
    try {
      tmdb = await TmdbStandIn.start(
        key: _tmdbKey,
        movies: films,
        series: series,
      );
      art = await PosterServer.start(count: posters, backdrops: backdrops);
      final aniList = await AniListStandIn.start(
        anime: anime,
        art: art.aniListArt,
        tmdbIdOf: tmdbIdOf,
      );
      return ExploreSteps._(tmdb, art, aniList);
    } on Object {
      await art?.close();
      await tmdb?.close();
      rethrow;
    }
  }

  /// The TMDB id ani.zip gives AniList's title [aniListId] (Ruling 3F-26):
  /// each AniList film is linked to one of TMDB's stand-in's films, and every
  /// other title to one of its series, so a card opens on the title its kind
  /// names. AniList's stand-in makes each title whose id is a multiple of 4 a
  /// film, `MOVIE`, and every other one TV, ONA or OVA: its 30 films go to
  /// films 1 to 30, one each, and its 90 others go round the 30 series.
  static int tmdbIdOf(int aniListId) => aniListId % 4 == 0
      ? (aniListId ~/ 4 - 1) % films + 1
      : 1001 + (aniListId - 1) % series;

  final TmdbStandIn _tmdb;
  final PosterServer _posters;
  final AniListStandIn _aniList;

  /// The app's providers on the steps' servers, for `startApp(overrides:)`:
  ///
  /// - `tmdbClientProvider`, [tmdbClientOverrideOf]'s: a TMDB client over
  ///   `skyDioProvider`'s client, as the app's, with TMDB's stand-in's
  ///   made-up key, and the poster server's [PosterServer.tmdbImages] for its
  ///   art;
  /// - `aniListEndpointsProvider`, [aniListClientOverrideOf]'s: AniList's
  ///   stand-in's two routes, on which the app's own provider builds
  ///   AniList's client, with its gate, its gap and its memos.
  late final List<Override> overrides = List.unmodifiable([
    tmdbClientOverrideOf(_tmdb, art: _posters),
    aniListClientOverrideOf(_aniList),
  ]);

  /// TMDB's stand-in, for tests.
  @visibleForTesting
  TmdbStandIn get debugTmdb => _tmdb;

  /// AniList's stand-in, for tests.
  @visibleForTesting
  AniListStandIn get debugAniList => _aniList;

  /// Where the pictures of a person's add-ons are, for the suites that show
  /// Explore's Stremio page over `ExploreAddons` (plan 3S, Task 3S-13).
  Uri get addonArt => _posters.stremioArt;

  /// How many requests the two stand-ins have answered so far: TMDB's, and
  /// AniList's and ani.zip's. The art is the poster server's, and counts
  /// for nothing.
  int get requests =>
      requestsOf(ExploreMode.tmdb) + requestsOf(ExploreMode.anime);

  /// How many of them were [mode]'s: TMDB's, or AniList's and ani.zip's. The
  /// add-ons of Stremio's page are none of these steps' (`ExploreAddons`).
  int requestsOf(ExploreMode mode) => switch (mode) {
    ExploreMode.tmdb => _tmdb.requests.length,
    ExploreMode.anime => _aniList.requests.length,
    ExploreMode.stremio => throw ArgumentError.value(
      mode,
      'mode',
      'its requests are counted by ExploreAddons',
    ),
  };

  /// Lands [mode]'s rows (Ruling 3F-26; Ruling 3F-33, I4): while Explore
  /// shows, it asks each of the mode's rows once, through the feed's `want`,
  /// which asks a row only while it is idle, so a row the page has asked
  /// already is not asked again. Then it pumps, a frame each 100 ms, until
  /// every row reads [ExploreRowShown], within [landBound]. The feed keeps
  /// them, so each row the page builds later finds itself shown and asks
  /// nothing more, and where a hold or a walk ends never waits on an
  /// answer's timing.
  ///
  /// A suite calls it before its hold and before its walk, so the frames it
  /// pumps fall in no window it measures. Its clock is the binding's: the
  /// real one on a device, the test's fake one on the host.
  ///
  /// It fails with a [TestFailure] when Explore doesn't show, and when a row
  /// still doesn't read shown at [landBound], naming the mode, its key's
  /// state (`ExploreKeyState`: whether the mode can ask) and each row's
  /// state, none of which names an address or the key itself.
  static Future<void> landRows(
    WidgetTester tester,
    ProviderContainer container,
    ExploreMode mode,
  ) async {
    if (find.byType(ExploreScreen).evaluate().isEmpty) {
      throw TestFailure(
        "landRows lands Explore's ${mode.name} rows while Explore shows, and "
        'Explore does not show.',
      );
    }
    final feed = container.read(exploreFeedProvider.notifier);
    final count = switch (mode) {
      ExploreMode.tmdb => kExploreTmdbRows.length,
      ExploreMode.anime => kExploreAnimeRows.length,
      ExploreMode.stremio => throw ArgumentError.value(
        mode,
        'mode',
        "its rows are the add-ons' catalogs, not the feed's",
      ),
    };
    for (var row = 0; row < count; row++) {
      feed.want(mode, row);
    }
    final deadline = tester.binding.clock.now().add(landBound);
    while (true) {
      final state = container.read(exploreFeedProvider);
      if (state is ExploreFeedLive &&
          state.feedOf(mode).rows.every((row) => row is ExploreRowShown)) {
        return;
      }
      if (!tester.binding.clock.now().isBefore(deadline)) {
        throw TestFailure(
          "Explore's ${mode.name} rows did not all show within "
          '${landBound.inSeconds} s: ${_statesOf(state, mode)}.',
        );
      }
      await tester.pump(_landStep);
    }
  }

  /// Puts focus on Explore's stop [stopId] as code outside the focus engine
  /// asks it to (`FocusEngineController.focusStop`, which reveals the stop
  /// with a jump), once the stop is mounted on Explore's route and can take
  /// focus: it asks every 16 ms until the stop takes focus, within [within],
  /// 10 s unless a host test shortens it, and fails then, naming the stop
  /// (Ruling 3F-24). Explore's suites start their holds and their windows
  /// from a stop this way, as Home's do through `focusOnHome`: off a TV
  /// first focus is nothing. It never pumps.
  ///
  /// On a TV it asks once first focus has landed ([_entered]). A hero that
  /// lands after the rows would take focus from the stop, as no key has gone
  /// down, and then hold itself still.
  static Future<void> focusOn(
    WidgetTester tester,
    String stopId, {
    Duration within = const Duration(seconds: 10),
  }) => pollUntil(
    () {
      final screens = find.byType(ExploreScreen).evaluate();
      if (screens.isEmpty) return false;
      final screen = screens.first;
      return _entered(screen) &&
          FocusEngine.of(screen)
              .focusStop(FocusMemory.routeKeyOf(screen), stopId);
    },
    within: within,
    what: '$stopId to be mounted on Explore and take focus',
  );

  /// Whether first focus has landed on [screen], Explore's: off a TV none
  /// comes. While the hero loads, a TV's waits in the header, on Search, or on
  /// the source where there is no Search, and goes to the hero as that lands.
  static bool _entered(Element screen) {
    final facts = ProviderScope.containerOf(
      screen,
      listen: false,
    ).read(deviceFactsProvider);
    if (!facts.isTv) return true;
    final stop = focusedStopId();
    return stop != null &&
        stop.startsWith('explore-') &&
        !const {'explore-search', 'explore-source'}.contains(stop);
  }

  /// [mode]'s rows in [state], for a failure: whether the mode could ask,
  /// and each row's state, by its place from 1; or that the feed dropped.
  static String _statesOf(ExploreFeedState state, ExploreMode mode) {
    switch (state) {
      case ExploreFeedLive():
        final feed = state.feedOf(mode);
        final rows = [
          for (final (at, row) in feed.rows.indexed) 'row ${at + 1} $row',
        ];
        return 'its key state ${feed.key.name}, ${rows.join(', ')}';
      case ExploreFeedDropped():
        return 'the feed dropped at a memory warning, and every row with it';
    }
  }

  /// Writes Explore's three preferences back to a fresh install's (Ruling
  /// 3F-26), through [container]'s preferences store, each within 10 s and
  /// in a try of its own: the mode `tmdb`, the Explore language `en-US` and
  /// Anime mode's title language `english`, each its key's default. The feed
  /// reads them as it builds, so the next launch, and the next suite on the
  /// same install, starts from them.
  ///
  /// It never throws, since a suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: a write that fails is printed as a
  /// `PERF_EXPLORE` line, by the preference's name and the error's type
  /// alone.
  Future<void> reset(ProviderContainer container) async {
    for (final pref in _explorePreferences) {
      try {
        await container
            .read(preferencesProvider)
            .set(pref, pref.defaultValue)
            .timeout(_undoBound);
      } on Object catch (error) {
        print(
          '$_undo could not write ${pref.name} back (${error.runtimeType})',
        );
      }
    }
  }

  /// Stops the three servers, each whatever came of the others, which drops
  /// their connections and so cannot hang. A server stopped already stops
  /// again with nothing to do. It never throws: what could not be stopped is
  /// printed as a `PERF_EXPLORE` line, by its type alone.
  Future<void> close() async {
    for (final (what, stop) in [
      ("TMDB's stand-in", _tmdb.close),
      ("AniList's stand-in", _aniList.close),
      ('the art', _posters.close),
    ]) {
      try {
        await stop();
      } on Object catch (error) {
        print('$_undo could not stop $what (${error.runtimeType})');
      }
    }
  }
}
