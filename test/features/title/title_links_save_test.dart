// Plan 4E (Task 4E-9; 4E-R6 and R9): Download on the page of a title that no
// provider gave. It is there while somebody is on who finds the title's links,
// opens the sources panel for saving, and a link taken there shows on the control.
// The panel that opens for playing has the same downloads.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfMenuRow;
import 'package:sky_extensions/sky_extensions.dart'
    show
        NuvioRunOutcome,
        NuvioStreamsProgress,
        StremioQueryOutcome,
        StremioStreamsProgress,
        StremioVideo;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_title_downloads.dart';
import 'support/download_support.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_view_support.dart';
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

final _panel = find.byType(SourceList);

/// A scraper's links land: a file, and a torrent. No add-on has any.
Future<void> _links(OpenPage page) async {
  final tester = page.tester;
  await tester.pump();
  await tester.pump();
  for (final addons in page.calls.stremioCalls) {
    if (addons.listened) await addons.close();
  }
  final call = page.calls.nuvioCalls.last;
  call.send(
    NuvioStreamsProgress(
      statuses: [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
      streams: [
        nuvioStream(scraperOne, 'https://cdn.test/k3y/film.mkv'),
        nuvioStream(scraperOne, 'magnet:?xt=urn:btih:${'b' * 40}'),
      ],
      isLoading: false,
    ),
  );
  await call.close();
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Takes the one link that can be saved, and lets the panel go.
Future<void> _take(OpenPage page) async {
  final tester = page.tester;
  final card = tester.widget<SourceCard>(find.byType(SourceCard));
  await tester.tap(findStop('sources.${card.row.id}'));
  await _leave(tester);
}

/// Lets a dialog and the panel under it go, one after the other.
Future<void> _leave(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets a toast go.
Future<void> _quiet(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 10));

void main() {
  setUpAll(loadAppTestFonts);

  for (final (name, loaded) in [
    ('TMDB', tmdbLoaded()),
    ('Stremio', stremioLoaded(moviedbId: 157336)),
  ]) {
    testWidgets('a film of $name: Download opens the links that can be saved, '
        'and shows the one that was taken', (tester) async {
      final downloads = FakeTitleDownloads();
      final page = await openTitle(
        tester,
        loaded,
        window: const Size(390, 2400),
        downloads: downloads,
        prepare: findsLinks,
      );
      await page.land();
      expect(find.widgetWithText(NfButton, 'Download'), findsOneWidget);
      await tester.tap(findStop(titleDownloadStop));
      await _links(page);
      expect(_panel, findsOneWidget);
      expect(find.byType(SourceCard), findsOneWidget);
      expect(find.text("1 source, 1 can't be saved"), findsOneWidget);
      await _take(page);
      expect(_panel, findsNothing);
      final request = downloads.requests.single;
      expect(request.link!.url, 'https://cdn.test/k3y/film.mkv');
      expect(request.item.title, loaded.item.title);
      expect(page.navigator.launches, isEmpty);
      expect(find.widgetWithText(NfButton, 'Queued'), findsOneWidget);
      await _quiet(tester);
    });
  }

  for (final fromAddon in [true, false]) {
    final whose = fromAddon ? "an add-on's" : "a scraper's";
    testWidgets('$whose link of a series is saved with '
        '${fromAddon ? 'that add-on, whom' : 'no add-on;'} the player asks for '
        'the next episode', (tester) async {
      final series = stremioLoaded(
        type: 'series',
        moviedbId: 1396,
        videos: const [
          StremioVideo(id: 'tt1:1:1', title: 'One', season: 1, episode: 1),
          StremioVideo(id: 'tt1:1:2', title: 'Two', season: 1, episode: 2),
        ],
      );
      final downloads = FakeTitleDownloads();
      final page = await openTitle(
        tester,
        series,
        window: const Size(390, 2400),
        downloads: downloads,
        prepare: (page) => page.calls.switchOn(
          addons: fromAddon ? 1 : 0,
          scrapers: fromAddon ? 0 : 1,
        ),
      );
      await page.land();
      await letLand(tester);
      await tester.tap(downloadButton(1));
      if (fromAddon) {
        await tester.pump();
        await tester.pump();
        final call = page.calls.stremioCalls.last;
        call.send(
          StremioStreamsProgress(
            statuses: [stremioStatus(addonA, StremioQueryOutcome.links)],
            streams: [stremioStream(addonA, 'https://cdn.test/a.mkv')],
            ids: const ['tt1:1:1'],
            isLoading: false,
          ),
        );
        await call.close();
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      } else {
        await _links(page);
      }
      await _take(page);
      final item = downloads.requests.single.item;
      expect(item.streamAddonUrl, fromAddon ? addonA.id.id : isNull);
      // It is found again by the title as the page has it, without one.
      final episode = series.item.episodes!.first;
      expect(
        DownloadId.of(item, episode),
        DownloadId.of(playedItemOf(series), episode),
      );
      await _quiet(tester);
    });
  }

  testWidgets('with nobody on who finds links there is no Download', (
    tester,
  ) async {
    final page = await openTitle(
      tester,
      tmdbLoaded(),
      window: const Size(390, 2400),
      downloads: FakeTitleDownloads(),
      prepare: (page) => page.calls.switchOn(),
    );
    await page.land();
    expect(findStop(titleDownloadStop), findsNothing);
  });

  testWidgets(
    "a series of TMDB: an episode's own, on its card and in its menu, "
    'saves that episode',
    (tester) async {
      final downloads = FakeTitleDownloads();
      final loaded = tmdbSeries();
      final episodes = tmdbEpisodesAt(1001, 1, 3);
      final page = await openTitle(
        tester,
        loaded,
        window: const Size(390, 2400),
        downloads: downloads,
        prepare: findsLinks,
      );
      await page.land();
      page.service.episodeLoads.single.answer(episodes);
      await letLand(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(downloadButton(2));
      await _links(page);
      await _take(page);
      expect(downloads.requests.single.episode, episodes[1]);
      await _quiet(tester);
      await tester.longPress(findStop('title-episode-1-3'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.widgetWithText(NfMenuRow, 'Download'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('one that failed is begun anew from "Select another source"', (
    tester,
  ) async {
    final loaded = tmdbLoaded();
    final downloads = FakeTitleDownloads()
      ..put(
        DownloadId.of(playedItemOf(loaded)),
        const DownloadState(
          phase: DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
        ),
      );
    final page = await openTitle(
      tester,
      loaded,
      window: const Size(390, 2400),
      downloads: downloads,
      prepare: findsLinks,
    );
    await page.land();
    await tester.tap(findStop(titleDownloadStop));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text(_l10n.selectAnotherSource));
    await tester.pump(const Duration(milliseconds: 600));
    await _links(page);
    await _take(page);
    expect(downloads.requests, hasLength(1));
    expect(find.widgetWithText(NfButton, 'Queued'), findsOneWidget);
    await _quiet(tester);
  });

  testWidgets('the panel that opens for playing plays what is saved from its '
      'dialog, and has gone by then', (tester) async {
    final loaded = tmdbLoaded();
    final downloads = FakeTitleDownloads();
    final page = await openTitle(
      tester,
      loaded,
      window: const Size(390, 2400),
      preset: FormFactorPreset.phonePortrait,
      downloads: downloads,
      prepare: findsLinks,
    );
    await page.land();
    // The links open for playing, and the film is saved meanwhile.
    await tester.tap(findStop('title-find-streams'));
    await _links(page);
    expect(_panel, findsOneWidget);
    downloads.save(
      DownloadId.of(playedItemOf(loaded)),
      const DownloadedCopy(path: '/films/one.mkv'),
    );
    await letLand(tester);
    expect(find.textContaining('Downloaded'), findsWidgets);
    final card = tester
        .widgetList<SourceCard>(find.byType(SourceCard))
        .firstWhere((card) => card.row.download == SourceDownload.offered);
    await tester.tap(findStop('sources.${card.row.id}.download'));
    // It takes no press for half a second after it has come up.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(findStop('alert.play'));
    await _leave(tester);
    expect(_panel, findsNothing);
    expect(
      page.navigator.launches.single.preloadedStreams!.single.url,
      '/films/one.mkv',
    );
  });
}
