// Pull request 150: when a page asks ani.zip for the names of an anime's episodes, by
// which id, for which titles never, and what the player is handed of them. Which
// answer is a title's is episode_names_test.dart's.
import 'package:dio/dio.dart' show CancelToken, Dio;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, PlayerLaunch;
import 'package:sky_data/sky_data.dart'
    show AniListClient, EpisodeKind, FillerClient, FillerList;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/metadata/metadata_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../app/support/test_preferences.dart';
import '../../support/fake_title_downloads.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/page_support.dart';
import 'support/play_fakes.dart' show NoPrompts;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// ani.zip's answer, of [count] episodes.
ScriptedAnswer _answer({int count = 3}) => ScriptedAnswer.json({
  'mappings': {'anilist_id': 7, 'mal_id': 9},
  'episodes': {
    for (var n = 1; n <= count; n++)
      '$n': {
        'title': {'en': 'Name $n'},
        'image': 'https://art.test/$n.jpg',
      },
  },
});

/// Knows the filler episodes of MyAnimeList's 9, so that nobody asks ani.zip on their
/// behalf.
final class _Fillers extends Fake implements FillerClient {
  @override
  Future<FillerList?> ofMyAnimeList(
    int malId, {
    CancelToken? cancelToken,
  }) async => malId == 9
      ? FillerList(
          count: 3,
          kinds: const {2: EpisodeKind.filler},
          airDays: const {},
        )
      : null;

  @override
  Future<FillerList?> ofShow(String slug, {CancelToken? cancelToken}) async =>
      null;
}

/// An extension's anime of three episodes without a name or a picture.
LoadedTitle _show({
  Map<String, String>? ids = const {'anilist': '7', 'mal': '9'},
  List<Episode>? episodes,
}) {
  final loaded = loadedTitle(episodes: episodes ?? episodesOf(3));
  return LoadedTitle(
    loaded.item.copyWith(
      contentType: MultimediaContentType.anime,
      syncData: ids,
    ),
    loaded.origin,
  );
}

void main() {
  late ScriptedAdapter aniZip;
  late FakeNavigator navigator;
  late FakeTitleDownloads downloads;

  setUp(() {
    aniZip = ScriptedAdapter();
    navigator = FakeNavigator();
    downloads = FakeTitleDownloads();
  });

  Future<List<Override>> overrides() async => [
    ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
    preferencesProvider.overrideWithValue(await testPreferences({})),
    appNavigatorProvider.overrideWithValue(navigator),
    titleDownloadsProvider.overrideWithValue(downloads),
    fillerClientProvider.overrideWithValue(_Fillers()),
    aniListClientProvider.overrideWith((ref) {
      final dio = Dio()..httpClientAdapter = aniZip;
      ref.onDispose(dio.close);
      return AniListClient(dio: () => dio, aniZipGap: Duration.zero);
    }),
  ];

  Future<HeldPage> open(LoadedTitle title, {AdultCheck? adultCheck}) async {
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(
      targetOf(title).target,
      service,
      views,
      adultCheck: adultCheck,
      more: await overrides(),
    );
    // Its buttons hold what is saved.
    page.container.listen<Object?>(page.key.saves, (_, _) {});
    await give(views, viewOf([skyEntry('com.example.plugin')]));
    service.loads.single.answer(title);
    await pumpEventQueue();
    return page;
  }

  List<String> asked() => [
    for (final call in aniZip.calls)
      if (call.uri.host == 'api.ani.zip') call.uri.query,
  ];

  List<String> shown(HeldPage page) {
    final names = page.container.read(page.key.names);
    return [for (final it in page.shelf!.episodes) names.of(it).name];
  }

  const named = ['Name 1', 'Name 2', 'Name 3'];
  const bare = ['Episode 1', 'Episode 2', 'Episode 3'];

  test("ani.zip is asked once, by AniList's id, and the page keeps the "
      'episodes as they came', () async {
    aniZip.enqueue(_answer());
    final title = _show();
    final page = await open(title);
    expect(asked(), ['anilist_id=7']);
    expect(shown(page), named);
    expect(page.shelf!.episodes, title.item.episodes);
    expect(page.shelf!.episodes.first, same(title.item.episodes!.first));

    page.cover();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(asked(), hasLength(1));
    expect(shown(page), named);
  });

  test("or by MyAnimeList's, where that is all that came", () async {
    aniZip.enqueue(_answer());
    final page = await open(_show(ids: {'mal': '9'}));
    expect(asked(), ['mal_id=9']);
    expect(shown(page), named);
  });

  test('a failure leaves them as they came, and is not asked again', () async {
    aniZip.enqueue(ScriptedAnswer.json(const {}, status: 500));
    final page = await open(_show());
    page.cover();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(asked(), hasLength(1));
    expect(shown(page), bare);
  });

  test('nobody is asked where nothing is missing, without an id, of a film, or '
      'of a title for adults, or of an extension that brings them or has not '
      'said', () async {
    Future<void> expectNone(
      LoadedTitle title,
      String reason, {
      AdultCheck? adultCheck,
    }) async {
      final page = await open(title, adultCheck: adultCheck);
      expect(asked(), isEmpty, reason: reason);
      page.close();
    }

    await expectNone(
      _show(
        episodes: [
          for (final episode in episodesOf(3))
            episode.withFound(name: 'Own', posterUrl: 'https://site.test/p'),
        ],
      ),
      'nothing is missing',
    );
    await expectNone(_show(ids: null), 'no id');
    await expectNone(_show(ids: {'mal': '0', 'anilist': 'x'}), 'no real id');
    await expectNone(_show(episodes: episodesOf(1)), 'a film');
    final anime = _show();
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
  });

  group('the player', () {
    Future<PlayerLaunch> play(HeldPage page, LoadedTitle title, int at) async {
      await page.launch.playProvider(
        SourcesRequest(title: title, episode: title.item.episodes![at]),
        prompts: const NoPrompts(),
      );
      return navigator.launches.last;
    }

    test('is handed them, with every address as it was', () async {
      aniZip.enqueue(_answer());
      final title = _show();
      final launch = await play(await open(title), title, 1);
      expect(launch.episode!.name, 'Name 2');
      expect(launch.episode!.posterUrl, 'https://art.test/2.jpg');
      expect(launch.videoUrl, title.item.episodes![1].url);
      expect([for (final it in launch.item.episodes!) it.name], named);
      expect(launch.item.episodes, title.item.episodes);
    });

    test('but what is saved goes as it was sent: its file can be known by that '
        'name', () async {
      aniZip.enqueue(_answer());
      final title = _show();
      final page = await open(title);
      downloads.put(
        DownloadId.of(title.item, title.item.episodes![1]),
        const DownloadState(phase: DownloadPhase.done),
      );
      await pumpEventQueue();
      final launch = await play(page, title, 1);
      expect(launch.episode!.name, 'Episode 2');
      expect(
        [for (final it in launch.item.episodes!) it.name],
        ['Name 1', 'Episode 2', 'Name 3'],
      );
    });

    test('gets the title itself where nothing was found', () async {
      aniZip.enqueue(_answer(count: 9));
      final title = _show();
      final launch = await play(await open(title), title, 0);
      expect(launch.item, same(title.item));
    });
  });
}
