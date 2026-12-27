// The download control of a title's page (plan 4E, Task 4E-6): what it shows and
// says in each state on a card, in a title's own buttons and in the menu, where
// there is none, what a tick costs, that nothing moves, and where the focus goes
// from it. What the page knows of its downloads is title_download_test.dart's.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/download_press.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/download_control.dart';
import 'package:skystream/features/title/presentation/episode_card.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleSelectStop;
import 'package:skystream/features/title/presentation/title_page_tv.dart'
    show titleForgetStop;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/app_golden.dart';
import '../../support/builds.dart';
import 'support/download_support.dart';
import 'support/page_support.dart' show tmdbSeries;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// So tall that three cards are built.
const _tall = Size(390, 1600);

LoadedTitle _series([int count = 3]) => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: episodesOf(count),
);

LoadedTitle _film() => skyLoaded(episodes: episodesOf(1));

String _card(int n) => 'title-episode-1-$n';

/// The page of [loaded], landed, and what was pressed on it. What turns goes on
/// turning, so it isn't waited for.
Future<({OpenPage page, List<DownloadPress> pressed})> _open(
  WidgetTester tester,
  LoadedTitle loaded, {
  TitleDownloads? downloads,
  FormFactorPreset? preset,
  Size? window = _tall,
  double textScale = 1,
  bool reduceMotion = false,
  Locale? locale,
  FakeHistory? history,
  List<Episode>? season,
}) async {
  final pressed = <DownloadPress>[];
  final page = await openTitle(
    tester,
    loaded,
    downloads: downloads,
    onDownload: (_, press) => pressed.add(press),
    preset: preset,
    window: preset == FormFactorPreset.tv ? null : window,
    textScale: textScale,
    reduceMotion: reduceMotion,
    locale: locale,
    history: history,
  );
  await page.land();
  if (season != null) {
    makeRoomForSources(tester, textScale: textScale);
    page.service.episodeLoads.single.answer(season);
    await letLand(tester);
  }
  await _rest(tester);
  return (page: page, pressed: pressed);
}

/// Lets what moves come to rest, but for a ring that turns.
Future<void> _rest(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Another page over this one, there at once.
Future<void> _cover(WidgetTester tester) async {
  unawaited(
    Navigator.of(tester.element(find.byType(TitleScreen))).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const SizedBox.expand(),
      ),
    ),
  );
  await _rest(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  group('each state', () {
    testWidgets('on a card, and a press on it presses nothing else', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final downloads = HeardDownloads();
      final series = _series();
      final first = series.item.episodes!.first;
      final (:page, :pressed) = await _open(
        tester,
        series,
        downloads: downloads,
      );
      for (final (:state, :icon, :ring, word: _, :name, :spoken)
          in downloadCases) {
        downloads.put(series, first, state);
        await _rest(tester);
        final button = tester.widget<NfIconButton>(downloadButton(1));
        expect((button.icon, button.ring), (icon, ring), reason: name);
        expect(button.tooltip, name);
        expect(find.bySemanticsLabel('$spoken, S1 E1'), findsOneWidget);
        expect(
          tester.widget<NfIconButton>(downloadButton(2)).icon,
          NfIcons.download,
        );

        await tester.tap(downloadButton(1));
        await _rest(tester);
        expect(pressed.last.page.target, targetOf(series).target);
        expect(
          (pressed.last.episode, pressed.last.state),
          (first, state),
          reason: name,
        );
      }
      expect(pressed, hasLength(downloadCases.length));
      expect(page.navigator.launches, isEmpty);
      expect(find.byType(NfMenuRow), findsNothing);
      semantics.dispose();
    });

    testWidgets('among a film\'s own buttons', (tester) async {
      final downloads = HeardDownloads();
      final film = _film();
      final entry = film.item.episodes!.single;
      final (:page, :pressed) = await _open(tester, film, downloads: downloads);
      final place = tester.getRect(findStop(titleDownloadStop));
      for (final (:state, :icon, :ring, :word, :name, :spoken)
          in downloadCases) {
        downloads.put(film, entry, state);
        await _rest(tester);
        final button = tester.widget<NfButton>(
          find.byWidgetPredicate(
            (it) => it is NfButton && it.stopId == titleDownloadStop,
          ),
        );
        expect(
          (button.icon, button.ring, button.label, button.semanticLabel),
          (icon, ring, word, spoken),
          reason: name,
        );
        expect(tester.getRect(findStop(titleDownloadStop)), place);
        await tester.tap(findStop(titleDownloadStop));
        await _rest(tester);
        expect((pressed.last.episode, pressed.last.state), (entry, state));
      }
      expect(page.navigator.launches, isEmpty);
    });

    testWidgets("in an episode's menu, which does what the control does", (
      tester,
    ) async {
      final downloads = HeardDownloads();
      final series = _series();
      final first = series.item.episodes!.first;
      final (page: _, :pressed) = await _open(
        tester,
        series,
        downloads: downloads,
      );
      for (final (:state, :icon, ring: _, word: _, :name, spoken: _)
          in downloadCases) {
        downloads.put(series, first, state);
        await _rest(tester);
        await tester.longPress(findStop(_card(1)));
        await _rest(tester);
        final row = find.widgetWithText(NfMenuRow, name);
        expect(
          find.descendant(of: row, matching: find.byIcon(icon)),
          findsOneWidget,
          reason: name,
        );
        await tester.tap(row);
        await _rest(tester);
        expect((pressed.last.episode, pressed.last.state), (first, state));
      }
      expect(pressed, hasLength(downloadCases.length));
    });
  });

  group('there is none', () {
    testWidgets(
      'without downloads: no control, no room for it, and no entry in '
      'the menu',
      (tester) async {
        await _open(tester, _series());
        expect(find.byType(EpisodeDownload), findsNothing);
        expect(tester.widget<EpisodeCard>(cardWith(1)).end, isNull);
        await tester.longPress(findStop(_card(1)));
        await _rest(tester);
        expect(find.byType(NfMenuRow), findsWidgets);
        expect(find.widgetWithText(NfMenuRow, 'Download'), findsNothing);
        await _open(tester, _film());
        expect(findStop('title-play'), findsOneWidget);
        expect(find.byType(TitleDownloadButton), findsNothing);
      },
    );

    testWidgets('on a live channel, before a title is out, and for an episode '
        'to come', (tester) async {
      final downloads = HeardDownloads();
      await _open(
        tester,
        skyLoaded(
          type: MultimediaContentType.livestream,
          episodes: episodesOf(1),
        ),
        downloads: downloads,
      );
      expect(find.byType(TitleDownloadButton), findsNothing);
      final series = _series();
      await _open(
        tester,
        LoadedTitle(series.item.copyWith(comingSoon: true), series.origin),
        downloads: downloads,
      );
      expect(find.byType(EpisodeDownload), findsNothing);
      // Each page has asked once, as it opened, whether anything of its title is
      // saved, and nobody goes on listening.
      expect(downloads.asked, hasLength(2));
      expect(downloads.listening, 0);

      await _open(
        tester,
        skyLoaded(
          type: MultimediaContentType.series,
          episodes: [
            ...episodesOf(2),
            Episode(
              name: 'Episode 3',
              url: 'https://site.test/3',
              season: 1,
              episode: 3,
              airDate: '2999-01-01',
            ),
          ],
        ),
        downloads: downloads,
      );
      expect(downloadButton(2), findsOneWidget);
      expect(downloadOf(3), findsOneWidget);
      expect(downloadButton(3), findsNothing);
    });

    testWidgets('while episodes are selected: a tick stands for it', (
      tester,
    ) async {
      final downloads = HeardDownloads();
      final series = _series();
      downloads.put(series, series.item.episodes!.first, runningAt(.3));
      final (page: _, :pressed) = await _open(
        tester,
        series,
        downloads: downloads,
      );
      expect(find.byType(NfDownloadRing), findsOneWidget);
      await tester.tap(findStop(titleSelectStop));
      await _rest(tester);
      expect(downloadButton(1), findsNothing);
      expect(find.byType(NfDownloadRing), findsNothing);
      // Where it stood is the card's now.
      await tester.tapAt(
        tester.getTopRight(cardWith(1)) + const Offset(-20, 20),
      );
      await _rest(tester);
      expect(tester.widget<EpisodeCard>(cardWith(1)).look.isTicked, isTrue);
      expect(pressed, isEmpty);
    });
  });

  group('a title of TMDB, with both systems off,', () {
    testWidgets('shows a film\'s download while there is one', (tester) async {
      final downloads = HeardDownloads();
      final film = tmdbLoaded();
      final (page: _, :pressed) = await _open(
        tester,
        film,
        downloads: downloads,
      );
      expect(find.byType(TitleDownloadButton), findsNothing);
      for (final (state, word) in [
        (runningAt(.4), '40%'),
        (
          const DownloadState(
            phase: DownloadPhase.failed,
            problem: DownloadProblem.noNetwork,
          ),
          'Failed',
        ),
        (savedOne, 'Downloaded'),
      ]) {
        downloads.put(film, null, state);
        await _rest(tester);
        expect(find.widgetWithText(NfButton, word), findsOneWidget);
        await tester.tap(findStop(titleDownloadStop));
        await _rest(tester);
        expect((pressed.last.episode, pressed.last.state), (null, state));
      }
      downloads.put(film, null, null);
      await _rest(tester);
      expect(find.byType(TitleDownloadButton), findsNothing);
    });

    testWidgets('has it beside Bookmark, with no gap for a trailer that there '
        'isn\'t', (tester) async {
      final film = tmdbLoaded();
      final downloads = HeardDownloads()..put(film, null, savedOne);
      await _open(
        tester,
        film,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      expect(findStop('title-trailer'), findsNothing);
      expect(
        tester.getRect(findStop(titleDownloadStop)).left -
            tester.getRect(findStop('title-menu')).right,
        12,
      );
    });

    testWidgets('has it before a trailer, and after one that was there first', (
      tester,
    ) async {
      final bare = tmdbLoaded();
      final film = LoadedTitle(
        bare.item,
        bare.origin,
        facts: const TitleFacts(
          source: TmdbSource(),
          trailers: [TitleTrailer('own', name: 'The trailer')],
        ),
      );
      final trailer = findStop('title-trailer');
      final download = findStop(titleDownloadStop);
      final downloads = HeardDownloads()..put(film, null, savedOne);
      await _open(
        tester,
        film,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      expect(
        tester.getRect(trailer).left,
        greaterThan(tester.getRect(download).right),
      );

      downloads.put(film, null, null);
      await _open(
        tester,
        film,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      expect(download, findsNothing);
      final before = tester.getRect(trailer);
      downloads.put(film, null, savedOne);
      await _rest(tester);
      expect(tester.getRect(trailer), before);
      expect(tester.getRect(download).left, greaterThan(before.right));
      // As they stand, also for the remote.
      for (final stop in ['title-bookmark', 'title-menu', 'title-trailer']) {
        await press(tester, 'R');
        expectFocus(stop);
      }
      await press(tester, 'R');
      expectFocus(titleDownloadStop);
    });

    testWidgets('has only its room on a film of AniList alone, after the '
        'trailer', (tester) async {
      final bare = aniListLoaded();
      final film = LoadedTitle(
        bare.item.copyWith(contentType: MultimediaContentType.movie),
        bare.origin,
        facts: const TitleFacts(
          source: AniListSource(),
          trailers: [TitleTrailer('own', name: 'The trailer')],
        ),
      );
      final page = await openTitle(
        tester,
        film,
        downloads: HeardDownloads(),
        preset: FormFactorPreset.tv,
        seed: seedOf(film, type: MultimediaContentType.movie),
        prepare: (page) {
          findsLinks(page);
          page.calls.hasTmdbKey = true;
        },
      );
      await page.land();
      await _rest(tester);
      expect(find.byType(TitleDownloadButton), findsOneWidget);
      expect(findStop(titleDownloadStop), findsNothing);
      expect(
        tester.getRect(findStop('title-trailer')).left -
            tester.getRect(findStop('title-menu')).right,
        12,
      );
    });

    testWidgets('shows an episode\'s on its card and in its menu alone', (
      tester,
    ) async {
      final downloads = HeardDownloads();
      final loaded = tmdbSeries();
      final episodes = tmdbEpisodesAt(1001, 1, 3);
      await _open(tester, loaded, downloads: downloads, season: episodes);
      expect(downloadOf(1), findsOneWidget);
      expect(find.byType(NfDownloadRing), findsNothing);
      expect(downloadButton(1), findsNothing);
      final before = tester.getRect(cardWith(2));
      downloads.put(loaded, episodes[1], runningAt(.4));
      await _rest(tester);
      expect(downloadButton(1), findsNothing);
      expect(downloadButton(2), findsOneWidget);
      expect(tester.getRect(cardWith(2)), before);
      for (final (n, matcher) in [(1, findsNothing), (2, findsOneWidget)]) {
        await tester.longPress(findStop(_card(n)));
        await _rest(tester);
        expect(find.widgetWithText(NfMenuRow, 'Downloading 40%'), matcher);
        await tester.tapAt(const Offset(4, 4));
        await _rest(tester);
        expect(find.byType(NfMenuRow), findsNothing);
      }
    });
  });

  group('nothing moves', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      testWidgets('the first frame with episodes says what is saved: '
          '${preset.name}', (tester) async {
        final downloads = HeardDownloads();
        final series = _series();
        downloads.put(series, series.item.episodes!.first, savedOne);
        final page = await openTitle(
          tester,
          series,
          downloads: downloads,
          preset: preset,
          window: preset == FormFactorPreset.tv ? null : _tall,
        );
        page.service.loads.single.answer(series);
        for (var i = 0; i < 60 && cardWith(1).evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 8));
        }
        expect(cardWith(1), findsOneWidget);
        expect(
          tester
              .widget<NfDownloadRing>(
                find.descendant(
                  of: downloadOf(1),
                  matching: find.byType(NfDownloadRing),
                ),
              )
              .icon,
          NfIcons.check,
        );
        await _rest(tester);
      });

      testWidgets('downloads that are told late come into their room: '
          '${preset.name}', (tester) async {
        final told = Completer<void>();
        final downloads = HeardDownloads(answers: told.future);
        final film = _film(), series = _series();
        for (final loaded in [film, series]) {
          downloads.put(loaded, loaded.item.episodes!.first, savedOne);
          await _open(
            tester,
            loaded,
            downloads: downloads,
            preset: preset,
            history: FakeHistory(
              row: rowOf(loaded.item.url, loaded.item.episodes!.first),
            ),
          );
          expect(find.byType(NfDownloadRing), findsNothing);
          final before = standing(tester);
          if (loaded == film) continue;
          told.complete();
          await _rest(tester);
          expect(find.byType(NfDownloadRing), findsWidgets);
          expectStill(tester, before, 'as the downloads are told');
        }
      });
    }

    testWidgets("nor in a film's own buttons", (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.tv,
      ]) {
        final told = Completer<void>();
        final film = _film();
        final downloads = HeardDownloads(answers: told.future)
          ..put(film, film.item.episodes!.single, savedOne);
        await _open(
          tester,
          film,
          downloads: downloads,
          preset: preset,
          window: preset == FormFactorPreset.phonePortrait ? _tall : null,
          history: FakeHistory(
            row: rowOf(film.item.url, film.item.episodes!.single),
          ),
        );
        expect(find.byType(TitleDownloadButton), findsOneWidget);
        expect(findStop(titleDownloadStop), findsNothing);
        final before = standing(tester);
        told.complete();
        await _rest(tester);
        expect(find.widgetWithText(NfButton, 'Downloaded'), findsOneWidget);
        expectStill(tester, before, 'as the download is told, ${preset.name}');
      }
    });
  });

  group('what it costs', () {
    testWidgets('a step that shows builds one control again, one that doesn\'t '
        'none, and a page at rest asks for no frame', (tester) async {
      final downloads = HeardDownloads();
      final series = _series();
      final [first, second, _] = series.item.episodes!;
      downloads
        ..put(series, first, runningAt(.3))
        ..put(series, second, runningAt(.3));
      await _open(tester, series, downloads: downloads);
      expect(find.byType(NfDownloadRing), findsNWidgets(2));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);

      final built = await builtBy(
        tester,
        () async => downloads.put(series, first, runningAt(.31)),
      );
      expect(built.whereType<EpisodeDownload>().map((it) => it.look.episode), [
        first,
      ]);
      expect(built.whereType<EpisodeCard>(), isEmpty);
      final still = await builtBy(
        tester,
        () async => downloads.put(series, first, runningAt(.314)),
      );
      expect(still.whereType<EpisodeDownload>(), isEmpty);
      expect(still.whereType<EpisodeCard>(), isEmpty);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets(
      'one that has not begun turns, but not where motion is reduced, '
      'nor under another page',
      (tester) async {
        final series = _series();
        final downloads = HeardDownloads()
          ..put(
            series,
            series.item.episodes!.first,
            const DownloadState(phase: DownloadPhase.starting),
          );
        await _open(tester, series, downloads: downloads);
        expect(tester.binding.transientCallbackCount, 1);
        await _cover(tester);
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.binding.hasScheduledFrame, isFalse);

        await _open(tester, series, downloads: downloads, reduceMotion: true);
        expect(find.byType(NfDownloadRing), findsOneWidget);
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets('a page under another draws and builds nothing for one that '
        'runs, and is right in its first frame back', (tester) async {
      final series = _series();
      final first = series.item.episodes!.first;
      final downloads = HeardDownloads()..put(series, first, runningAt(.1));
      await _open(tester, series, downloads: downloads);
      expect(downloads.listening, 1);
      await _cover(tester);
      expect(downloads.listening, 0);
      for (var step = 2; step < 6; step++) {
        final built = await builtBy(tester, () async {
          downloads.put(series, first, runningAt(step / 10));
          await tester.idle();
          expect(tester.binding.hasScheduledFrame, isFalse);
        });
        expect(built, isEmpty);
      }
      Navigator.of(
        tester.element(find.byType(TitleScreen, skipOffstage: false)),
      ).pop();
      await tester.pump();
      await tester.pump();
      expect(
        tester.widget<NfIconButton>(downloadButton(1)).tooltip,
        contains('50%'),
      );
      expect(downloads.listening, 1);
    });

    testWidgets('with 1,200 episodes and three that run, a step builds three '
        'controls, and it takes less than 2 ms to find them', (tester) async {
      final downloads = HeardDownloads();
      final series = _series(1200);
      final item = playedItemOf(series);
      final running = [
        for (final episode in series.item.episodes!.take(3))
          DownloadId.of(item, episode),
      ];
      void step(int percent) => downloads.tell({
        for (final id in running) id: runningAt(percent / 100),
      });

      await _open(tester, series, downloads: downloads);
      step(0);
      await tester.idle();
      await tester.pumpAndSettle();
      expect(find.byType(NfDownloadRing), findsNWidgets(3));

      final built = <Widget>[];
      final took = <Duration>[];
      debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
      try {
        for (var percent = 1; percent <= 40; percent++) {
          built.clear();
          final before = threadClock();
          step(percent);
          await tester.idle();
          final after = threadClock();
          if (before.thread == after.thread) took.add(after.used - before.used);
          await tester.pump();
          expect(built.whereType<EpisodeDownload>(), hasLength(3));
          expect(built.whereType<EpisodeCard>(), isEmpty);
        }
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      took.sort();
      printOnFailure('$took');
      expect(took, hasLength(greaterThan(20)));
      expect(took[took.length ~/ 2], lessThan(const Duration(milliseconds: 2)));
    });
  });

  group('how it stands', () {
    testWidgets(
      'at 320 dp with text twice as large, everything on the card has '
      'its place',
      (tester) async {
        final downloads = HeardDownloads();
        final series = skyLoaded(
          title: 'Hollow Peak',
          type: MultimediaContentType.series,
          episodes: [
            for (final episode in episodesOf(2))
              Episode(
                name:
                    'The very long name of what happens in episode '
                    '${episode.episode}',
                url: episode.url,
                season: 1,
                episode: episode.episode,
                runtime: 48,
                rating: 8.1,
                airDate: '2025-08-07',
                description: 'Two of them go down, and one comes back up.',
              ),
          ],
        );
        downloads.put(series, series.item.episodes!.first, runningAt(.37));
        for (final locale in const [Locale('en'), Locale('kn'), Locale('he')]) {
          await _open(
            tester,
            series,
            downloads: downloads,
            window: const Size(320, 2600),
            textScale: 2,
            locale: locale,
          );
          final card = tester.getRect(cardWith(1));
          final button = tester.getRect(downloadButton(1));
          final ring = tester.getRect(find.byType(NfDownloadRing));
          expect(button.size, const Size.square(48));
          expect(ring.size, const Size.square(28));
          expect(card.expandToInclude(button), card);
          // At the end of its line, on either side.
          expect(
            locale.languageCode == 'he' ? button.left : button.right,
            locale.languageCode == 'he' ? card.left : card.right,
          );
          for (final part in ['title', 'facts']) {
            final text = tester.getRect(
              find.byKey(ValueKey<String>('${_card(1)}.$part')),
            );
            expect(text.overlaps(ring), isFalse, reason: '$locale: $part');
          }
          // The ring keeps its size, and a percent that large isn't in it: a
          // screen reader and the menu say it.
          expect(
            find.descendant(
              of: find.byType(NfDownloadRing),
              matching: find.byType(Text),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(NfDownloadRing),
              matching: find.byIcon(NfIcons.download),
            ),
            findsOneWidget,
          );
        }
        await tester.tap(findStop(titleSelectStop));
        await _rest(tester);
        expect(find.byType(NfDownloadRing), findsNothing);
        expect(tester.takeException(), isNull);
      },
      skip: false,
    );

    testWidgets('under a pointer it and the menu\'s own button are apart', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        final downloads = HeardDownloads();
        final (page: _, :pressed) = await _open(
          tester,
          _series(),
          downloads: downloads,
          preset: FormFactorPreset.desktop,
          window: null,
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(cardWith(1)));
        await _rest(tester);
        final more = find.descendant(
          of: cardWith(1),
          matching: find.byIcon(NfIcons.more),
        );
        expect(more, findsOneWidget);
        expect(
          tester.getRect(more).overlaps(tester.getRect(downloadButton(1))),
          isFalse,
        );
        // Held or pressed with the other button it opens the card's menu.
        await tester.tap(
          downloadButton(1),
          buttons: 2,
          kind: PointerDeviceKind.mouse,
        );
        await _rest(tester);
        expect(find.widgetWithText(NfMenuRow, 'Download'), findsOneWidget);
        expect(pressed, isEmpty);
        await mouse.removePointer();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('with a keyboard', () {
    testWidgets('Tab goes from a card to its control and on to the next, and '
        'the arrows go from card to card', (tester) async {
      final downloads = HeardDownloads();
      final series = _series();
      final (:page, :pressed) = await _open(
        tester,
        series,
        downloads: downloads,
        preset: FormFactorPreset.desktop,
        window: const Size(900, 1600),
      );
      bool onControl(int n) =>
          FocusManager.instance.primaryFocus!.context!
              .findAncestorWidgetOfExactType<EpisodeDownload>()
              ?.look
              .episode
              .episode ==
          n;
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await _rest(tester);
      }

      await tabTo(tester, _card(1));
      await key(LogicalKeyboardKey.tab);
      expect(onControl(1), isTrue);
      await key(LogicalKeyboardKey.tab);
      expectFocus(_card(2));
      await key(LogicalKeyboardKey.tab);
      expect(onControl(2), isTrue);

      await key(LogicalKeyboardKey.enter);
      expect(pressed.single.episode, series.item.episodes![1]);
      expect(page.navigator.launches, isEmpty);

      // From it as from its card, and towards the card to the card.
      await key(LogicalKeyboardKey.arrowDown);
      expectFocus(_card(3));
      await key(LogicalKeyboardKey.arrowUp);
      expectFocus(_card(2));
      await key(LogicalKeyboardKey.tab);
      expect(onControl(2), isTrue);
      await key(LogicalKeyboardKey.arrowUp);
      expectFocus(_card(1));
      await key(LogicalKeyboardKey.tab);
      await key(LogicalKeyboardKey.arrowLeft);
      expectFocus(_card(1));
    });

    testWidgets('a control that goes under the focus gives it to its card', (
      tester,
    ) async {
      final downloads = HeardDownloads();
      final loaded = tmdbSeries();
      final episodes = tmdbEpisodesAt(1001, 1, 3);
      downloads.put(loaded, episodes[0], runningAt(.4));
      await _open(
        tester,
        loaded,
        downloads: downloads,
        season: episodes,
        preset: FormFactorPreset.desktop,
        window: const Size(900, 1600),
      );
      await tabTo(tester, _card(1));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _rest(tester);
      expect(focusedStopId(), isNot(_card(1)));
      downloads.put(loaded, episodes[0], null);
      await _rest(tester);
      expectFocus(_card(1));
    });
  });

  group('on a TV', () {
    testWidgets('it is a mark on the card, which no key stops at and the card '
        'says, and one without a download has none', (tester) async {
      final semantics = tester.ensureSemantics();
      final downloads = HeardDownloads();
      final series = _series();
      final [first, second, _] = series.item.episodes!;
      downloads
        ..put(series, first, runningAt(.37))
        ..put(series, second, savedOne);
      for (final (locale, on, back) in const [
        (Locale('en'), 'R', 'L'),
        (Locale('he'), 'L', 'R'),
      ]) {
        await _open(
          tester,
          series,
          downloads: downloads,
          preset: FormFactorPreset.tv,
          locale: locale,
        );
        for (var i = 0; i < 4 && focusedStopId() != _card(1); i++) {
          await press(tester, 'D');
          await _rest(tester);
        }
        expectFocus(_card(1));
        await press(tester, on);
        await _rest(tester);
        expectFocus(_card(2));
        await press(tester, back);
        await _rest(tester);
        expectFocus(_card(1));
        expect(find.byType(NfDownloadRing), findsNWidgets(2));
        expect(downloadButton(1), findsNothing);
        final card = tester.getRect(cardWith(1));
        final mark = tester.getRect(find.byType(NfDownloadRing).first);
        expect(card.contains(mark.topLeft), isTrue);
        expect(card.contains(mark.bottomRight), isTrue);
        expect(
          mark.overlaps(
            tester.getRect(find.byKey(ValueKey<String>('${_card(1)}.title'))),
          ),
          isFalse,
        );
      }
      await _open(
        tester,
        series,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      expect(
        tester.getSemantics(findStop(_card(1))).label,
        contains('Downloading, 37 percent'),
      );
      expect(
        tester.getSemantics(findStop(_card(3))).label,
        isNot(contains('ownload')),
      );
      semantics.dispose();
    });

    testWidgets('OK held opens the menu, where it is pressed', (tester) async {
      final downloads = HeardDownloads();
      final series = _series();
      final first = series.item.episodes!.first;
      final (page: _, :pressed) = await _open(
        tester,
        series,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      for (var i = 0; i < 4 && focusedStopId() != _card(1); i++) {
        await press(tester, 'D');
        await _rest(tester);
      }
      await hold(tester, 'O', repeats: 16);
      await _rest(tester);
      final row = find.widgetWithText(NfMenuRow, 'Download');
      expect(row, findsOneWidget);
      // Play, the mark, and it.
      await press(tester, 'D D O');
      await _rest(tester);
      expect((pressed.single.episode, pressed.single.state), (first, null));
      expectFocus(_card(1));
    });

    testWidgets('a film\'s own stands after Bookmark and before Remove from '
        'History', (tester) async {
      final film = _film();
      final downloads = HeardDownloads()
        ..put(film, film.item.episodes!.single, savedOne);
      final (page: _, :pressed) = await _open(
        tester,
        film,
        downloads: downloads,
        preset: FormFactorPreset.tv,
        history: FakeHistory(
          row: rowOf(film.item.url, film.item.episodes!.single),
        ),
      );
      expectFocus('title-play');
      final stops = [
        'title-play',
        'title-bookmark',
        'title-menu',
        titleDownloadStop,
        titleForgetStop,
      ];
      for (final (at, stop) in stops.indexed.skip(1)) {
        final before = tester.getRect(findStop(stops[at - 1]));
        final place = tester.getRect(findStop(stop));
        expect(place.top, before.top, reason: '$stop is in the one line');
        expect(place.left, greaterThan(before.right), reason: stop);
        await press(tester, 'R');
        await _rest(tester);
        expectFocus(stop);
      }
      await press(tester, 'L');
      await _rest(tester);
      expectFocus(titleDownloadStop);
      await press(tester, 'O');
      expect(pressed.single.state, savedOne);
    });

    testWidgets('one that goes under the focus leaves a second OK without '
        'anything to do', (tester) async {
      final film = tmdbLoaded();
      final downloads = HeardDownloads()..put(film, null, runningAt(.4));
      final (:page, :pressed) = await _open(
        tester,
        film,
        downloads: downloads,
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'R R R');
      await _rest(tester);
      expectFocus(titleDownloadStop);
      await press(tester, 'O');
      expect(pressed, hasLength(1));
      downloads.put(film, null, null);
      await tester.pump();
      await tester.pump();
      expectFocus('title-menu');
      await press(tester, 'O');
      await letLand(tester);
      expect(find.text('Add to a collection'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await press(tester, 'O');
      await letLand(tester);
      expect(find.text('Add to a collection'), findsOneWidget);
      expect(page.bookmarks.writes, isEmpty);
    });
  });
}
