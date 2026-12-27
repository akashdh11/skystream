// Plan 4D (4D-R2, R4 and R12; Task 4D-2a): what the title service asks TMDB,
// AniList and ani.zip for, in which languages, and what it makes of their
// answers. The app's own service over both stand-ins, which say all that a
// title's page shows (`titlePages`); in Hindi TMDB's has half of the texts.
//
// Every key is made up.
import 'dart:async' show Completer, unawaited;

import 'package:dio/dio.dart'
    show
        DioException,
        DioExceptionType,
        InterceptorsWrapper,
        RequestOptions,
        Response;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        Actor,
        AniListTitle,
        Episode,
        MultimediaContentType,
        TitleTarget,
        TmdbConfig,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        PrefKeys,
        TmdbFailure,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart' show CallScope, StremioMeta;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../features/title/support/sources_fakes.dart' show cinema;
import '../../features/title/support/title_fakes.dart' show loadedTitle;
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';

const _key = 'made-up';
const _film1 = TmdbTitle(TmdbKind.movie, 1);
const _film2 = TmdbTitle(TmdbKind.movie, 2);
const _series = TmdbTitle(TmdbKind.tv, 1001);

/// The service, and each request its clients made, by its path and language:
/// `tv/1001 hi-IN`.
typedef _Rig = ({
  TitleService titles,
  ProviderContainer container,
  List<String> made,
});

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late TmdbStandIn tmdb;
  late AniListStandIn aniList;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    addTearDown(() {
      TmdbConfig.setUserApiKey('');
      TmdbConfig.setNuvioApiKey('');
    });
    tmdb = await TmdbStandIn.start(key: _key, titlePages: true);
    addTearDown(tmdb.close);
    // Title 1 is series 1001, title 4 film 4; no other is linked.
    aniList = await AniListStandIn.start(
      titlePages: true,
      tmdbIdOf: (id) => switch (id) {
        1 => 1001,
        4 => 4,
        _ => null,
      },
    );
    addTearDown(aniList.close);
    TmdbConfig.setUserApiKey(_key);
    binding.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
  });

  /// The app in [language]. [answer] is asked of each request before it goes: a
  /// status to fail it with, now or later, a future to hold it for, what comes in
  /// TMDB's stead, or null.
  Future<_Rig> start(
    String language, {
    Map<String, Object> prefs = const {},
    Object? Function(String request)? answer,
  }) async {
    final container = metadataContainer(
      tmdb: tmdb,
      aniList: aniList,
      hook: RecordingClearanceHook(),
      preferences: await testPreferences({
        PrefKeys.language.name: language,
        ...prefs,
      }),
    );
    final made = <String>[];
    container
        .read(skyDioProvider)
        .interceptors
        .insert(
          0,
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.extra[SkyNetExtra.internal] == true) {
                return handler.next(options);
              }
              final request = _nameOf(options);
              made.add(request);
              switch (answer?.call(request)) {
                case final int status:
                  handler.reject(_failure(options, status));
                case final Future<int> failing:
                  unawaited(
                    failing.then(
                      (status) => handler.reject(_failure(options, status)),
                    ),
                  );
                case final Map<String, Object?> body:
                  handler.resolve(
                    Response<Object?>(
                      requestOptions: options,
                      statusCode: 200,
                      data: body,
                    ),
                  );
                case final Future<void> held:
                  unawaited(held.then((_) => handler.next(options)));
                case _:
                  handler.next(options);
              }
            },
          ),
        );
    return (
      titles: container.read(titleServiceProvider),
      container: container,
      made: made,
    );
  }

  Future<LoadedTitle> load(_Rig rig, TitleTarget target) async => (await rig
      .titles
      .load(target, const ResolutionReady(), scope: CallScope()))!;

  group('TMDB in an English app', () {
    test('is asked once for the page and once for a season', () async {
      final rig = await start('en', prefs: {'explore_language': 'hi-IN'});
      final title = await load(rig, _series);
      expect(rig.made, ['tv/1001 en-US']);
      final page = tmdb.requests.single.query;
      expect(page['append_to_response'], contains('aggregate_credits'));
      expect(
        page['include_image_language'],
        startsWith('hi'),
        reason: "the logo is in Explore's language",
      );
      expect(title.item.title, 'Stand-in Series 1001');
      expect(title.item.cast, hasLength(30));
      expect(title.item.nextAiring!.episode, 4);
      expect(title.facts!.source, const TmdbSource());
      expect(title.facts!.tagline, 'The line of Stand-in Series 1001.');
      expect(title.facts!.creators, hasLength(2));
      expect(title.facts!.entry, isNull);
      expect(title.facts!.opensAt, isNull);
      expect(
        [for (final other in title.facts!.similar) other.id],
        [1002, 1003, 1004],
      );

      rig.made.clear();
      final episodes = await rig.titles.episodes(title, 1, scope: CallScope());
      expect(rig.made, ['tv/1001/season/1 en-US']);
      expect(episodes.first.name, 'Stand-in Episode 1');

      // A page asks for it by its target, together with the title.
      rig.made.clear();
      expect(
        await rig.titles.seasonOf(_series, 1, scope: CallScope()),
        episodes,
      );
      expect(rig.made, ['tv/1001/season/1 en-US']);
      await expectLater(
        rig.titles.seasonOf(_film1, 1, scope: CallScope()),
        throwsArgumentError,
      );

      rig.made.clear();
      expect(
        await rig.titles.trailers(title, scope: CallScope()),
        same(title.facts!.trailers),
      );
      expect(rig.made, isEmpty);
    });

    test("the certificate is that of the device's country", () async {
      Future<String?> inCountry(Locale device) async {
        binding.platformDispatcher.localesTestValue = [device];
        return (await load(await start('en'), _film1)).item.contentRating;
      }

      expect(await inCountry(const Locale('hi', 'IN')), 'UA 13+');
      expect(await inCountry(const Locale('en', 'GB')), 'PG-13');
      expect(await inCountry(const Locale('fr', 'FR')), 'PG-13');
      expect(await inCountry(const Locale('en')), 'PG-13');
    });
  });

  group("what TMDB adds to an add-on's title", () {
    LoadedTitle film({
      String type = 'movie',
      String id = 'tt900000001',
      int? moviedbId,
    }) {
      final meta = StremioMeta(
        id: id,
        type: type,
        name: 'Stand-in Film 1',
        imdbIdField: id.startsWith('tt') ? id : null,
        moviedbId: moviedbId,
      );
      return LoadedTitle(
        meta.toMultimediaItem(),
        StremioOrigin(meta: meta, addon: cinema),
        facts: stremioFactsOf(meta, addonName: cinema.name),
      );
    }

    test("is its page, by the add-on's own TMDB id", () async {
      final rig = await start('en');
      final added = await rig.titles.addition(
        film(moviedbId: 1),
        scope: CallScope(),
      );
      expect(rig.made, ['movie/1 en-US']);
      expect(added!.cast, hasLength(30));
      expect(added.facts.status, 'Released');
      expect(added.ids.imdbId, 'tt900000001');
    });

    test('is looked for by its IMDb id without one', () async {
      final rig = await start('en');
      final added = await rig.titles.addition(film(), scope: CallScope());
      expect(rig.made, hasLength(2));
      expect(rig.made.first, startsWith('find/tt900000001'));
      expect(rig.made.last, 'movie/1 en-US');
      expect(added!.ids.tmdbId, 1);
    });

    test('is nothing for a title it does not know, or for another', () async {
      final rig = await start('en');
      Future<Object?> of(LoadedTitle title) =>
          rig.titles.addition(title, scope: CallScope());
      expect(await of(film(id: 'tt0000000')), isNull);
      expect(await of(film(moviedbId: 2)), isNull, reason: 'film 2 is another');
      expect(await of(film(moviedbId: 987654)), isNull);
    });

    test('nothing is asked for a channel, for a title without an id, or for '
        "TMDB's own", () async {
      final rig = await start('en');
      Future<Object?> of(LoadedTitle title) =>
          rig.titles.addition(title, scope: CallScope());
      expect(await of(film(type: 'tv', moviedbId: 1)), isNull);
      expect(await of(film(type: 'channel')), isNull);
      expect(await of(film(id: 'made:1')), isNull);
      expect(await of(_loadedSeries), isNull);
      expect(rig.made, isEmpty);
    });

    test('nothing is asked without a key', () async {
      final rig = await start('en');
      TmdbConfig.setUserApiKey('');
      await expectLater(
        rig.titles.addition(film(moviedbId: 1), scope: CallScope()),
        throwsA(isA<TmdbNoKey>()),
      );
      expect(tmdb.requests, isEmpty);
    });
  });

  group("what TMDB adds to a provider's title", () {
    LoadedTitle own(
      String title, {
      int? year,
      MultimediaContentType type = MultimediaContentType.movie,
      int episodes = 1,
      int? tmdbId,
      String? imdbId,
      int? aniListId,
      int? minutes,
      List<String> people = const [],
    }) {
      final from = loadedTitle(year: year);
      return LoadedTitle(
        from.item.copyWith(
          title: title,
          contentType: type,
          duration: minutes,
          tmdbId: tmdbId,
          imdbId: imdbId,
          syncData: {if (aniListId != null) 'anilist': '$aniListId'},
          cast: [for (final name in people) Actor(name: name)],
          episodes: [
            for (var i = 1; i <= episodes; i++)
              Episode(name: 'Episode $i', url: 'e$i', season: 1, episode: i),
          ],
        ),
        from.origin,
      );
    }

    const series = MultimediaContentType.series;
    const anime = MultimediaContentType.anime;

    Future<TmdbAddition?> of(_Rig rig, LoadedTitle title) =>
        rig.titles.addition(title, scope: CallScope());

    test('is found by its name, its kind and its year', () async {
      final rig = await start('en');
      final film = await of(rig, own('Stand-in Film 1', year: 2007));
      expect(rig.made, ['search/movie en-US', 'movie/1 en-US']);
      expect(tmdb.requests.first.query['primary_release_year'], '2007');
      expect(film!.ids.tmdbId, 1);
      expect(film.cast, hasLength(30));
      expect(film.facts.trailers, isNotEmpty);
      expect([for (final other in film.facts.similar) other.id], [2, 3, 4]);

      rig.made.clear();
      final show = await of(
        rig,
        own('Stand-in Series 1001', year: 2007, type: series, episodes: 6),
      );
      expect(rig.made, ['search/tv en-US', 'tv/1001 en-US']);
      expect(show!.ids.tmdbId, 1001);
    });

    test(
      'is nothing where the name, the kind or the year is not the same',
      () async {
        final rig = await start('en');
        for (final title in [
          own('Stand-in Film 1', year: 2008),
          own('Stand-in Film', year: 2007),
          own('Stand-in Film 1', year: 2007, type: series, episodes: 6),
          own('Stand-in Series 1001', year: 2007),
        ]) {
          expect(await of(rig, title), isNull, reason: '${title.item}');
        }
        expect(rig.made, everyElement(startsWith('search/')));
      },
    );

    test(
      'is not asked for without a year, or where the kind is not clear',
      () async {
        final rig = await start('en');
        for (final title in [
          own('Stand-in Film 1'),
          own('Stand-in Film 1', year: 2007, episodes: 6),
          own('Stand-in Series 1001', year: 2007, type: series),
          own(
            'Stand-in Film 1',
            year: 2007,
            type: MultimediaContentType.livestream,
          ),
          own('1080p WEB-DL', year: 2007),
        ]) {
          expect(await of(rig, title), isNull);
        }
        expect(rig.made, isEmpty);
      },
    );

    test('is nothing where the film found has another length', () async {
      final rig = await start('en');
      Future<TmdbAddition?> lasting(int minutes) =>
          of(rig, own('Stand-in Film 1', year: 2007, minutes: minutes));
      expect(await lasting(84), isNotNull, reason: 'it lasts 81 minutes');
      expect(await lasting(140), isNull);
    });

    test(
      "is that of the provider's own number, and nothing when that is another "
      "title's",
      () async {
        final rig = await start('en');
        final named = await of(rig, own('Stand-in Film 1', tmdbId: 1));
        expect(rig.made, ['movie/1 en-US']);
        expect(named!.ids.tmdbId, 1);
        final withEmpty = await of(
          rig,
          own('Stand-in Film 1', tmdbId: 1, imdbId: ''),
        );
        expect(withEmpty!.ids.tmdbId, 1, reason: 'an empty id says nothing');
        final byImdb = await of(
          rig,
          own('Stand-in Film 1', imdbId: 'tt900000001'),
        );
        expect(byImdb!.ids.tmdbId, 1);
        expect(
          await of(rig, own('Stand-in Film 1', year: 2007, tmdbId: 2)),
          isNull,
          reason: 'the number is film 2’s',
        );
      },
    );

    test(
      "is that of an anime's AniList id, where AniList calls it so",
      () async {
        aniList = await AniListStandIn.start(
          titlePages: true,
          tmdbIdOf: (id) => id == 1 ? 1001 : null,
          // Series 1001's own.
          imdbIdOf: (id) => 'tt910001001',
        );
        addTearDown(aniList.close);
        final rig = await start('en');
        LoadedTitle show(String title, int id) =>
            own(title, type: anime, episodes: 12, aniListId: id);
        final linked = await of(rig, show('Sutandoin 1', 1));
        expect(linked!.ids.tmdbId, 1001);
        expect(linked.entry, (
          season: 2,
        ), reason: 'the last that had begun by then');
        expect(rig.made.last, 'tv/1001 en-US');

        rig.made.clear();
        expect(await of(rig, show('Another Anime', 1)), isNull);
        expect(
          await of(rig, show('Sutandoin 2', 2)),
          isNull,
          reason: 'no link',
        );
        expect(rig.made.where((it) => it.startsWith('tv/')), isEmpty);
      },
    );

    test("a season of the show it found, for its episodes' scores, is one "
        "request, in English whatever the app's language", () async {
      final rig = await start('hi');
      final season = await rig.titles.tmdbSeason(1001, 2, scope: CallScope());
      expect(rig.made, ['tv/1001/season/2 en-US']);
      expect((season.number, season.episodes.first.votes), (2, 153));
    });

    test('is nothing where what the AniList id leads to is not surely the '
        'same', () async {
      final show = own('Sutandoin 1', type: anime, episodes: 12, aniListId: 1);
      final rig = await start('en');
      expect(await of(rig, show), isNull, reason: 'the IMDb ids are two');
      expect(rig.made, contains('tv/1001 en-US'));

      aniList = await AniListStandIn.start(
        titlePages: true,
        tmdbIdOf: (_) => 1001,
        imdbIdOf: (_) => null,
      );
      addTearDown(aniList.close);
      final unknown = await start('en');
      expect(
        await of(unknown, show),
        isNull,
        reason: "none is known, and TMDB's title has another name",
      );
      expect(unknown.made, contains('tv/1001 en-US'));
    });

    test('is nothing where two have the name, in one language or in both '
        'together', () async {
      Map<String, Object?> page(List<int> ids) => {
        'page': 1,
        'total_pages': 1,
        'total_results': ids.length,
        'results': [
          for (final id in ids)
            {
              'id': id,
              'title': 'Stand-in Film 1',
              'original_title': 'Stand-in Film 1',
              'release_date': '2007-05-0$id',
              'genre_ids': const <int>[],
            },
        ],
      };
      for (final (english, hindi) in [
        ([1, 2], [1]),
        ([1], [1, 2]),
        ([1], [2]),
      ]) {
        final rig = await start(
          'hi',
          answer: (request) => switch (request) {
            'search/movie en-US' => page(english),
            'search/movie hi-IN' => page(hindi),
            _ => null,
          },
        );
        expect(
          await of(rig, own('Stand-in Film 1', year: 2007)),
          isNull,
          reason: '$english $hindi',
        );
        expect(rig.made, everyElement(startsWith('search/')));
      }
    });

    test('is looked for by the name where the IMDb id is empty', () async {
      final rig = await start('en');
      final film = await of(
        rig,
        own('Stand-in Film 1', year: 2007, imdbId: ' '),
      );
      expect(film!.ids.tmdbId, 1);
    });

    test("is looked for by the English name and by the app's", () async {
      final rig = await start('hi');
      final film = await of(rig, own('Stand-in Film 1', year: 2007));
      expect(film!.ids.tmdbId, 1);
      expect(
        rig.made,
        unorderedEquals([
          'search/movie en-US',
          'search/movie hi-IN',
          'movie/1 hi-IN',
          'movie/1 en-US',
        ]),
      );
      rig.made.clear();
      expect(await of(rig, own('No Such Film', year: 2007)), isNull);
      expect(rig.made, ['search/movie en-US', 'search/movie hi-IN']);
    });

    test('is not asked for without a key', () async {
      final rig = await start('en');
      TmdbConfig.setUserApiKey('');
      for (final title in [
        own('Stand-in Film 1', year: 2007),
        own('Sutandoin 1', type: anime, episodes: 12, aniListId: 1),
      ]) {
        await expectLater(of(rig, title), throwsA(isA<TmdbNoKey>()));
      }
      expect(rig.made, isEmpty, reason: 'AniList is not asked for nothing');
    });
  });

  group('TMDB in a Hindi app', () {
    test('is asked in both languages at once, and what Hindi lacks is '
        'English', () async {
      final both = Completer<void>();
      final rig = await start('hi', answer: (_) => both.future);
      final loading = load(rig, _series);
      await _until(() => rig.made.length == 2);
      expect(rig.made, unorderedEquals(['tv/1001 hi-IN', 'tv/1001 en-US']));
      both.complete();
      final title = await loading;
      expect(title.item.title, 'Stand-in Series 1001');
      expect(title.item.description, startsWith('Stand-in सीरीज़ 1001'));
      expect(title.facts!.tagline, 'The line of Stand-in Series 1001.');
      expect(title.item.cast, hasLength(30));

      rig.made.clear();
      await rig.titles.episodes(title, 1, scope: CallScope());
      expect(
        rig.made,
        unorderedEquals(['tv/1001/season/1 hi-IN', 'tv/1001/season/1 en-US']),
      );

      final film = await load(rig, _film2);
      expect(film.item.title, 'Stand-in Film 2');
      expect(film.item.description, startsWith('Stand-in Film 2 is'));
      expect(film.facts!.tagline, 'Stand-in फ़िल्म 2 की पंक्ति।');
    });

    test('an episode with no Hindi text has the English one', () async {
      final rig = await start('hi');
      // TMDB has its odd episodes in Hindi. The second it has only numbered,
      // and nothing else of the season says that this is no name.
      final title = await load(rig, _series);
      final episodes = await rig.titles.episodes(title, 1, scope: CallScope());
      expect(
        [for (final episode in episodes) episode.name],
        ['Stand-in एपिसोड 1', 'एपिसोड 2', 'Stand-in एपिसोड 3'],
      );
      expect(episodes.first.description, isNot(contains('made up')));
      expect(episodes[1].description, contains('made up'));
    });

    test(
      'the English details Home has stored are not asked for again',
      () async {
        final rig = await start('hi');
        await rig.container.read(tmdbClientProvider).details(TmdbKind.movie, 1);
        expect(tmdb.requests, hasLength(1));
        await load(rig, _film1);
        expect(
          [for (final request in tmdb.requests) request.query['language']],
          ['en-US', 'hi-IN'],
        );
      },
    );

    test('one of the two failing leaves the other', () async {
      var failing = 'hi-IN';
      final rig = await start(
        'hi',
        answer: (request) => request.endsWith(failing) ? 503 : null,
      );
      final inEnglish = await load(rig, _film1);
      expect(inEnglish.item.title, 'Stand-in Film 1');
      expect(inEnglish.item.description, startsWith('Stand-in Film 1 is'));
      expect(inEnglish.item.cast, isNull);
      expect(inEnglish.facts!.source, const TmdbSource());
      expect(inEnglish.facts!.releaseDate, isNotNull);

      failing = 'en-US';
      final inHindi = await load(rig, const TmdbTitle(TmdbKind.movie, 5));
      expect(inHindi.item.title, 'Stand-in फ़िल्म 5');
      expect(inHindi.item.cast, hasLength(30));

      final series = await load(rig, _series);
      expect(
        await rig.titles.episodes(series, 1, scope: CallScope()),
        isNotEmpty,
      );
    });

    test("both failing is the page's failure", () async {
      final rig = await start(
        'hi',
        answer: (request) => request.endsWith('hi-IN') ? 404 : 0,
      );
      await expectLater(load(rig, _film1), throwsA(isA<TmdbNotFound>()));
      final other = await start(
        'hi',
        answer: (request) => request.endsWith('hi-IN') ? 0 : 404,
      );
      await expectLater(load(other, _film1), throwsA(isA<TmdbOffline>()));
      await expectLater(
        other.titles.episodes(_loadedSeries, 1, scope: CallScope()),
        throwsA(isA<TmdbFailure>()),
      );
    });

    test('a refused key ends the load at once, whichever says so', () async {
      for (final refused in ['hi-IN', 'en-US']) {
        final never = Completer<void>();
        final refusing = Completer<int>();
        final rig = await start(
          'hi',
          answer: (request) =>
              request.endsWith(refused) ? refusing.future : never.future,
        );
        final scope = CallScope();
        final loading = expectLater(
          rig.titles
              .load(_film1, const ResolutionReady(), scope: scope)
              .timeout(const Duration(seconds: 10)),
          throwsA(isA<TmdbRefused>()),
        );
        await _until(() => rig.made.length == 2);
        refusing.complete(401);
        await loading;
        expect(scope.debugChildCount, 0, reason: 'nothing is left on the page');
        // The held one, let go now, was cancelled: it never reaches TMDB.
        never.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(tmdb.requests, isEmpty);
      }
    });

    test(
      'a page that goes cancels both, and nothing is left uncaught',
      () async {
        final never = Completer<void>();
        final rig = await start('hi', answer: (_) => never.future);
        final scope = CallScope();
        final loading = expectLater(
          rig.titles.load(_film1, const ResolutionReady(), scope: scope),
          throwsA(isA<MetadataCancelled>()),
        );
        final season = expectLater(
          rig.titles.episodes(_loadedSeries, 1, scope: scope),
          throwsA(isA<MetadataCancelled>()),
        );
        await _until(() => rig.made.length == 4);
        scope.cancel();
        await loading;
        await season;
        never.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(tmdb.requests, isEmpty);
      },
    );

    test('a page without a trailer asks for the English ones once', () async {
      final rig = await start('hi');
      // TMDB brings a film's own language alone, and film 2 has none in Hindi.
      final film = await load(rig, _film2);
      expect(film.facts!.trailers, isEmpty);
      rig.made.clear();
      final videos = await rig.titles.trailers(film, scope: CallScope());
      expect(rig.made, ['movie/2/videos en-US']);
      expect(
        [for (final video in videos) (video.kind, video.official)],
        [
          (TrailerKind.trailer, true),
          (TrailerKind.trailer, false),
          (TrailerKind.teaser, true),
          (TrailerKind.other, true),
        ],
      );

      // Film 1 has one in Hindi: nothing is asked.
      final other = await load(rig, _film1);
      rig.made.clear();
      expect(
        await rig.titles.trailers(other, scope: CallScope()),
        same(other.facts!.trailers),
      );
      expect(
        await rig.titles.trailers(loadedTitle(), scope: CallScope()),
        isEmpty,
      );
      expect(rig.made, isEmpty);
    });
  });

  group('an anime', () {
    test('linked, keeps its own names and its season beside what TMDB '
        'says', () async {
      final rig = await start('en');
      final title = await load(rig, const AniListTitle(1));
      expect(title.origin, isA<TmdbOrigin>());
      expect(title.item.title, 'Stand-in Series 1001');
      final facts = title.facts!;
      expect(facts.source, const TmdbSource());
      expect(facts.entry!.romaji, isNotEmpty);
      // The stand-in's anime began years after its series' two seasons.
      expect(facts.opensAt, 2);
      expect(rig.made.where((request) => request.startsWith('tv/')), [
        'tv/1001 en-US',
      ]);
    });

    test('not linked, has the episodes that ani.zip names, and its name as '
        'Explore writes it', () async {
      final seen = <String>{};
      for (final language in ['english', 'romaji', 'native']) {
        // One title a language, so that none waits out AniList's gap.
        final rig = await start(
          'en',
          prefs: {PrefKeys.exploreAnimeTitleLanguage.name: language},
        );
        final title = await load(rig, const AniListTitle(5));
        expect(
          title.origin,
          const AniListOrigin(id: 5, why: AniListNoSources.notLinked),
        );
        expect(title.facts!.source, const AniListSource());
        final entry = title.facts!.entry!;
        expect(title.item.title, switch (language) {
          'romaji' => entry.romaji,
          'native' => entry.native,
          _ => entry.english ?? entry.romaji,
        });
        seen.add(title.item.title);
        // An item has its episodes by season, so its special comes first.
        final episodes = title.item.episodes!;
        expect(
          [for (final episode in episodes) (episode.season, episode.episode)],
          [(0, 1), for (var n = 1; n <= 12; n++) (1, n)],
        );
        expect(episodes.first.name, 'Stand-in Special 1');
        expect(episodes[1].name, 'Stand-in Episode 1');
        expect({for (final episode in episodes) episode.url}, {''});
        expect(rig.made.where((request) => request.startsWith('tv/')), isEmpty);
      }
      expect(seen.length, greaterThan(1));
    });

    // The names come with the mapping, in one answer. A page that opens the
    // title again has the mapping kept, and asks for the names alone.
    test('not linked, opens without their names when ani.zip fails', () async {
      var asked = 0;
      final rig = await start(
        'en',
        answer: (request) =>
            request.startsWith('mappings') && ++asked == 2 ? 503 : null,
      );
      final first = await load(rig, const AniListTitle(5));
      expect(asked, 1);
      expect(first.item.episodes!.first.name, 'Stand-in Special 1');
      final title = await load(rig, const AniListTitle(5));
      expect(asked, 2);
      final episodes = title.item.episodes!;
      expect({for (final episode in episodes) episode.name}, {''});
      expect({for (final episode in episodes) episode.season}, {1});
    });

    test(
      'whose TMDB key is refused is AniList\'s own, with its episodes',
      () async {
        final rig = await start(
          'hi',
          answer: (request) => request.startsWith('tv/') ? 401 : null,
        );
        final title = await load(rig, const AniListTitle(1));
        expect(
          title.origin,
          const AniListOrigin(id: 1, why: AniListNoSources.tmdbKeyRefused),
        );
        expect(title.item.episodes, isNotEmpty);
      },
    );

    test(
      'a page that goes while ani.zip is asked for them is a cancel',
      () async {
        final never = Completer<void>();
        var asked = 0;
        final rig = await start(
          'en',
          answer: (request) => request.startsWith('mappings') && ++asked == 2
              ? never.future
              : null,
        );
        await load(rig, const AniListTitle(5));
        final scope = CallScope();
        final loading = expectLater(
          rig.titles.load(
            const AniListTitle(5),
            const ResolutionReady(),
            scope: scope,
          ),
          throwsA(isA<MetadataCancelled>()),
        );
        await _until(() => asked == 2);
        scope.cancel();
        await loading;
        never.complete();
      },
    );
  });
}

/// A request's name in [_Rig.made]: its path under TMDB's root, and the
/// language it asks for.
String _nameOf(RequestOptions options) {
  final path = options.uri.path.replaceFirst(RegExp('^/(3/)?'), '');
  final language = options.uri.queryParameters['language'];
  return language == null ? path : '$path $language';
}

/// The failure of a request answered with [status], or, for 0, by nobody.
DioException _failure(RequestOptions options, int status) => status == 0
    ? DioException.connectionError(requestOptions: options, reason: 'made up')
    : DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<Object?>(
          requestOptions: options,
          statusCode: status,
        ),
      );

/// Series 1001 as a load gave it.
final _loadedSeries = LoadedTitle(
  loadedTitle().item,
  const TmdbOrigin(kind: TmdbKind.tv, id: 1001, seasons: [1, 2]),
);

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
