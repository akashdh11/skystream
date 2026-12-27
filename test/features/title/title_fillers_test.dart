// Batch 2, part D: where a page asks for an anime's filler episodes, in which order,
// and for which titles never. Which list fits which season is filler_fit_test.dart's.
import 'package:dio/dio.dart' show CancelToken, Dio;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_data/sky_data.dart'
    show AniListClient, EpisodeKind, FillerClient, FillerList;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/metadata_providers.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/common/playback/filler_marks.dart';
import 'package:skystream/common/tracking/anime_id_lookup.dart';

import '../../app/support/test_preferences.dart';
import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// A list of [count] episodes, of which [filler] is one.
FillerList _list(int count, {int filler = 2}) => FillerList(
  count: count,
  kinds: {filler: EpisodeKind.filler},
  airDays: const {},
);

/// Answers as a test says, and nothing else.
final class _Fillers extends Fake implements FillerClient {
  final asked = <String>[];
  final answers = <String, Future<FillerList?> Function()>{};
  CancelToken? token;

  Future<FillerList?> _ask(String what, CancelToken? token) async {
    asked.add(what);
    this.token = token;
    return answers[what]?.call();
  }

  void knows(String what, FillerList list) => answers[what] = () async => list;

  @override
  Future<FillerList?> ofMyAnimeList(int malId, {CancelToken? cancelToken}) =>
      _ask('mal $malId', cancelToken);

  @override
  Future<FillerList?> ofShow(String slug, {CancelToken? cancelToken}) =>
      _ask('show $slug', cancelToken);
}

/// The app has run for so long.
final class _Since extends Fake implements Stopwatch {
  _Since(this.elapsed);

  @override
  final Duration elapsed;

  @override
  void start() {}
}

/// An extension's show of three episodes a season, an anime unless [type] says
/// something else.
LoadedTitle _show({
  String title = 'Hollow Peak',
  MultimediaContentType type = MultimediaContentType.anime,
  Map<String, String>? ids,
  String? imdbId,
  int seasons = 1,
}) {
  final loaded = loadedTitle(
    title: title,
    episodes: [
      for (var season = 1; season <= seasons; season++)
        ...episodesOf(3, season: season),
    ],
  );
  return LoadedTitle(
    loaded.item.copyWith(contentType: type, syncData: ids, imdbId: imdbId),
    loaded.origin,
  );
}

const _second = FillerMarks({(1, 2): EpisodeKind.filler});

void main() {
  late _Fillers fillers;
  late FakeTitleService service;
  late ScriptedAdapter aniZip;
  late List<String> lookedUp;

  setUp(() {
    fillers = _Fillers();
    aniZip = ScriptedAdapter();
    lookedUp = [];
  });

  Future<List<Override>> overrides({Duration? sinceStart}) async => [
    ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
    preferencesProvider.overrideWithValue(await testPreferences({})),
    fillerClientProvider.overrideWithValue(fillers),
    aniListClientProvider.overrideWith((ref) {
      final dio = Dio()..httpClientAdapter = aniZip;
      ref.onDispose(dio.close);
      return AniListClient(dio: () => dio, aniZipGap: Duration.zero);
    }),
    malIdLookupProvider.overrideWithValue((imdbId) async {
      lookedUp.add(imdbId);
      return imdbId == 'tt0000005' ? 5 : null;
    }),
    if (sinceStart != null)
      startupTimelineProvider.overrideWithValue(
        StartupTimeline(newStopwatch: () => _Since(sinceStart)),
      ),
  ];

  Future<HeldPage> open(
    LoadedTitle title, {
    AdultCheck? adultCheck,
    Duration? sinceStart,
  }) async {
    service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(
      targetOf(title).target,
      service,
      views,
      adultCheck: adultCheck,
      more: await overrides(sinceStart: sinceStart),
    );
    await give(views, viewOf([skyEntry('com.example.plugin')]));
    service.loads.single.answer(title);
    await pumpEventQueue();
    return page;
  }

  FillerMarks of(HeldPage page) => page.container.read(page.key.fillers);
  FillerMarks forPlayer(HeldPage page, LoadedTitle title) =>
      page.container.read(openFillerMarksProvider).of(title.item.url);

  test("MyAnimeList is asked by the title's own id, and what it says is the "
      "page's and the player's until the page goes", () async {
    fillers.knows('mal 9', _list(3));
    final title = _show(ids: {'mal': '9', 'anilist': '7'});
    final page = await open(title);
    expect(fillers.asked, ['mal 9']);
    expect(of(page), _second);
    expect(forPlayer(page, title), _second);
    expect(fillers.asked, hasLength(1), reason: 'every season has its list');

    page.close();
    await pumpEventQueue();
    expect(forPlayer(page, title), FillerMarks.none);
  });

  test('then come the ids that others know it by, and its name at last, each '
      'once', () async {
    aniZip.enqueue(
      ScriptedAnswer.json({
        'mappings': {'anilist_id': 7, 'mal_id': 8},
      }),
    );
    fillers.knows('show hollow-peak', _list(3));
    final page = await open(
      _show(
        title: 'Hollow Peak (2021)',
        ids: {'mal': '9', 'anilist': '7'},
        imdbId: 'tt0000005',
      ),
    );
    await pumpEventQueue();
    expect(fillers.asked, ['mal 9', 'mal 8', 'mal 5', 'show hollow-peak']);
    expect(lookedUp, ['tt0000005']);
    expect(of(page), _second);
  });

  test("the show's own id is not its later season's", () async {
    await open(_show(title: 'Hollow Peak Season 2', imdbId: 'tt0000005'));
    expect(lookedUp, isEmpty);
    expect(fillers.asked, ['show hollow-peak']);
  });

  test('a list that is not of these episodes, or that has no mark, leaves the '
      'next to be asked, and none of them says anything', () async {
    fillers
      ..knows('mal 9', _list(24))
      ..knows(
        'show hollow-peak',
        FillerList(count: 3, kinds: const {}, airDays: const {}),
      );
    final page = await open(_show(ids: {'mal': '9'}));
    expect(fillers.asked, ['mal 9', 'show hollow-peak']);
    expect(of(page), FillerMarks.none);
  });

  test('one that fails is none, and none is asked twice', () async {
    fillers.answers['mal 9'] = () => throw const FormatException('made up');
    final page = await open(_show(ids: {'mal': '9'}));
    expect(fillers.asked, ['mal 9', 'show hollow-peak']);
    // Longer than Riverpod waits before it tries a failed provider again.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    page.cover();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(fillers.asked, hasLength(2));
    expect(of(page), FillerMarks.none);
  });

  test(
    'nobody is asked of a series that is no anime, of a film, or of a title '
    'for adults, or of an extension that brings them or has not said',
    () async {
      Future<void> expectNone(
        LoadedTitle title,
        String reason, {
        AdultCheck? adultCheck,
      }) async {
        await open(title, adultCheck: adultCheck);
        expect(fillers.asked, isEmpty, reason: reason);
        expect(lookedUp, isEmpty, reason: reason);
      }

      await expectNone(
        _show(type: MultimediaContentType.series, imdbId: 'tt0000005'),
        'no anime',
      );
      final film = loadedTitle(episodes: episodesOf(1));
      await expectNone(
        LoadedTitle(
          film.item.copyWith(contentType: MultimediaContentType.anime),
          film.origin,
        ),
        'a film',
      );
      final anime = _show(ids: {'mal': '9'}, imdbId: 'tt0000005');
      await expectNone(
        LoadedTitle(anime.item.copyWith(isAdult: true), anime.origin),
        'the title says it',
      );
      for (final AdultCheck check in [
        (_) async => true,
        (_) async => null,
        (_) async => throw const FormatException('made up'),
      ]) {
        await expectNone(anime, 'its extension', adultCheck: check);
      }
    },
  );

  test(
    'a series that only TMDB knows to be Japanese is asked for when that has '
    'come, by the id that came with it',
    () async {
      fillers.knows('mal 5', _list(3));
      final page = await open(_show(type: MultimediaContentType.series));
      expect(fillers.asked, isEmpty);
      service.additions.single.answer(
        const TmdbAddition(
          facts: TitleFacts(source: TmdbSource(), originalLanguage: 'ja'),
          ids: TitleIds(tmdbId: 7, imdbId: 'tt0000005'),
        ),
      );
      await pumpEventQueue();
      expect(fillers.asked, ['mal 5']);
      expect(of(page), _second);
    },
  );

  test("a season of TMDB's that lands later has its marks, by the list that is "
      'there', () async {
    service = FakeTitleService();
    fillers.knows('show stand-in-series-1001', _list(6, filler: 5));
    final series = tmdbSeries();
    final page = await openTmdb(
      service,
      LoadedTitle(
        series.item.copyWith(contentType: MultimediaContentType.anime),
        series.origin,
        facts: const TitleFacts(
          source: TmdbSource(),
          originalLanguage: 'ja',
          seasons: [
            SeasonFacts(1, episodeCount: 3),
            SeasonFacts(2, episodeCount: 3),
          ],
        ),
      ),
      firstSeason: episodesOf(3),
      more: await overrides(),
    );
    await pumpEventQueue();
    expect(fillers.asked, ['show stand-in-series-1001']);
    expect(of(page), FillerMarks.none);
    page.seasons.selectSeason(2);
    await pumpEventQueue();
    service.episodeLoads.last.answer(episodesOf(3, season: 2));
    await pumpEventQueue();
    expect(of(page), const FillerMarks({(2, 2): EpisodeKind.filler}));
    expect(fillers.asked, hasLength(1));
  });

  test('it goes on under the player, and ends with the page', () async {
    final page = await open(_show(ids: {'mal': '9'}));
    expect(fillers.token?.isCancelled, isFalse);
    page.cover();
    await pumpEventQueue();
    expect(fillers.token?.isCancelled, isFalse);
    page
      ..uncover()
      ..close();
    await pumpEventQueue();
    expect(fillers.token?.isCancelled, isTrue);
  });

  test('in the ten seconds after the start nothing is asked for', () async {
    await open(
      _show(ids: {'mal': '9'}),
      sinceStart: const Duration(milliseconds: 9800),
    );
    expect(fillers.asked, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(fillers.asked, isNotEmpty);
  });
}
