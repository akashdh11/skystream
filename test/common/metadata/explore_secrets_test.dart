// Plan 3F, Task 3F-6 (Ruling 3F-30; OV3 §4.4 rule 3; D1): Explore keeps the
// person's TMDB key out of everything it leaves, shaped as plan 3A's D1 test
// (test/common/metadata/metadata_secrets_test.dart).
//
// Every path TMDB mode takes runs over TMDB's stand-in on the loopback,
// through the app's own providers and talker: rows, the hero with its
// details, a filter, a language, a 401, a 403, a 429, an outage and a cancel.
// None leaves the made-up key in:
// - a line talker logged: its message, its exception, its error or its
//   stack. The clients log a failure by its type (D1);
// - a failure: the feed keeps none but its reason, which its state holds;
// - a state's toString;
// - the grid target a TMDB or an Anime row's View all opens from a state,
//   read through Explore's controller over a navigator that notes it: its
//   query, its location or its toString;
// - a stored preference.
// Anime mode's paths (Task 3F-7) run over AniList's stand-in beside it:
// rows, the hero with its mappings, a filter, the title language, an
// outage, a cancel and a 429. AniList takes no key, and none of them may
// carry TMDB's: nor may a request AniList's stand-in was sent, in its
// path, its query, its headers or its body.
//
// The genres the filters list (Task 3F-10; Ruling 3F-58) run between the
// two, through exploreGenresProvider: TMDB's in the app's English and in
// its Hindi, Anime's 18, a failure, and a member disposed while its lists
// load. None may leave the made-up key in a log line, a failure's
// toString or a genre: each genre's id, name and toString is read, and
// each failure's toString.
//
// Explore's sources name no host and make no client of their own: no
// `http://` or `https://`, and no `Dio(`, in lib/features/explore/ or in
// plan 3F's files in lib/common/metadata/, the explore_*.dart pattern and the
// two grid kinds' sources, so a later task's file joins without an edit.
//
// It runs under test(), with a binding for the memory-pressure bus, its
// sockets held to the loopback, talker's history emptied before and after,
// and debugPrint silenced. The key is the stand-in's own, made up, never a
// real one: read from the stand-in, so that no file holds it, and never
// printed. Each text is compared with it by truth value, and a failure counts
// the texts that hold it.
import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:dio/dio.dart' show Headers;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncLoading, ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show AniListSectionGrid, AppDestination, TmdbConfig, TmdbListGrid;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage, PrefKeys;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/app/router/grid_links.dart' show gridLocation;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_genres.dart'
    show exploreGenresProvider;
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/application/explore_controller.dart'
    show exploreControllerProvider;

import '../../app/support/test_preferences.dart';
import '../../features/developer/support/fakes.dart' show FakeNavigator;
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Whether [load], a row's or a hero's, is still loading.
bool _loading(Object load) =>
    load is ExploreRowLoading || load is ExploreHeroLoading;

/// Whether [file] is one of plan 3F's in lib/common/metadata/: Explore's
/// own, `explore_*.dart` and their generated parts, and the two grid kinds'
/// sources.
bool _isExploreMetadata(File file) {
  final name = p.basename(file.path);
  return (name.startsWith('explore_') && name.endsWith('.dart')) ||
      name == 'tmdb_list_grid_source.dart' ||
      name == 'anilist_section_grid_source.dart';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TmdbStandIn tmdb;
  late AniListStandIn aniList;
  late RecordingClearanceHook hook;

  /// The stand-in's own key, made up, never a real one: read from the
  /// stand-in, and never printed.
  late String madeUpKey;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    _forgetKeys();
    addTearDown(_forgetKeys);
    tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    aniList = await AniListStandIn.start();
    addTearDown(aniList.close);
    madeUpKey = tmdb.key;
    hook = RecordingClearanceHook();
    TmdbConfig.setUserApiKey(madeUpKey);
  });

  test('no path TMDB mode takes leaves the made-up key in a log line, a '
      'failure, a state, a grid target or a preference', () async {
    final preferences = await testPreferences();
    final navigator = FakeNavigator();
    final container = metadataContainer(
      tmdb: tmdb,
      aniList: aniList,
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appNavigatorProvider.overrideWithValue(navigator),
        appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      ],
    );
    final states = <ExploreFeedState>[];
    container
      ..listen<ExploreFeedState>(
        exploreFeedProvider,
        (_, next) => states.add(next),
        weak: true,
      )
      // Explore shows: its controller listens to the feed.
      ..listen(exploreControllerProvider, (_, _) {});
    // At each state, the View all of every row of the mode it shows, opened
    // through the controller (3F-6's review, C2): the grids the navigator
    // notes. The controller has heard the state first, its listen being the
    // older; a grid of the other mode's kind would say it hadn't.
    final controller = container.read(exploreControllerProvider.notifier);
    var opened = 0;
    var stale = 0;
    container.listen<ExploreFeedState>(exploreFeedProvider, (_, next) {
      if (next is! ExploreFeedLive) return;
      final tmdbShown = next.mode == ExploreMode.tmdb;
      final rows = tmdbShown
          ? kExploreTmdbRows.length
          : kExploreAnimeRows.length;
      for (var row = 0; row < rows; row++) {
        unawaited(controller.openViewAll(row));
      }
      opened += rows;
      final grids = navigator.grids.skip(navigator.grids.length - rows);
      if (!grids.every(
        (grid) => tmdbShown ? grid is TmdbListGrid : grid is AniListSectionGrid,
      )) {
        stale++;
      }
    }, fireImmediately: true);
    final feed = container.read(exploreFeedProvider.notifier);
    ExploreModeFeed shown() => (states.last as ExploreFeedLive).tmdb;
    Future<void> settled() =>
        _until(() => !shown().rows.any(_loading) && !_loading(shown().hero));

    // The rows.
    for (var row = 0; row < kExploreTmdbRows.length; row++) {
      feed.want(ExploreMode.tmdb, row);
    }
    await settled();
    // The hero, with its five details.
    feed.wantHero(ExploreMode.tmdb);
    await settled();
    expect(shown().hero, isA<ExploreHeroShown>());
    // A pull, of a row on the page and the hero, and one that TMDB fails.
    feed.slotBuilt(ExploreMode.tmdb, 0);
    await feed.refresh();
    tmdb.failNext(404, times: 2);
    await feed.refresh();
    expect(shown().hero, isA<ExploreHeroShown>());
    // A filter.
    feed.applyFilters(
      ExploreMode.tmdb,
      const ExploreFilters(
        genre: ExploreGenre('101', 'Stand-in Action'),
        year: 2003,
        rating: 6,
      ),
    );
    for (var row = 0; row < 3; row++) {
      feed.want(ExploreMode.tmdb, row);
    }
    feed.wantHero(ExploreMode.tmdb);
    await settled();
    // A language: Kannada's, whose hero asks the day's trending too,
    // unfiltered.
    feed
      ..applyFilters(ExploreMode.tmdb, const ExploreFilters())
      ..setLanguage('kn-IN')
      ..want(ExploreMode.tmdb, 0)
      ..wantHero(ExploreMode.tmdb);
    await settled();
    expect(shown().hero, isA<ExploreHeroShown>());
    // A 401, then Retry, which reads the key again.
    tmdb.failNext(401);
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => shown().key == ExploreKeyState.refused);
    feed.retry(ExploreMode.tmdb);
    expect(shown().key, ExploreKeyState.usable);
    // A 403 that is no bot check.
    tmdb.failNext(403);
    feed.want(ExploreMode.tmdb, 3);
    await settled();
    expect(shown().rows[3], const ExploreRowFailed(FailureReason.offline));
    // A 429 that asks a longer wait than sky_net retries after.
    tmdb.failNext(429, headers: {'retry-after': '120'});
    feed.want(ExploreMode.tmdb, 5);
    await settled();
    expect(shown().rows[5], const ExploreRowFailed(FailureReason.other));
    // An outage: TMDB's 503, to the request and sky_net's two retries.
    tmdb.failNext(503, times: 3);
    feed.want(ExploreMode.tmdb, 6);
    await settled();
    expect(shown().rows[6], const ExploreRowFailed(FailureReason.offline));
    // A cancel: row 8's request, cut by a new generation as it starts.
    feed
      ..want(ExploreMode.tmdb, 7)
      ..applyFilters(ExploreMode.tmdb, const ExploreFilters(year: 2010));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(shown().rows[7], const ExploreRowIdle());

    // The genres the filters list (Task 3F-10; Ruling 3F-58), through
    // the app's own provider: TMDB's in the app's English, on this
    // container, and in its Hindi, on one of their own; Anime's 18; a
    // failure, both lists answered 404; and a member disposed while its
    // lists load, which cancels them. Each list or failure is kept, and
    // read below.
    Future<List<ExploreGenre>> genresOf(
      ProviderContainer from,
      ExploreMode mode,
    ) async {
      final listened = from.listen(exploreGenresProvider(mode), (_, _) {});
      try {
        return await from.read(exploreGenresProvider(mode).future);
      } finally {
        listened.close();
      }
    }

    ProviderContainer genresApp(Locale locale) => metadataContainer(
      tmdb: tmdb,
      aniList: aniList,
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appLocaleProvider.overrideWithBuild((ref, _) => locale),
      ],
    );
    final englishGenres = await genresOf(container, ExploreMode.tmdb);
    expect(englishGenres, isNotEmpty);
    final animeGenres = await genresOf(container, ExploreMode.anime);
    expect(animeGenres, kExploreAniListGenres);
    final hindiGenres = await genresOf(
      genresApp(const Locale('hi')),
      ExploreMode.tmdb,
    );
    expect(hindiGenres, isNotEmpty);
    // Asked in English, and in Hindi with English beside it.
    expect(
      {
        for (final request in tmdb.requests)
          if (request.path.startsWith('/3/genre/')) request.query['language'],
      },
      {'en-US', 'hi-IN'},
    );
    final genreFailures = <Object>[];
    final failing = genresApp(const Locale('en'));
    tmdb.failNext(404, times: 2);
    try {
      await genresOf(failing, ExploreMode.tmdb);
    } on Object catch (failure) {
      genreFailures.add(failure);
    }
    expect(genreFailures, hasLength(1));
    final leaving = genresApp(const Locale('kn'));
    final loading = leaving.listen(
      exploreGenresProvider(ExploreMode.tmdb),
      (_, _) {},
    );
    expect(loading.read(), isA<AsyncLoading<List<ExploreGenre>>>());
    loading.close();
    await leaving.pump();
    await Future<void>.delayed(const Duration(milliseconds: 150));

    // Anime mode's paths, over AniList's stand-in.
    feed.setMode(ExploreMode.anime);
    ExploreModeFeed anime() => (states.last as ExploreFeedLive).anime;
    Future<void> animeSettled() =>
        _until(() => !anime().rows.any(_loading) && !_loading(anime().hero));
    // The sections, and the hero with its five mappings.
    feed
      ..want(ExploreMode.anime, 0)
      ..want(ExploreMode.anime, 1)
      ..wantHero(ExploreMode.anime);
    await animeSettled();
    expect(anime().hero, isA<ExploreHeroShown>());
    // A filter, and the title language.
    feed
      ..applyFilters(
        ExploreMode.anime,
        const ExploreFilters(
          genre: ExploreGenre('Action', 'Action'),
          rating: 6,
        ),
      )
      ..setTitleLanguage(AniListTitleLanguage.romaji)
      ..want(ExploreMode.anime, 0);
    await animeSettled();
    expect(anime().rows[0], isA<ExploreRowShown>());
    // An outage: AniList's 503, to the request and sky_net's two retries.
    aniList.failNext(503, times: 3);
    feed.want(ExploreMode.anime, 2);
    await animeSettled();
    expect(anime().rows[2], const ExploreRowFailed(FailureReason.offline));
    // A cancel: row 4's request, cut by a new generation as it waits its
    // turn.
    feed
      ..want(ExploreMode.anime, 3)
      ..applyFilters(ExploreMode.anime, const ExploreFilters(year: 2010));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(anime().rows[3], const ExploreRowIdle());
    // A 429 that asks a longer wait than sky_net retries after: last, since
    // it holds AniList's queue.
    aniList.failNext(429, headers: {'retry-after': '120'});
    feed.want(ExploreMode.anime, 4);
    await animeSettled();
    expect(anime().rows[4], const ExploreRowFailed(FailureReason.other));

    // No line talker logged holds the key, or the name it is sent by.
    expectLogHoldsNone([madeUpKey, 'api_key']);

    var texts = 0;
    var holding = 0;
    void read(String text) {
      texts++;
      if (text.contains(madeUpKey)) holding++;
    }

    for (final state in states) {
      // A state, a failed row's reason among it.
      read(state.toString());
    }
    // The states give texts, as the stored preferences do below, so that a
    // read gone missing fails the case (3F-7's re-review; Ruling 3F-57).
    expect(texts, greaterThan(20), reason: 'the states were read');
    // The grid each row's View all opened, as the controller made it: TMDB's
    // with the filters and the Explore language, Anime's with AniList's
    // filters and the title language.
    expect(stale, 0, reason: 'each View all was of the mode its state showed');
    expect(navigator.grids, hasLength(opened));
    final tmdbGrids = navigator.grids.whereType<TmdbListGrid>();
    final animeGrids = navigator.grids.whereType<AniListSectionGrid>();
    expect(tmdbGrids.where((grid) => grid.genre == '101'), isNotEmpty);
    expect(tmdbGrids.where((grid) => grid.language == 'kn-IN'), isNotEmpty);
    expect(animeGrids.where((grid) => grid.genre == 'Action'), isNotEmpty);
    expect(
      animeGrids.where((grid) => grid.titleLanguage == 'romaji'),
      isNotEmpty,
    );
    for (final target in navigator.grids) {
      read(target.toString());
      read(gridLocation(AppDestination.explore, target));
      target.toQuery().values.forEach(read);
    }
    // Every request AniList's stand-in was sent: AniList takes no key.
    expect(aniList.requests, isNotEmpty);
    // Each part of them gives texts, so that a read gone missing fails the
    // case (3F-7's review, M3): AniList's plain accept header among them.
    final sent = {'path': 0, 'query': 0, 'header': 0, 'body': 0};
    var acceptRead = false;
    void readSent(String part, String text) {
      sent[part] = sent[part]! + 1;
      if (part == 'header' && text == Headers.jsonContentType) {
        acceptRead = true;
      }
      read(text);
    }

    for (final request in aniList.requests) {
      readSent('path', request.path);
      for (final value in request.query.values) {
        readSent('query', value);
      }
      for (final value in request.headers.values) {
        readSent('header', value);
      }
      readSent('body', request.body ?? '');
    }
    expect(
      sent.values,
      everyElement(greaterThan(0)),
      reason: 'each part AniList was sent gave texts: $sent',
    );
    expect(
      acceptRead,
      isTrue,
      reason: "AniList's accept header, ${Headers.jsonContentType}, was read",
    );
    // Every stored preference: the Explore language's, the mode's and the
    // title language's, which the paths above wrote.
    expect(preferences.peek(PrefKeys.exploreLanguage), 'kn-IN');
    final before = texts;
    for (final key in PrefKeys.all) {
      if (preferences.peekRaw(key.name) case final stored?) read('$stored');
    }
    expect(
      texts - before,
      greaterThanOrEqualTo(3),
      reason: 'the stored preferences were read',
    );
    // Each genre, by its id, its name and its toString, and each
    // failure's toString. Each source gives texts, so that a read gone
    // missing fails the case.
    final genreRead = {'en': 0, 'hi': 0, 'anime': 0, 'failure': 0};
    void readGenre(String source, String text) {
      genreRead[source] = genreRead[source]! + 1;
      read(text);
    }

    for (final (source, genres) in [
      ('en', englishGenres),
      ('hi', hindiGenres),
      ('anime', animeGenres),
    ]) {
      for (final genre in genres) {
        readGenre(source, genre.id);
        readGenre(source, genre.name);
        readGenre(source, '$genre');
      }
    }
    for (final failure in genreFailures) {
      readGenre('failure', '$failure');
    }
    expect(
      genreRead.values,
      everyElement(greaterThan(0)),
      reason: 'each source of genres gave texts: $genreRead',
    );
    expect(states.length, greaterThan(20), reason: 'every path gave states');
    expect(texts, greaterThan(200), reason: 'every text was read');
    expect(holding, 0, reason: 'a text held the made-up key');
  });

  test("Explore's sources name no host and make no Dio", () {
    final sources = [
      for (final entity in Directory(
        'lib/features/explore',
      ).listSync(recursive: true))
        if (entity is File && entity.path.endsWith('.dart')) entity,
      for (final entity in Directory('lib/common/metadata').listSync())
        if (entity is File && _isExploreMetadata(entity)) entity,
    ];
    // The pattern finds plan 3F's files as they stand.
    expect(
      [for (final file in sources) p.basename(file.path)],
      containsAll([
        'explore.dart',
        'explore_words.dart',
        'explore_items.dart',
        'explore_row_titles.dart',
        'explore_feed.dart',
        'explore_feed.g.dart',
        'tmdb_list_grid_source.dart',
        'anilist_section_grid_source.dart',
        'explore_genres.dart',
        'explore_genres.g.dart',
        'explore_filters.dart',
      ]),
    );
    for (final file in sources) {
      final text = file.readAsStringSync();
      expect(text.contains('http://'), isFalse, reason: file.path);
      expect(text.contains('https://'), isFalse, reason: file.path);
      expect(text.contains('Dio('), isFalse, reason: file.path);
    }
  });
}
