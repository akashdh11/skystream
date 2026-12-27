// Explore's perf steps (integration_test/perf/support/explore_steps.dart;
// plan 3F, Task 3F-15; Ruling 3F-26) and the AniList override
// (support/anilist_override.dart), on the host: what a device run shows only
// by failing there, or by asking the real AniList.
// - serve starts TMDB's stand-in with a made-up key, a poster server of the
//   art, and AniList's stand-in, its art on that server and its titles linked
//   to TMDB's stand-in's by tmdbIdOf; close stops all three.
// - Its overrides put the app's own clients on them: TMDB's client over
//   skyDioProvider's client with the stand-in's key, its art on the poster
//   server, and AniList's endpoints, on which the app's own AniList client
//   is built, with its gate, gap and memos.
// - reset writes Explore's three preferences back to a fresh install's, and
//   never throws.
// - requests counts both stand-ins' requests, and requestsOf each one's.
// - No address it gives leaves the loopback.
// - landRows asks each of a mode's rows once and returns once every row
//   shows (Ruling 3F-33, I4), over the real feed on the app's own clients,
//   which exploreClientOverrides puts on a made-up network.
// - focusOn puts focus on a stop of Explore's once it is mounted, as code
//   outside the focus engine asks, and fails naming a stop that never is
//   (Ruling 3F-24); on a TV, once first focus has landed.
//
// The servers are real, on the loopback; the clients are the app's own, as
// metadataContainer builds them. The TMDB stand-in's key is made up, and
// compared only as a truth value: no check prints it.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfArtworkScope, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show AniListSection, PrefKeys, Preferences, TmdbNotFound;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, FormFactorPreset, focusedStopId, stopNode;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, aniListEndpointsProvider, tmdbClientProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/presentation/explore_rows.dart'
    show ExploreRowSlot;
import 'package:skystream/features/explore/presentation/explore_screen.dart';

import '../../integration_test/perf/support/anilist_override.dart';
import '../../integration_test/perf/support/explore_steps.dart';
import '../app/support/test_preferences.dart';
import '../features/developer/support/fakes.dart' show FakeNavigator;
import '../features/explore/support/explore_fakes.dart';
import '../support/app_golden.dart' show pumpAppScreen;
import '../support/loopback_only.dart';
import '../support/metadata_container.dart';
import '../support/recording_clearance_hook.dart';
import '../support/silent_cache_manager.dart';

/// A JSON object.
typedef _Json = Map<String, Object?>;

/// Steps served for a case, their servers stopped when it ends.
Future<ExploreSteps> _served() async {
  final steps = await ExploreSteps.serve();
  addTearDown(steps.close);
  return steps;
}

/// The app's providers over [steps]' overrides, then [more]:
/// metadataContainer's, disposed when the case ends.
ProviderContainer _containerOf(
  ExploreSteps steps, {
  List<Override> more = const [],
}) => metadataContainer(
  hook: RecordingClearanceHook(),
  overrides: [...steps.overrides, ...more],
);

/// What a GET of [url] answers: its status, its media type and its body.
Future<({int status, String? type, List<int> body})> _fetch(Uri url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(url)).close();
    final body = await response.fold(<int>[], (all, part) => all..addAll(part));
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
      body: body,
    );
  } finally {
    client.close(force: true);
  }
}

/// The status and the media type of a GET of [url].
Future<({int status, String? type})> _get(Uri url) async {
  final answer = await _fetch(url);
  return (status: answer.status, type: answer.type);
}

/// The JSON object a GET of [url] answers.
Future<_Json> _getJson(Uri url) async {
  final answer = await _fetch(url);
  expect(answer.status, HttpStatus.ok, reason: '$url');
  return jsonDecode(utf8.decode(answer.body)) as _Json;
}

/// The JSON object a POST of [body] to [url] answers.
Future<_Json> _post(Uri url, _Json body) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(url)
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    expect(response.statusCode, HttpStatus.ok, reason: '$url');
    return jsonDecode(text) as _Json;
  } finally {
    client.close(force: true);
  }
}

/// Title [id] as AniList's stand-in's `Details` gives it, asked of the
/// stand-in itself, past the app's gate. It reads only the operation's name.
Future<_Json> _detailsOf(AniListStandIn aniList, int id) async {
  final answer = await _post(aniList.graphQl, {
    'query': r'query Details($id: Int) { Media(id: $id) { id } }',
    'variables': {'id': id},
  });
  return (answer['data']! as _Json)['Media']! as _Json;
}

/// ani.zip's mapping of title [id] on AniList's stand-in, asked of it itself.
Future<_Json> _mappingOf(AniListStandIn aniList, int id) => _getJson(
  aniList.aniZip.replace(
    path: '/mappings',
    queryParameters: {'anilist_id': '$id'},
  ),
);

/// The five art addresses AniList's stand-in gives title [id]: its cover's
/// two sizes and its banner, then ani.zip's fanart and clear logo.
Future<List<Uri>> _aniListArtOf(AniListStandIn aniList, int id) async {
  final media = await _detailsOf(aniList, id);
  final cover = media['coverImage']! as _Json;
  final images = (await _mappingOf(aniList, id))['images']! as List<Object?>;
  return [
    Uri.parse(cover['extraLarge']! as String),
    Uri.parse(cover['large']! as String),
    Uri.parse(media['bannerImage']! as String),
    for (final image in images.cast<_Json>())
      Uri.parse(image['url']! as String),
  ];
}

/// Whether a server takes a connection at [at]'s host and port now.
Future<bool> _takesConnections(Uri at) async {
  try {
    final socket = await Socket.connect(
      at.host,
      at.port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } on SocketException {
    return false;
  }
}

/// What [body] prints, line by line.
Future<List<String>> _printedBy(Future<void> Function() body) async {
  final lines = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    ),
  );
  return lines;
}

/// Explore's three preferences, in the order reset writes them.
const _explorePreferences = [
  PrefKeys.exploreMode,
  PrefKeys.exploreLanguage,
  PrefKeys.exploreAnimeTitleLanguage,
];

/// Pumps Explore's screen on a phone over the real feed, on the app's own
/// clients over [script]'s made-up network and preferences in memory, in
/// English, and lets what it asks land, as `explore_screen_test.dart`'s
/// `_pumpReal` does.
Future<void> _pumpExplore(
  WidgetTester tester,
  ExploreScript script, {
  bool tv = false,
}) async {
  final preferences = await testPreferences();
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const ExploreScreen(),
    ),
    preset: tv ? FormFactorPreset.tv : FormFactorPreset.phonePortrait,
    overrides: [
      ...exploreClientOverrides(script),
      preferencesProvider.overrideWithValue(preferences),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      deviceFactsProvider.overrideWithValue(
        tv ? exploreTvLowFacts : explorePhoneFacts,
      ),
    ],
  );
  await _settle(tester);
}

/// Lets what is in flight land: the microtasks, the zero-time timers the
/// clients start their requests on, and the frames they ask for.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 10; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// The rows whose slots the page has built, in view or in its cache.
List<int> _builtRows(WidgetTester tester) => [
  for (final slot in tester.widgetList<ExploreRowSlot>(
    find.byType(ExploreRowSlot, skipOffstage: false),
  ))
    slot.index,
];

/// The page's scroll position: the scrollable of Explore's one scroll view.
ScrollPosition _page(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// [mode]'s rows as the feed of [container] holds them.
List<ExploreRowLoad> _rowsOf(ProviderContainer container, ExploreMode mode) =>
    (container.read(exploreFeedProvider) as ExploreFeedLive).feedOf(mode).rows;

/// What [mode]'s rows asked, of [asks]: a TMDB list by its path and its sort,
/// the hero's day's trending and its titles' details aside, or an AniList
/// section by its name.
List<String> _rowAsksOf(Iterable<ExploreAsk> asks, ExploreMode mode) => [
  for (final ask in asks)
    switch (mode) {
      ExploreMode.tmdb
          when ask.service == ExploreService.tmdb &&
              ask.path != '/trending/all/day' &&
              !RegExp(r'^/(movie|tv)/\d+$').hasMatch(ask.path) &&
              !ask.path.startsWith('/genre/') =>
        '${ask.path} ${ask.query['sort_by'] ?? ''}'.trim(),
      ExploreMode.anime
          when ask.service == ExploreService.aniList && ask.section != null =>
        ask.section!.name,
      _ => null,
    },
].nonNulls.toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('over its servers', () {
    setUp(() {
      // A failure the clients log goes to talker, which prints through
      // debugPrint: kept out of the test's output.
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      holdSocketsToLoopback();
    });

    test('serve starts the three servers on the loopback, and close stops '
        'them', () async {
      final steps = await ExploreSteps.serve();
      var stopped = false;
      addTearDown(() async {
        if (!stopped) await steps.close();
      });
      final tmdb = steps.debugTmdb;
      final aniList = steps.debugAniList;
      // The poster server: where AniList's stand-in puts its art.
      final art = (await _aniListArtOf(aniList, 1)).first.replace(path: '');
      final servers = [
        ("TMDB's stand-in", tmdb.api),
        ("AniList's stand-in", aniList.graphQl),
        ('the poster server', art),
      ];
      for (final (name, at) in servers) {
        expect((at.scheme, at.host), ('http', '127.0.0.1'), reason: name);
        expect(await _takesConnections(at), isTrue, reason: '$name is up');
      }
      expect(
        {for (final (_, at) in servers) at.port},
        hasLength(3),
        reason: 'three servers',
      );
      // TMDB's stand-in holds films 1 to 60 and series 1001 to 1030.
      final client = _containerOf(steps).read(tmdbClientProvider);
      expect(
        (await client.details(TmdbKind.movie, 60)).title,
        'Stand-in Film 60',
      );
      await expectLater(
        client.details(TmdbKind.movie, 61),
        throwsA(isA<TmdbNotFound>()),
      );
      expect(
        (await client.details(TmdbKind.tv, 1030)).title,
        'Stand-in Series 1030',
      );
      await expectLater(
        client.details(TmdbKind.tv, 1031),
        throwsA(isA<TmdbNotFound>()),
      );
      // AniList's stand-in holds 120 titles: the third page of 50 holds 20,
      // and is the last.
      final page =
          ((await _post(aniList.graphQl, {
                    'query': r'query Section($page: Int) { Page(page: $page) { id } }',
                    'variables': {'page': 3, 'perPage': 50},
                  }))['data']!
                  as _Json)['Page']!
              as _Json;
      expect(page['media'], hasLength(20));
      expect((page['pageInfo']! as _Json)['hasNextPage'], isFalse);
      // The poster server draws 105 posters and writes 8 backdrops: title
      // 106's cover is title 1's, and title 9's banner is title 1's, each
      // unlike title 2's.
      Future<List<int>> bodyOf(int id, int at) async =>
          (await _fetch((await _aniListArtOf(aniList, id))[at])).body;
      expect(await bodyOf(106, 0), await bodyOf(1, 0), reason: 'cover 106');
      expect(await bodyOf(2, 0), isNot(await bodyOf(1, 0)), reason: 'cover 2');
      expect(await bodyOf(9, 2), await bodyOf(1, 2), reason: 'banner 9');
      expect(await bodyOf(2, 2), isNot(await bodyOf(1, 2)), reason: 'banner 2');

      // close stops all three, and a second close stops nothing more, and
      // throws nothing.
      await steps.close();
      stopped = true;
      for (final (name, at) in servers) {
        expect(await _takesConnections(at), isFalse, reason: '$name stopped');
      }
      await steps.close();
    });

    test("its overrides build the app's own TMDB and AniList clients on the "
        "stand-ins: a row's list and a section's page answer", () async {
      final steps = await _served();
      // Two overrides: TMDB's client, and AniList's endpoints, on which the
      // app's own provider builds AniList's client (Ruling 3F-26). Neither is
      // a provider bootstrap()'s root overrides.
      expect(
        {for (final override in steps.overrides) override.origin},
        {tmdbClientProvider, aniListEndpointsProvider},
      );
      expect(steps.overrides, hasLength(2));
      final hook = RecordingClearanceHook();
      final container = metadataContainer(
        hook: hook,
        overrides: steps.overrides,
      );
      // A row's list: TMDB mode's first row, of the stand-in's titles,
      // through skyDioProvider's client, whose clearance notes each request.
      final sent = hook.extras.length;
      final row = await container
          .read(tmdbClientProvider)
          .list(kExploreTmdbRows.first);
      expect(
        hook.extras.length,
        sent + 1,
        reason: "on skyDioProvider's client",
      );
      expect(row.items, hasLength(kExploreRowItems));
      expect(
        [for (final item in row.items) item.title.startsWith('Stand-in')],
        everyElement(isTrue),
        reason: "the stand-in's titles alone",
      );
      // Its art on the poster server's TMDB route, which serves it: a card's
      // poster, and the backdrop a hero shows.
      final poster = Uri.parse(row.items.first.posterUrl!);
      final backdrop = Uri.parse(row.items.first.backdropUrl!);
      for (final address in [poster, backdrop]) {
        expect(await _get(address), (
          status: HttpStatus.ok,
          type: 'image/png',
        ), reason: '$address');
      }
      expect(
        poster.port,
        isNot(steps.debugTmdb.images.port),
        reason: "not the stand-in's own image root, which serves nothing",
      );
      // A section's page: Anime mode's first row, of the stand-in's titles,
      // through the app's own client.
      final page = await container
          .read(aniListClientProvider)
          .section(kExploreAnimeRows.first);
      expect(page.items, isNotEmpty);
      expect(
        [
          for (final request in steps.debugAniList.requests)
            (request.method, request.path, request.status),
        ],
        [('POST', '/', HttpStatus.ok)],
        reason: 'one Section, answered by the stand-in',
      );
      // Its art under the poster server's AniList route, which serves it.
      final cover = Uri.parse(page.items.first.coverUrl!);
      expect(cover.port, poster.port, reason: 'one poster server for both');
      expect(cover.path, startsWith('/anilist/'));
      expect(await _get(cover), (status: HttpStatus.ok, type: 'image/png'));
    });

    test("aniListClientOverrideOf points aniListEndpointsProvider at the "
        "stand-in's graphQl and aniZip", () async {
      final aniList = await AniListStandIn.start(anime: 4);
      addTearDown(aniList.close);
      final override = aniListClientOverrideOf(aniList);
      expect(override.origin, aniListEndpointsProvider);
      final container = metadataContainer(
        hook: RecordingClearanceHook(),
        overrides: [override],
      );
      // Compared as a record of the two routes, which a failure prints.
      final endpoints = container.read(aniListEndpointsProvider);
      expect(
        (endpoints.graphQl, endpoints.aniZip),
        ('${aniList.graphQl}', '${aniList.aniZip}'),
      );
      // The app's own client is built on them: a section reaches the
      // stand-in's GraphQL route, and a mapping its ani.zip route, each
      // answered.
      final client = container.read(aniListClientProvider);
      await client.section(AniListSection.trending);
      final mapping = await client.mapping(1);
      expect(mapping.anilistId, 1);
      expect(
        [
          for (final request in aniList.requests)
            (request.method, request.path, request.status),
        ],
        [('POST', '/', HttpStatus.ok), ('GET', '/mappings', HttpStatus.ok)],
      );
    });

    test('tmdbIdOf links each AniList film to a stand-in film and each series '
        'to a stand-in series', () async {
      final steps = await _served();
      final aniList = steps.debugAniList;
      // Each title's format, as the stand-in gives it.
      final formats = <int, String>{};
      for (var page = 1; page <= 3; page++) {
        final answer = await _post(aniList.graphQl, {
          'query': r'query Section($page: Int) { Page(page: $page) { id } }',
          'variables': {'page': page, 'perPage': 50},
        });
        final media = ((answer['data']! as _Json)['Page']! as _Json)['media'];
        for (final title in (media! as List<Object?>).cast<_Json>()) {
          formats[title['id']! as int] = title['format']! as String;
        }
      }
      expect(formats, hasLength(120));
      // ani.zip's TMDB id of each: a film's names one of the stand-in's 60
      // films, any other's one of its 30 series.
      final films = <int>{};
      final series = <int>{};
      for (var id = 1; id <= 120; id++) {
        final mappings = (await _mappingOf(aniList, id))['mappings']! as _Json;
        final tmdbId = mappings['themoviedb_id'];
        expect(tmdbId, ExploreSteps.tmdbIdOf(id), reason: 'title $id');
        if (formats[id] == 'MOVIE') {
          expect(tmdbId, inInclusiveRange(1, 60), reason: 'film $id');
          films.add(tmdbId! as int);
        } else {
          expect(tmdbId, inInclusiveRange(1001, 1030), reason: 'series $id');
          series.add(tmdbId! as int);
        }
      }
      expect(films, isNotEmpty, reason: 'the films are linked');
      expect(series, isNotEmpty, reason: 'and the series');
      // Each opens on TMDB's stand-in as the title its kind names.
      final client = _containerOf(steps).read(tmdbClientProvider);
      for (final id in [films.reduce(_min), films.reduce(_max)]) {
        expect(
          (await client.details(TmdbKind.movie, id)).title,
          'Stand-in Film $id',
        );
      }
      for (final id in [series.reduce(_min), series.reduce(_max)]) {
        expect(
          (await client.details(TmdbKind.tv, id)).title,
          'Stand-in Series $id',
        );
      }
    });

    test('reset writes the mode, the language and the title language '
        'back', () async {
      final steps = await _served();
      // An install left in Anime mode, in French, its titles in Japanese
      // script, as a suite that chose them leaves it.
      final preferences = await testPreferences({
        PrefKeys.exploreMode.name: 'anime',
        PrefKeys.exploreLanguage.name: 'fr-FR',
        PrefKeys.exploreAnimeTitleLanguage.name: 'native',
      });
      final container = _containerOf(
        steps,
        more: [preferencesProvider.overrideWithValue(preferences)],
      );
      expect(
        [for (final pref in _explorePreferences) preferences.get(pref)],
        ['anime', 'fr-FR', 'native'],
      );
      final lines = await _printedBy(() => steps.reset(container));
      expect(lines, isEmpty, reason: 'nothing failed');
      // In the store, as the next launch reads it: a fresh install's three.
      final reopened = await Preferences.open();
      expect(
        [for (final pref in _explorePreferences) reopened.get(pref)],
        ['tmdb', 'en-US', 'english'],
      );
      expect(
        [for (final pref in _explorePreferences) reopened.get(pref)],
        [for (final pref in _explorePreferences) pref.defaultValue],
        reason: "each key's default",
      );
      // It never throws: with no preferences to write, as a container left
      // without them gives, each write it could not make is printed, by the
      // preference and the error's type alone.
      final failed = await _printedBy(
        () => steps.reset(metadataContainer(hook: RecordingClearanceHook())),
      );
      expect(failed, hasLength(_explorePreferences.length));
      for (final (line, pref) in [
        for (var at = 0; at < failed.length; at++)
          (failed[at], _explorePreferences[at]),
      ]) {
        expect(line, startsWith('PERF_EXPLORE '));
        expect(line, contains(pref.name));
        expect(line, matches(RegExp(r'\(\w+\)$')), reason: 'by its type');
        expect(line, isNot(contains('overridden')), reason: 'no message');
      }
    });

    test("requests counts both stand-ins' requests, and requestsOf each "
        "one's", () async {
      final steps = await _served();
      expect(steps.requests, 0);
      final container = _containerOf(steps);
      await container.read(tmdbClientProvider).list(kExploreTmdbRows.first);
      expect(steps.requests, 1, reason: "TMDB's list");
      final aniList = container.read(aniListClientProvider);
      final page = await aniList.section(kExploreAnimeRows.first);
      expect(steps.requests, 2, reason: "and AniList's section");
      await aniList.mapping(page.items.first.id);
      expect(steps.requests, 3, reason: "and ani.zip's mapping");
      // The art is not a stand-in's, and counts nothing.
      await _get(Uri.parse(page.items.first.coverUrl!));
      expect(steps.requests, 3, reason: 'a cover is no request of theirs');
      expect(
        steps.requests,
        steps.debugTmdb.requests.length + steps.debugAniList.requests.length,
      );
      expect(steps.requestsOf(ExploreMode.tmdb), 1);
      expect(steps.requestsOf(ExploreMode.anime), 2);
      expect(
        () => steps.requestsOf(ExploreMode.stremio),
        throwsArgumentError,
        reason: "the add-ons' are ExploreAddons' to count",
      );
    });

    test('no address it gives leaves the loopback, and its key is made '
        'up', () async {
      final steps = await _served();
      final container = _containerOf(steps);
      final endpoints = container.read(aniListEndpointsProvider);
      final tmdb = container.read(tmdbClientProvider);
      final aniList = container.read(aniListClientProvider);
      final row = await tmdb.list(kExploreTmdbRows.first);
      final film = await tmdb.details(TmdbKind.movie, 1);
      final page = await aniList.section(kExploreAnimeRows.first);
      final mapping = await aniList.mapping(page.items.first.id);
      final addresses = <String?>[
        // The stand-ins' own, and the endpoints the app's clients ask.
        '${steps.debugTmdb.api}',
        '${steps.debugTmdb.images}',
        '${steps.debugAniList.graphQl}',
        '${steps.debugAniList.aniZip}',
        endpoints.graphQl,
        endpoints.aniZip,
        // Each art address the clients give: a row's posters and backdrops,
        // a hero's backdrop and logo, a section's covers and banners, and
        // ani.zip's fanart and clear logo.
        for (final item in row.items) ...[item.posterUrl, item.backdropUrl],
        film.posterUrl,
        film.backdropUrl,
        film.logoUrl,
        for (final item in page.items) ...[item.coverUrl, item.bannerUrl],
        mapping.fanartUrl,
        mapping.logoUrl,
      ];
      expect(addresses, everyElement(isNotNull));
      for (final address in addresses) {
        final uri = Uri.parse(address!);
        expect((uri.scheme, uri.host), ('http', '127.0.0.1'), reason: address);
      }
      // Its key: TMDB's stand-in's, made up and named so, which the stand-in
      // alone takes, so each request the client made was answered. Compared
      // as truth values alone.
      expect(tmdb.hasKey, isTrue, reason: "a key, the stand-in's");
      expect(
        steps.debugTmdb.key.startsWith('fake-'),
        isTrue,
        reason: 'made up, and named so',
      );
      expect(
        [for (final request in steps.debugTmdb.requests) request.status],
        everyElement(HttpStatus.ok),
        reason: "each bore the stand-in's own key",
      );
    });
  });

  testWidgets(
    "landRows asks each of the mode's rows once and returns when every row "
    'reads shown; a page built after it asks nothing more',
    (tester) async {
      // Each mode's last row answers only when the case lets it, so landRows
      // has to wait for it.
      final script = ExploreScript(
        hold: (ask) =>
            ask.path == '/tv/airing_today' ||
            ask.section == kExploreAnimeRows.last,
      );
      await _pumpExplore(tester, script);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ExploreScreen)),
      );
      for (final mode in kExploreFeedModes) {
        if (mode != ExploreMode.tmdb) {
          container.read(exploreFeedProvider.notifier).setMode(mode);
          await _settle(tester);
        }
        final count = _rowsOf(container, mode).length;
        expect(
          _builtRows(tester).length,
          lessThan(count),
          reason: '${mode.name}: the page has not built every row',
        );
        // The held row lets go 3 s on.
        final release = Timer(const Duration(seconds: 3), script.release);
        final from = tester.binding.clock.now();
        await ExploreSteps.landRows(tester, container, mode);
        final took = tester.binding.clock.now().difference(from);
        release.cancel();
        expect(
          _rowsOf(container, mode),
          everyElement(isA<ExploreRowShown>()),
          reason: '${mode.name}: every row shown as it returns',
        );
        expect(
          took,
          greaterThanOrEqualTo(const Duration(seconds: 3)),
          reason: '${mode.name}: not before the last row landed',
        );
        expect(
          took,
          lessThan(const Duration(seconds: 4)),
          reason: '${mode.name}: once every row shows',
        );
        // Each row asked once, the page's asks and landRows' together.
        final asked = _rowAsksOf(script.asked, mode);
        expect(asked, hasLength(count), reason: mode.name);
        expect(asked.toSet(), hasLength(count), reason: mode.name);
        // The page built down to its last row asks nothing more: each row it
        // builds finds itself shown.
        final before = script.asked.length;
        _page(tester).jumpTo(_page(tester).maxScrollExtent);
        await _settle(tester);
        expect(_builtRows(tester), contains(count - 1), reason: mode.name);
        expect(
          script.asked.skip(before),
          isEmpty,
          reason: '${mode.name}: a page built after it asks nothing',
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    "landRows fails within 30 s, naming the mode and each row's state, while "
    'a row never shows',
    (tester) async {
      final script = ExploreScript(
        hold: (ask) => ask.path == '/tv/airing_today',
      );
      await _pumpExplore(tester, script);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ExploreScreen)),
      );
      final from = tester.binding.clock.now();
      // Caught, not matched by expectLater: landRows pumps, and expectLater
      // over a future that pumps is a guarded-function conflict.
      TestFailure? failure;
      try {
        await ExploreSteps.landRows(tester, container, ExploreMode.tmdb);
      } on TestFailure catch (error) {
        failure = error;
      }
      expect(
        failure?.message,
        allOf(
          contains('tmdb'),
          contains('ExploreRowShown('),
          contains('ExploreRowLoading()'),
        ),
        reason: "the mode, and each row's state",
      );
      final took = tester.binding.clock.now().difference(from);
      expect(took, greaterThanOrEqualTo(ExploreSteps.landBound));
      expect(
        took,
        lessThan(ExploreSteps.landBound + const Duration(seconds: 1)),
      );
      // The held row lets go, so nothing is left waiting.
      script.release();
      await _settle(tester);
      expect(_rowsOf(container, ExploreMode.tmdb).last, isA<ExploreRowShown>());
    },
  );

  // Ruling 3F-24: off a TV first focus is nothing, so Explore's suites put
  // focus on a stop as code outside the focus engine asks (focusStop), once
  // it is mounted on Explore and takes focus: the hold's start and its
  // single presses'. It looks every 16 ms within its bound, and never pumps.
  testWidgets('focusOn waits for a stop that mounts later and focuses it, and '
      'fails naming a stop that never mounts', (tester) async {
    await _pumpExplore(tester, ExploreScript());
    expect(focusedStopId(), isNull, reason: 'off a TV first focus is nothing');
    expect(
      stopNode('explore-tmdb.7.0'),
      isNull,
      reason: "row 8 is not built at the page's top",
    );
    var focused = false;
    final focusing = ExploreSteps.focusOn(
      tester,
      'explore-tmdb.7.0',
    ).then((_) => focused = true);
    // It looks while the stop isn't there, and takes nothing.
    await tester.pump(const Duration(milliseconds: 100));
    expect(focused, isFalse, reason: 'row 8 not built yet');
    // The page at its end builds row 8: a later look takes its first card.
    _page(tester).jumpTo(_page(tester).maxScrollExtent);
    for (var i = 0; i < 10 && !focused; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await focusing;
    expect(focusedStopId(), 'explore-tmdb.7.0');
    // A stop that never mounts fails at the bound, naming it. The bound is
    // the wall clock's, so real time passes between the looks.
    Object? failure;
    final never = ExploreSteps.focusOn(
      tester,
      'explore-tmdb.9.0',
      within: const Duration(milliseconds: 200),
    ).then<void>((_) {}, onError: (Object error) => failure = error);
    final clock = Stopwatch()..start();
    while (failure == null && clock.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await never;
    expect(
      failure,
      isA<TestFailure>().having(
        (failure) => failure.message,
        'message',
        startsWith(
          'Timed out waiting for explore-tmdb.9.0 to be mounted on Explore '
          'and take focus',
        ),
      ),
    );
  });

  // The quiet window's trial round (plan 3S): the rows landed before the hero,
  // which then took focus from row 1's card, and held still for the window.
  testWidgets('on a TV focusOn waits for first focus, so a hero that lands '
      'after the rows does not take focus back', (tester) async {
    final script = ExploreScript(
      hold: (ask) => ask.path == '/trending/all/day',
    );
    await _pumpExplore(tester, script, tv: true);
    expect(script.held, 1, reason: "the hero's titles wait");
    expect(stopNode('explore-tmdb.0.0'), isNotNull, reason: 'row 1 is there');
    expect(focusedStopId(), 'explore-search', reason: 'where focus waits');
    var focused = false;
    final focusing = ExploreSteps.focusOn(
      tester,
      'explore-tmdb.0.0',
    ).then((_) => focused = true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(focused, isFalse, reason: 'first focus has not landed');
    script
      ..hold = null
      ..release();
    for (var i = 0; i < 60 && !focused; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(focused, isTrue);
    await focusing;
    await _settle(tester);
    expect(stopNode('explore-hero.art'), isNotNull, reason: 'the hero landed');
    expect(focusedStopId(), 'explore-tmdb.0.0');
  });
}

int _min(int a, int b) => a < b ? a : b;

int _max(int a, int b) => a > b ? a : b;
