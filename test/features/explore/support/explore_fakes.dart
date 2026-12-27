// Plan 3F's fakes for Explore's controller and screen (Task 3F-8), which
// Explore's tests share:
// - FixedExploreFeed, the feed held at what a case gives, which notes each
//   call, its leave and its return (Ruling 3F-40);
// - exploreScreenOverrides, which puts Explore's screen in a state, on a
//   device a case gives;
// - made-up titles, rows, heroes and states for the fixed feed;
// - exploreClientOverrides, the app's own TMDB and AniList clients over a
//   scripted network (ExploreScript), so that the real feed runs with no
//   socket: TMDB's lists, details and genres, AniList's sections and
//   ani.zip's mappings answered from made-up titles with no art, in the
//   shapes plan 3A's client tests send, AniList's gaps zero, a hold or a
//   failure where a case asks for one, and the log of what was asked.
//
// Every title, id, host and address is made up, and so is the one TMDB key,
// which no case prints: a text that could hold it is compared with it by
// truth value alone.
import 'dart:async';
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Locale;

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart'
    show Dio, FusedTransformer, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_core/sky_core.dart' show DeviceFacts, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListEndpoints,
        AniListMedia,
        AniListSection,
        AniListTitleLanguage,
        BookmarkStore,
        TmdbClient,
        TmdbEndpoints,
        TmdbListItem,
        aniListSeasonOf;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/browsable_catalogs.dart'
    show BrowsableCatalogsWaiting;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';

import '../../developer/support/fakes.dart' show FakeNavigator;
import '../../home/support/home_screen_fakes.dart'
    show homePhoneFacts, tvLowFacts, tvMidFacts;

// -- The fixed feed -------------------------------------------------------------

/// Explore's feed held at what a test gives (Ruling 3F-40): [build] gives the
/// state it was made with, and [emit] another, as the feed's own changes do.
///
/// Each of the feed's methods is noted in [calls], and does nothing else:
/// `want <mode> <row>`, `wantHero <mode>`, `setMode <mode>`,
/// `applyFilters <mode> <filters>`, `setLanguage <code>`,
/// `setTitleLanguage <language>`, `retryRow <mode> <row>`, `retry <mode>`,
/// `retryHero <mode>`, `slotBuilt <mode> <row>`, `slotGone <mode> <row>` and
/// `refresh`, each mode and language by its name, the filters by their
/// `toString`. So are its leave and its return, `onCancel` and `onResume`:
/// the feed left with no active listener, as when Explore is left or
/// covered, and given one back.
final class FixedExploreFeed extends ExploreFeed {
  FixedExploreFeed(this._initial);

  final ExploreFeedState _initial;

  /// Each call, its leave and its return, in order.
  final calls = <String>[];

  @override
  ExploreFeedState build() {
    ref
      ..onCancel(() => calls.add('onCancel'))
      ..onResume(() => calls.add('onResume'));
    return _initial;
  }

  /// Gives [next], as the feed's own changes do.
  void emit(ExploreFeedState next) => state = next;

  @override
  void want(ExploreMode mode, int row) => calls.add('want ${mode.name} $row');

  @override
  void wantHero(ExploreMode mode) => calls.add('wantHero ${mode.name}');

  @override
  void setMode(ExploreMode mode) => calls.add('setMode ${mode.name}');

  @override
  void applyFilters(ExploreMode mode, ExploreFilters filters) =>
      calls.add('applyFilters ${mode.name} $filters');

  @override
  void setLanguage(String code) => calls.add('setLanguage $code');

  @override
  void setTitleLanguage(AniListTitleLanguage language) =>
      calls.add('setTitleLanguage ${language.name}');

  @override
  void retryRow(ExploreMode mode, int row) =>
      calls.add('retryRow ${mode.name} $row');

  @override
  void retry(ExploreMode mode) => calls.add('retry ${mode.name}');

  @override
  void retryHero(ExploreMode mode) => calls.add('retryHero ${mode.name}');

  @override
  void slotBuilt(ExploreMode mode, int row) =>
      calls.add('slotBuilt ${mode.name} $row');

  @override
  void slotGone(ExploreMode mode, int row) =>
      calls.add('slotGone ${mode.name} $row');

  @override
  Future<void> refresh() async => calls.add('refresh');
}

/// Explore's catalogs held at what a test gives: [build] gives the state it was
/// made with, and [emit] another. Each call is noted in [calls] by its name and
/// the row's id, and does nothing else; so are its leave and its return,
/// `onCancel` and `onResume`.
final class FixedExploreCatalogs extends ExploreCatalogs {
  FixedExploreCatalogs(this._initial);

  final ExploreCatalogsState _initial;

  final calls = <String>[];

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// What a refresh waits for: it is over at once while this is null.
  Completer<void>? refreshing;

  // ignore: riverpod_lint/avoid_public_notifier_properties
  /// The rows asked for so far, by id: each slot built asks.
  List<String> get asked => [
    for (final call in calls)
      if (call.startsWith('slotBuilt ')) call.substring('slotBuilt '.length),
  ];

  @override
  ExploreCatalogsState build() {
    ref
      ..onCancel(() => calls.add('onCancel'))
      ..onResume(() => calls.add('onResume'));
    return _initial;
  }

  void emit(ExploreCatalogsState next) => state = next;

  @override
  void slotBuilt(String id) => calls.add('slotBuilt $id');

  @override
  void slotGone(String id) => calls.add('slotGone $id');

  @override
  void wantHero() => calls.add('wantHero');

  @override
  void retryRow(String id) => calls.add('retryRow $id');

  @override
  void retry() => calls.add('retry');

  @override
  Future<void> refresh() {
    calls.add('refresh');
    return refreshing?.future ?? Future.value();
  }
}

/// The overrides that put Explore's screen in a state:
/// - the feed at [state] ([FixedExploreFeed]): [exploreLive]'s unless a case
///   gives another, TMDB mode in en-US with every row and hero idle;
/// - a [FakeNavigator], [navigator] when a case gives one, which notes each
///   title and grid it is asked to open;
/// - the device's facts, [facts], as start-up reads them before the first
///   frame: [explorePhoneFacts] unless a case gives others;
/// - the app's language, [locale], which a row's View all names its grid in;
/// - the bookmarks, [bookmarks], when a case gives a store.
List<Override> exploreScreenOverrides({
  ExploreFeedState? state,
  ExploreCatalogsState catalogs = const ExploreCatalogsState(
    catalogs: BrowsableCatalogsWaiting(),
  ),
  DeviceFacts facts = explorePhoneFacts,
  FakeNavigator? navigator,
  Locale locale = const Locale('en'),
  BookmarkStore? bookmarks,
}) => [
  exploreFeedProvider.overrideWith(
    () => FixedExploreFeed(state ?? exploreLive()),
  ),
  exploreCatalogsProvider.overrideWith(() => FixedExploreCatalogs(catalogs)),
  appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
  deviceFactsProvider.overrideWithValue(facts),
  appLocaleProvider.overrideWithBuild((ref, _) => locale),
  if (bookmarks != null) bookmarkStoreProvider.overrideWithValue(bookmarks),
];

// Explore's device presets are Home's, which Search's cases take too, so
// that one edit reaches every feature's cases (3F-8's review, M4).

/// A phone of 4 GB, of the middle RAM class: the device
/// [exploreScreenOverrides] gives Explore unless a case gives another.
const explorePhoneFacts = homePhoneFacts;

/// TV-low: a TV stick of 1 GB, a TV of the low RAM class, where Explore
/// builds no row beyond its view (lever 1) and its hero decodes its
/// backdrops at ¾ (lever 2).
const exploreTvLowFacts = tvLowFacts;

/// A TV of 4 GB, of the middle class: a TV that is not TV-low.
const exploreTvMidFacts = tvMidFacts;

// -- Made-up titles, rows, heroes and states ----------------------------------

/// The made-up film [id] a TMDB list gives: no art, released in 2024, rated
/// 7.5.
TmdbListItem exploreFilm(int id) => TmdbListItem(
  kind: TmdbKind.movie,
  id: id,
  title: 'Made-up film $id',
  releaseDate: DateTime.utc(2024, 5, 1),
  voteAverage: 7.5,
  originalLanguage: 'en',
);

/// The made-up series [id] a TMDB list gives: no art, first aired in 2023,
/// rated 8.
TmdbListItem exploreSeries(int id) => TmdbListItem(
  kind: TmdbKind.tv,
  id: id,
  title: 'Made-up series $id',
  releaseDate: DateTime.utc(2023, 1, 2),
  voteAverage: 8,
  originalLanguage: 'en',
);

/// The made-up anime [id] an AniList section gives, a film when [movie]: a
/// title in each language, no art, of 2024, scored 80, with four genres.
AniListMedia exploreAnime(int id, {bool movie = false}) => AniListMedia(
  id: id,
  titleEnglish: 'Made-up anime $id',
  titleRomaji: 'Meido appu $id',
  titleNative: 'Tsukurimono $id',
  format: movie ? 'MOVIE' : 'TV',
  status: 'FINISHED',
  seasonYear: 2024,
  startYear: 2024,
  averageScore: 80,
  genres: const ['Action', 'Drama', 'Comedy', 'Fantasy'],
);

/// A TMDB row shown with [count] made-up films, ids from [from].
ExploreRowShown exploreTmdbRow(int count, {int from = 1}) => ExploreRowShown(
  List.unmodifiable([
    for (var n = 0; n < count; n++) ExploreTmdbItem(exploreFilm(from + n)),
  ]),
);

/// An Anime row shown with [count] made-up anime, ids from [from].
ExploreRowShown exploreAnimeRow(int count, {int from = 1}) => ExploreRowShown(
  List.unmodifiable([
    for (var n = 0; n < count; n++) ExploreAniListItem(exploreAnime(from + n)),
  ]),
);

/// TMDB's hero shown with [count] made-up films, ids from [from], each with
/// no logo and two genres.
ExploreHeroShown exploreTmdbHero(int count, {int from = 1}) => ExploreHeroShown(
  List.unmodifiable([
    for (var n = 0; n < count; n++)
      ExploreTmdbSlide(
        item: exploreFilm(from + n),
        genres: const ['Made-up drama', 'Made-up comedy'],
      ),
  ]),
);

/// Anime's hero shown with [count] made-up anime, ids from [from], each with
/// no logo and no fanart.
ExploreHeroShown exploreAnimeHero(int count, {int from = 1}) =>
    ExploreHeroShown(
      List.unmodifiable([
        for (var n = 0; n < count; n++)
          ExploreAniListSlide(media: exploreAnime(from + n)),
      ]),
    );

/// [mode]'s feed: [filters], [generation], [key] and [hero], and each row
/// [every], idle unless a case gives another, but the rows [rows] gives by
/// their index.
ExploreModeFeed exploreModeFeed(
  ExploreMode mode, {
  ExploreFilters filters = const ExploreFilters(),
  int generation = 1,
  ExploreKeyState key = ExploreKeyState.usable,
  ExploreHeroLoad hero = const ExploreHeroIdle(),
  ExploreRowLoad every = const ExploreRowIdle(),
  Map<int, ExploreRowLoad> rows = const {},
}) => ExploreModeFeed(
  filters: filters,
  generation: generation,
  key: key,
  hero: hero,
  rows: List.unmodifiable([
    for (var row = 0; row < exploreRowCountOf(mode); row++) rows[row] ?? every,
  ]),
);

/// The modes whose rows and hero the feed holds: Stremio's are the add-ons'
/// catalogs.
const kExploreFeedModes = [ExploreMode.tmdb, ExploreMode.anime];

/// How many rows the feed has for [mode]: TMDB's eight, Anime's six, and none
/// of Stremio's.
int exploreRowCountOf(ExploreMode mode) => switch (mode) {
  ExploreMode.tmdb => kExploreTmdbRows.length,
  ExploreMode.anime => kExploreAnimeRows.length,
  ExploreMode.stremio => 0,
};

/// Explore's feed, live: [mode], [language] and [titleLanguage], and each
/// mode's feed, [tmdb] and [anime], each with every row and its hero idle,
/// at generations 1 and 2, unless a case gives them.
ExploreFeedLive exploreLive({
  ExploreMode mode = ExploreMode.tmdb,
  String language = kExploreDefaultLanguage,
  AniListTitleLanguage titleLanguage = AniListTitleLanguage.english,
  ExploreModeFeed? tmdb,
  ExploreModeFeed? anime,
}) => ExploreFeedLive(
  mode: mode,
  language: language,
  titleLanguage: titleLanguage,
  tmdb: tmdb ?? exploreModeFeed(ExploreMode.tmdb),
  anime: anime ?? exploreModeFeed(ExploreMode.anime, generation: 2),
);

// -- The real clients over a scripted network --------------------------------

/// The person's TMDB key in [exploreClientOverrides]: made up, never a real
/// key, and never printed. A case compares a text with it by truth value.
const exploreMadeUpTmdbKey = 'made-up-explore-tmdb-key';

/// The made-up services a scripted request is of.
enum ExploreService {
  /// TMDB's API.
  tmdb,

  /// AniList's GraphQL.
  aniList,

  /// ani.zip's mappings.
  aniZip,
}

/// One request the clients sent ([ExploreScript.asked]).
///
/// Its [toString] names its service, its path and its query, which holds no
/// key: TMDB's is read without it.
@immutable
final class ExploreAsk {
  const ExploreAsk(this.service, this.path, this.query, {this.section});

  /// The service it was sent to.
  final ExploreService service;

  /// TMDB's path under its API, as `/discover/movie`; AniList's operation,
  /// as `Section`; ani.zip's path, `/mappings`.
  final String path;

  /// TMDB's query without the key, AniList's variables, each as text and a
  /// list's items joined by `,`, or ani.zip's query.
  final Map<String, String> query;

  /// The section an AniList `Section` is of, read from its own variables;
  /// none for any other request.
  final AniListSection? section;

  @override
  String toString() {
    final section = this.section;
    return 'ExploreAsk(${service.name} $path'
        '${section == null ? '' : ' ${section.name}'} $query)';
  }
}

/// What the made-up services answer the clients of
/// [exploreClientOverrides], and the log of what they were asked.
///
/// - **TMDB:** a list's page holds [titles] films or series, the day's
///   trending of both, each kind told by its `media_type`; a title's
///   details give four genres and no logo; a kind's genres give three. Each
///   list's ids are its own: 1000 and on for the day's trending, and a
///   thousand more for each list after, by its path and its `sort_by`.
///   Anything else is TMDB's 404.
/// - **AniList:** a section's page holds [titles] anime, each with a title
///   in each language and four genres, its ids 100000 and on, a thousand
///   more for each section in [AniListSection]'s order; a search gives none,
///   and a title's details are not found.
/// - **ani.zip:** a mapping with no ids and no art.
///
/// No title has art. A request [hold] picks waits until [release], or until
/// it is cancelled, which [cancels] counts; one [fail] picks is answered
/// with a 503, an outage. Nothing is logged.
final class ExploreScript {
  ExploreScript({this.tmdbKey = true, this.titles = 8, this.hold, this.fail});

  /// Whether the person has a TMDB key: the made-up one,
  /// [exploreMadeUpTmdbKey], or none. Read at each call.
  bool tmdbKey;

  /// How many titles a list or a section gives.
  final int titles;

  /// Which requests wait until [release]: none while null. A case sets it
  /// before the asks it holds.
  bool Function(ExploreAsk ask)? hold;

  /// Which requests are answered with a 503, an outage: none while null.
  /// Read at each request, so a case may change it mid-case: an outage that
  /// ends before a Retry.
  bool Function(ExploreAsk ask)? fail;

  /// Which of TMDB's lists come back with no title: none while null. Read at
  /// each request, so a case may let the titles come at a later one.
  bool Function(ExploreAsk ask)? empty;

  /// Every request the clients sent, in order.
  List<ExploreAsk> get asked => List.unmodifiable(_asked);

  /// How many requests wait for [release] now.
  int get held => _held.length;

  /// How many held requests were cancelled before their release.
  int get cancels => _adapter.cancels;

  /// Lets every request that waits go, each with the answer it would have
  /// had. A cancelled one stays cancelled.
  void release() {
    final held = [..._held];
    _held.clear();
    for (final (gate, answer) in held) {
      gate.complete(answer);
    }
  }

  final _asked = <ExploreAsk>[];
  final _held = <(Completer<ScriptedAnswer>, ScriptedAnswer)>[];
  late final _ExploreAdapter _adapter = _ExploreAdapter(this);

  /// The one client both of the app's clients send through: a plain one,
  /// decoding JSON on this isolate, over the scripted adapter.
  late final Dio _dio = Dio()
    ..transformer = FusedTransformer()
    ..httpClientAdapter = _adapter;

  /// The answer to [ask].
  ScriptedAnswer _answerOf(ExploreAsk ask) {
    if (fail?.call(ask) ?? false) {
      return ScriptedAnswer.json(_failureBody, status: 503);
    }
    return switch (ask.service) {
      ExploreService.tmdb => _tmdbAnswerOf(ask),
      ExploreService.aniList => _aniListAnswerOf(ask),
      ExploreService.aniZip => ScriptedAnswer.json({
        'mappings': {'anilist_id': int.tryParse(ask.query['anilist_id'] ?? '')},
        'images': const <Object?>[],
      }),
    };
  }

  ScriptedAnswer _tmdbAnswerOf(ExploreAsk ask) {
    final path = ask.path;
    if (_tmdbDetails.firstMatch(path) case final match?) {
      final film = match.group(1) == 'movie';
      final id = int.parse(match.group(2)!);
      return ScriptedAnswer.json({
        ..._tmdbTitle(id, film: film),
        'genres': [
          for (final (n, name) in _tmdbGenres.indexed)
            {'id': 9001 + n, 'name': name},
        ],
        'external_ids': {'imdb_id': null},
        'images': {'logos': const <Object?>[]},
        if (!film) 'seasons': const <Object?>[],
      });
    }
    if (_tmdbGenreList.hasMatch(path)) {
      return ScriptedAnswer.json({
        'genres': [
          {'id': 28, 'name': 'Made-up Action'},
          {'id': 35, 'name': 'Made-up Comedy'},
          {'id': 18, 'name': 'Made-up Drama'},
        ],
      });
    }
    final sortBy = ask.query['sort_by'];
    final label = sortBy == null ? path : '$path $sortBy';
    final at = _tmdbLists.indexOf(label);
    if (at < 0) return ScriptedAnswer.json(_failureBody, status: 404);
    final base = (at + 1) * 1000;
    final both = path == '/trending/all/day';
    final film =
        path.startsWith('/discover/movie') || path.startsWith('/movie/');
    final count = empty?.call(ask) ?? false ? 0 : titles;
    return ScriptedAnswer.json({
      'page': 1,
      'results': [
        for (var n = 0; n < count; n++)
          if (both)
            {
              ..._tmdbTitle(base + n, film: n.isEven),
              'media_type': n.isEven ? 'movie' : 'tv',
            }
          else
            _tmdbTitle(base + n, film: film),
      ],
      'total_pages': 1,
      'total_results': count,
    });
  }

  ScriptedAnswer _aniListAnswerOf(ExploreAsk ask) {
    final section = ask.section;
    switch (ask.path) {
      case 'Section' when section != null:
        final base = 100000 + section.index * 1000;
        return ScriptedAnswer.json(
          _aniListPage([
            for (var n = 0; n < titles; n++)
              _aniListTitle(base + n, section: section),
          ]),
        );
      case 'Search':
        return ScriptedAnswer.json(_aniListPage(const []));
      default:
        return ScriptedAnswer.json({
          'data': {'Media': null},
        });
    }
  }
}

/// The app's TMDB and AniList clients for a widget test: the real ones, both
/// final, so no fake client can stand in, on one plain client whose adapter
/// is sky_test's [ScriptedAdapter], playing [script]'s answers. They reach
/// no socket, at made-up hosts.
///
/// TMDB's key is [script]'s ([ExploreScript.tmdbKey]). AniList's two queues
/// keep no gap, so a case waits on nothing but its answers. Neither client
/// logs.
List<Override> exploreClientOverrides(ExploreScript script) => [
  tmdbClientProvider.overrideWith(
    (ref) => TmdbClient(
      dio: () => script._dio,
      apiKey: () => script.tmdbKey ? exploreMadeUpTmdbKey : '',
      endpoints: const TmdbEndpoints(api: _tmdbApi, images: _tmdbImages),
    ),
  ),
  aniListClientProvider.overrideWith(
    (ref) => AniListClient(
      dio: () => script._dio,
      endpoints: const AniListEndpoints(graphQl: _aniListApi, aniZip: _aniZip),
      minGap: Duration.zero,
      aniZipGap: Duration.zero,
    ),
  ),
];

/// The adapter of [ExploreScript]: it notes each request as asked, queues
/// the script's answer for it, held when the script holds it, and plays it.
final class _ExploreAdapter extends ScriptedAdapter {
  _ExploreAdapter(this._script);

  final ExploreScript _script;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final ask = _askOf(options);
    _script._asked.add(ask);
    final answer = _script._answerOf(ask);
    if (_script.hold?.call(ask) ?? false) {
      final gate = Completer<ScriptedAnswer>();
      _script._held.add((gate, answer));
      enqueue(ScriptedAnswer.hold(gate));
    } else {
      enqueue(answer);
    }
    // The queue's one answer is this request's: the scripted adapter takes
    // it before anything is awaited.
    return super.fetch(options, requestStream, cancelFuture);
  }
}

/// [options] as the request it is: TMDB's path and its query without the
/// key, AniList's operation and variables, or ani.zip's path and query.
ExploreAsk _askOf(RequestOptions options) {
  final uri = options.uri;
  final address = '$uri';
  if (address.startsWith(_tmdbApi)) {
    return ExploreAsk(
      ExploreService.tmdb,
      uri.path.substring(Uri.parse(_tmdbApi).path.length),
      Map.unmodifiable(Map.of(uri.queryParameters)..remove(_tmdbKeyParameter)),
    );
  }
  if (address.startsWith(_aniZip)) {
    return ExploreAsk(
      ExploreService.aniZip,
      uri.path,
      Map.unmodifiable(uri.queryParameters),
    );
  }
  final body = options.data;
  final query = body is Map ? body['query'] : null;
  final variables = body is Map ? body['variables'] : null;
  final operation =
      _operation.firstMatch(query is String ? query : '')?.group(1) ?? '';
  final given = <String, String>{
    if (variables is Map)
      for (final MapEntry(:key, :value) in variables.entries)
        '$key': value is List ? value.join(',') : '$value',
  };
  return ExploreAsk(
    ExploreService.aniList,
    operation,
    Map.unmodifiable(given),
    section: operation == 'Section' ? _sectionOf(given) : null,
  );
}

/// The section a `Section` request's [variables] are of, by its own
/// variables (sky_data's table): the season of a season section tells this
/// quarter's from the last, by the clock the client reads (`clock.now()`).
AniListSection? _sectionOf(Map<String, String> variables) {
  if (variables['format'] == 'MOVIE') return AniListSection.movies;
  return switch (variables['sort']) {
    'TRENDING_DESC' => AniListSection.trending,
    'START_DATE_DESC' => AniListSection.airedRecently,
    'POPULARITY_DESC' => AniListSection.comingSoon,
    'SCORE_DESC' =>
      variables['season'] == aniListSeasonOf(clock.now()).$1.graphQl
          ? AniListSection.topSeason
          : AniListSection.bestLastSeason,
    _ => null,
  };
}

/// The made-up hosts: no request leaves the adapter.
const _tmdbApi = 'https://api.tmdb.explore.test/3';
const _tmdbImages = 'https://image.tmdb.explore.test/t/p';
const _aniListApi = 'https://graphql.anilist.explore.test';
const _aniZip = 'https://api.anizip.explore.test';

/// The name TMDB's key is sent by, which [ExploreAsk] leaves out.
const _tmdbKeyParameter = 'api_key';

/// A title's details: `/<kind>/<id>`.
final _tmdbDetails = RegExp(r'^/(movie|tv)/(\d+)$');

/// A kind's genres: `/genre/<kind>/list`.
final _tmdbGenreList = RegExp(r'^/genre/(movie|tv)/list$');

/// An AniList operation's name, from its query's text.
final _operation = RegExp(r'^query (\w+)');

/// TMDB's lists by their path and their `sort_by`, as sky_data asks them:
/// each list's ids start a thousand after the one before it.
const _tmdbLists = [
  '/trending/all/day',
  '/trending/tv/week',
  '/movie/now_playing',
  '/tv/on_the_air',
  '/tv/airing_today',
  '/discover/movie popularity.desc',
  '/discover/tv popularity.desc',
  '/discover/movie release_date.desc',
  '/discover/movie vote_average.desc',
  '/discover/tv vote_average.desc',
  '/discover/tv first_air_date.desc',
];

/// The genres a TMDB title's details give: the hero takes three.
const _tmdbGenres = [
  'Made-up drama',
  'Made-up comedy',
  'Made-up action',
  'Made-up crime',
];

/// The body of a made-up failure, as TMDB words one.
const _failureBody = {
  'status_code': 34,
  'status_message': 'A made-up failure.',
  'success': false,
};

/// The made-up TMDB title [id], a film when [film], else a series, as a list
/// gives one, with no art.
Map<String, Object?> _tmdbTitle(int id, {required bool film}) => film
    ? {
        'id': id,
        'title': 'Made-up film $id',
        'original_language': 'en',
        'overview': 'Film $id is made up.',
        'release_date': '2024-05-01',
        'vote_average': 7.5,
      }
    : {
        'id': id,
        'name': 'Made-up series $id',
        'original_language': 'en',
        'overview': 'Series $id is made up.',
        'first_air_date': '2023-01-02',
        'vote_average': 8.0,
      };

/// The made-up anime [id] of [section], as AniList gives one, with no art:
/// a film in the films' section, a title not yet released in the one coming
/// soon.
Map<String, Object?> _aniListTitle(int id, {required AniListSection section}) =>
    {
      'id': id,
      'title': {
        'english': 'Made-up anime $id',
        'romaji': 'Meido appu $id',
        'native': 'Tsukurimono $id',
      },
      'format': section == AniListSection.movies ? 'MOVIE' : 'TV',
      'status': section == AniListSection.comingSoon
          ? 'NOT_YET_RELEASED'
          : 'FINISHED',
      'seasonYear': 2024,
      'startDate': {'year': 2024},
      'averageScore': 80,
      'genres': const ['Action', 'Drama', 'Comedy', 'Fantasy'],
    };

/// A page of [media] as AniList answers one.
Map<String, Object?> _aniListPage(List<Object?> media) => {
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': false},
      'media': media,
    },
  },
};
