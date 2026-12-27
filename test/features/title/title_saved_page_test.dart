// A title's page without a network: it shows the title as its downloads kept it,
// plays what is saved and asks nobody, until the title itself is here. What the
// downloads keep of a title is saved_title_test.dart's. Every address is synthetic.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline, episodeMarkKey;
import 'package:sky_extensions/sky_extensions.dart' show ExtensionTimedOut;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_title_downloads.dart';
import 'support/page_support.dart' show tmdbSeries;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart'
    show pageStateOf, pluginEntry, shelfOf;
import 'support/watch_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _play = 'title-play';
const _retry = 'title-retry';
const _file = '/media/Shows/saved.mkv';

final _tooSlow = ExtensionTimedOut(
  pluginEntry.plugin,
  const Duration(seconds: 30),
);

final _l10n = AppLocalizationsEn();
final _offline = find.text(_l10n.titleOfflineSaved);

/// Two seasons, of four episodes and of three.
final _series = skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: [...episodesOf(4), ...episodesOf(3, season: 2)],
);
final _ofTmdb = tmdbSeries(seasons: const [1, 2]);
final _film = skyLoaded(episodes: episodesOf(1));

/// The downloads that kept [loaded] with [saved] of it finished, or the film.
/// TMDB's series lists nothing itself.
FakeTitleDownloads _keeping(LoadedTitle loaded, [List<Episode>? saved]) {
  final item = playedItemOf(loaded);
  final downloads = FakeTitleDownloads()
    ..keep(
      item,
      episodes: item.episodes == null ? saved ?? const [] : const [],
    );
  for (final episode in saved ?? const <Episode?>[null]) {
    downloads.save(
      DownloadId.of(item, episode),
      const DownloadedCopy(path: _file),
    );
  }
  return downloads;
}

/// The third and the first of the second season.
final _saved = [_series.item.episodes![2], _series.item.episodes![4]];

/// Opens [loaded]'s page on a device without a network.
Future<OpenPage> _openOffline(
  WidgetTester tester,
  LoadedTitle loaded,
  TitleDownloads downloads, {
  FormFactorPreset preset = _phone,
  FakeHistory? history,
  FakeMarks? marks,
  List<SearchableProvider>? providers,
  bool autoPlay = false,
}) async {
  final page = await openTitle(
    tester,
    loaded,
    preset: preset,
    history: history,
    stores: marks == null
        ? null
        : (history: history ?? FakeHistory(), marks: marks),
    downloads: downloads,
    views: providers == null ? null : Stream.value(viewOf(providers)),
    autoPlay: autoPlay,
    prepare: (page) {
      page.network.say(isUp: false);
      page.calls.switchOn(scrapers: 1, addons: 1);
    },
  );
  await _show(tester);
  return page;
}

Future<void> _show(WidgetTester tester) async {
  await letLand(tester);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

/// Puts the focus on [stop].
Future<void> _focus(WidgetTester tester, String stop) async {
  final page = tester.element(findStop(_play));
  FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), stop);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expectFocus(stop);
}

/// Why the title stands in as it was saved. The page has to show one that does.
TitleViewState _insteadOn(WidgetTester tester) {
  final TitleLoaded(:title, :instead) = pageStateOf(tester) as TitleLoaded;
  expect(title.origin, isA<SavedOrigin>());
  return instead!;
}

/// Nobody was asked for anything about the title but the title itself.
void _expectNobodyAsked(OpenPage page) {
  final OpenPage(:service, :calls, :own, :sources) = page;
  expect(calls.scopes, isEmpty, reason: 'links');
  expect(own.asks, isEmpty, reason: "links of the title's own add-on");
  expect(sources.searches, isEmpty, reason: 'providers that have it');
  expect(service.additions, isEmpty, reason: 'what TMDB adds');
  expect(service.trailerLoads, isEmpty, reason: 'trailers');
  expect(service.scoreLoads, isEmpty, reason: 'scores');
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [_phone, _tv]) {
    group('on a ${preset.name}', () {
      testWidgets('a series shows its saved episodes at once, says why, and '
          'asks nobody', (tester) async {
        final page = await _openOffline(
          tester,
          _series,
          _keeping(_series, _saved),
          preset: preset,
        );
        expect(page.service.loads.single.answered, isFalse);
        expect(_insteadOn(tester), isA<TitleFailed>());
        expect(_offline, findsOneWidget);
        expect(findStop(_play), findsOneWidget);
        expect(findStop(_retry), findsOneWidget);
        for (final asks in [
          'title-find-streams',
          'title-sources-extensions',
          'title-trailer',
          'title-download',
        ]) {
          expect(findStop(asks, skipOffstage: false), findsNothing);
        }
        expect(shelfOf(tester).seasons, [1, 2]);
        expect([for (final it in shelfOf(tester).episodes) it.episode], [3]);
        _expectNobodyAsked(page);
      });

      testWidgets('Play and an episode play the file, by the addresses that '
          'the title itself has', (tester) async {
        final page = await _openOffline(
          tester,
          _series,
          _keeping(_series, _saved),
          preset: preset,
        );
        if (!preset.isTv) await makeTall(tester);
        Future<PlayerLaunch> played(String stop) async {
          if (preset.isTv) {
            await _focus(tester, stop);
            await press(tester, 'O');
          } else {
            await tester.tap(findStop(stop));
          }
          await _show(tester);
          return page.navigator.launches.removeLast();
        }

        for (final stop in [_play, 'title-episode-1-3']) {
          final launch = await played(stop);
          expect(launch.preloadedStreams!.single.url, _file, reason: stop);
          expect(launch.videoUrl, _saved.first.url, reason: stop);
          expect(launch.episode!.url, _saved.first.url, reason: stop);
          expect(launch.item.url, _series.item.url, reason: stop);
        }
        _expectNobodyAsked(page);
      });

      testWidgets('once the network is back the title loads behind it, and '
          'comes in its place', (tester) async {
        final page = await _openOffline(
          tester,
          _series,
          _keeping(_series, _saved),
          preset: preset,
        );
        if (preset.isTv) await _focus(tester, 'title-episode-1-3');
        page.service.loads.single.fail(_tooSlow);
        await _show(tester);
        expect(_insteadOn(tester), isA<TitleFailed>());
        expect(page.service.loads, hasLength(1));

        page.network.say(isUp: true);
        await _show(tester);
        expect(page.service.loads, hasLength(2));
        expect(_insteadOn(tester), isA<TitleLoading>());
        expect(_offline, findsNothing);
        expect(find.text(_l10n.loading), findsOneWidget);
        expect(findStop(_play), findsOneWidget);

        page.service.loads.last.answer(_series);
        // Nothing goes and comes back while that is read which the title needs.
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(findStop(_play), findsOneWidget, reason: 'frame $frame');
          expect(
            findStop('title-episode-1-3'),
            findsOneWidget,
            reason: 'frame $frame',
          );
        }
        await _show(tester);
        final TitleLoaded(:title, :instead) =
            pageStateOf(tester) as TitleLoaded;
        expect(instead, isNull);
        expect(title.origin, isA<ProviderOrigin>());
        expect(find.text(_l10n.loading), findsNothing);
        expect(shelfOf(tester).episodes, hasLength(4));
        if (preset.isTv) expectFocus('title-episode-1-3');
      });
    });
  }

  testWidgets('a load that fails with a network leaves it there, and says why; '
      'Retry loads again', (tester) async {
    final page = await _openOffline(tester, _series, _keeping(_series, _saved));
    page.service.loads.single.fail(_tooSlow);
    page.network.say(isUp: true);
    await _show(tester);
    page.service.loads.last.fail(_tooSlow);
    await _show(tester);
    expect(
      _insteadOn(tester),
      isA<TitleFailed>().having((it) => it.isOffline, 'isOffline', isFalse),
    );
    expect(_offline, findsNothing);
    expect(findStop('title-episode-1-3'), findsOneWidget);
    final before = page.service.loads.length;
    await tester.tap(findStop(_retry));
    await _show(tester);
    expect(page.service.loads, hasLength(before + 1));
    expect(_insteadOn(tester), isA<TitleLoading>());
  });

  testWidgets('the season that was opened stays open when the title comes', (
    tester,
  ) async {
    final page = await _openOffline(tester, _series, _keeping(_series, _saved));
    await tester.tap(findStop('title-season-2'));
    await _show(tester);
    expect([for (final it in shelfOf(tester).episodes) it.episode], [1]);
    page.service.loads.single.answer(_series);
    await _show(tester);
    expect(shelfOf(tester).season, 2);
    expect(shelfOf(tester).episodes, hasLength(3));
  });

  testWidgets("of a TMDB series it is asked for then, where it isn't here", (
    tester,
  ) async {
    final (one, two) = (
      tmdbEpisodesAt(1001, 1, 3)[1],
      tmdbEpisodesAt(1001, 2, 1).single,
    );
    final page = await _openOffline(
      tester,
      _ofTmdb,
      _keeping(_ofTmdb, [one, two]),
      history: FakeHistory(row: rowOf(_ofTmdb.item.url, one)),
    );
    await tester.tap(findStop('title-season-2'));
    await _show(tester);
    page.service.loads.single.answer(_ofTmdb);
    await _show(tester);
    final asked = [
      for (final it in page.service.episodeLoads)
        if (it.season == 2 && !it.scope.isCancelled) it,
    ];
    asked.single.answer(tmdbEpisodesAt(1001, 2, 5));
    await _show(tester);
    expect(shelfOf(tester).season, 2);
    expect(shelfOf(tester).episodes, hasLength(5));
  });

  testWidgets('the title opens where its marks say, and not where those of the '
      'saved ones did', (tester) async {
    final episodes = _series.item.episodes!;
    final page = await _openOffline(
      tester,
      _series,
      _keeping(_series, _saved),
      marks: FakeMarks({
        for (final it in episodes.take(5))
          episodeMarkKey(_series.item.url, it): (watched: true, atMs: 1000),
      }),
    );
    expect(shelfOf(tester).seasons, [1, 2]);
    page.service.loads.single.answer(_series);
    await _show(tester);
    expect(shelfOf(tester).season, 2);
    expect(shelfOf(tester).episodes, hasLength(3));
  });

  for (final byItself in [true, false]) {
    final how = byItself
        ? 'a page that opens to play'
        : 'a press while it loads';
    testWidgets('$how plays what the history names, and nothing else', (
      tester,
    ) async {
      final [_, second, third, ...] = _series.item.episodes!;
      for (final (named, plays) in [(second, false), (third, true)]) {
        final looked = Completer<void>();
        final page = await _openOffline(
          tester,
          _series,
          _keeping(_series, _saved)..keeping = looked.future,
          history: FakeHistory(row: rowOf(_series.item.url, named)),
          autoPlay: byItself,
        );
        if (!byItself) await tester.tap(findStop(_play));
        await _show(tester);
        expect(find.text(_l10n.titleOpening), findsOneWidget);
        looked.complete();
        await _show(tester);
        expect(_insteadOn(tester), isNotNull);
        expect(find.text(_l10n.titleOpening), findsNothing);
        expect(
          [for (final it in page.navigator.launches) it.videoUrl],
          [if (plays) third.url],
          reason: 'the history names ${named.episode}',
        );
        if (plays) continue;
        // Now that it says what it plays, it does.
        await tester.tap(findStop(_play));
        await _show(tester);
        expect(page.navigator.launches.single.videoUrl, third.url);
      }
    });
  }

  testWidgets('who else has a TMDB title is asked once it is here, and nobody '
      'before', (tester) async {
    final film = tmdbLoaded();
    final alpha = skyEntry('alpha');
    final page = await _openOffline(
      tester,
      film,
      _keeping(film),
      providers: [alpha],
    );
    final searches = page.sources.searches;
    expect(searches.where((it) => !it.scope.isCancelled), isEmpty);
    final before = searches.length;
    page.service.loads.single.answer(film);
    await _show(tester);
    expect(searches, hasLength(greaterThan(before)));
    expect(searches.last.provider.id, alpha.id);
    expect(searches.last.scope.isCancelled, isFalse);
  });

  testWidgets("a TMDB series lists what is saved, by the history's addresses", (
    tester,
  ) async {
    final saved = [
      tmdbEpisodesAt(1001, 1, 3)[1],
      tmdbEpisodesAt(1001, 2, 1).single,
    ];
    final page = await _openOffline(tester, _ofTmdb, _keeping(_ofTmdb, saved));
    page.service.loads.single.fail(const TmdbOffline());
    await _show(tester);
    expect(_offline, findsOneWidget);
    expect(shelfOf(tester).seasons, [1, 2]);
    expect(shelfOf(tester).episodes.single.url, tmdbEpisodeKey(1001, 1, 2));
    await tester.tap(findStop(_play));
    await _show(tester);
    final launch = page.navigator.launches.single;
    expect(launch.preloadedStreams!.single.url, _file);
    expect(launch.videoUrl, tmdbEpisodeKey(1001, 1, 2));
    expect(launch.item.url, tmdbTitleKey(TmdbKind.tv, 1001));
    _expectNobodyAsked(page);
  });

  for (final (name, film) in [
    ("a provider's", _film),
    ("TMDB's", tmdbLoaded()),
    ('a Stremio', stremioLoaded()),
  ]) {
    testWidgets('$name film plays, with no list and nobody asked', (
      tester,
    ) async {
      final page = await _openOffline(tester, film, _keeping(film));
      expect(_offline, findsOneWidget);
      await tester.tap(findStop(_play));
      await _show(tester);
      final launch = page.navigator.launches.single;
      expect(launch.preloadedStreams!.single.url, _file);
      expect(launch.episode, isNull);
      expect(launch.item.url, film.item.url);
      _expectNobodyAsked(page);
    });
  }

  testWidgets("a file that can't be had says so, and nobody is asked instead", (
    tester,
  ) async {
    final downloads = _keeping(_series, _saved);
    final page = await _openOffline(tester, _series, downloads);
    for (final state in [
      const DownloadState(phase: DownloadPhase.done),
      null,
    ]) {
      // On a card that is out, then deleted while the page stands there.
      for (final episode in _saved) {
        downloads.put(DownloadId.of(_series.item, episode), state);
      }
      await _show(tester);
      await tester.tap(findStop(_play));
      await _show(tester);
      expect(find.text(_l10n.titleCopyOutOfReach), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    }
    expect(page.navigator.launches, isEmpty);
    _expectNobodyAsked(page);
  });

  testWidgets('a title that nothing is saved of says that it is offline', (
    tester,
  ) async {
    final downloads = FakeTitleDownloads();
    final page = await _openOffline(tester, _series, downloads);
    page.service.loads.single.fail(_tooSlow);
    await _show(tester);
    expect(
      pageStateOf(tester),
      isA<TitleFailed>().having((it) => it.isOffline, 'isOffline', isTrue),
    );
    expect(_offline, findsNothing);
    expect(findStop('title-downloads'), findsOneWidget);
  });

  testWidgets('with a network nobody looks for what is saved', (tester) async {
    final downloads = _keeping(_series, _saved);
    final page = await openTitle(tester, _series, downloads: downloads);
    await page.land();
    expect(downloads.keptAsked, 0);
    expect(shelfOf(tester).episodes, hasLength(4));
  });

  testWidgets('a title that came while its downloads were looked for stays', (
    tester,
  ) async {
    final slow = Completer<void>();
    final downloads = _keeping(_series, _saved)..keeping = slow.future;
    final page = await _openOffline(tester, _series, downloads);
    page.service.loads.single.answer(_series);
    await _show(tester);
    slow.complete();
    await _show(tester);
    final TitleLoaded(:title, :instead) = pageStateOf(tester) as TitleLoaded;
    expect(title.origin, isA<ProviderOrigin>());
    expect(instead, isNull);
  });
}
