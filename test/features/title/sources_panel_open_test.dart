// Plan 4A (Task 4A-7a): the sources panel as it opens and closes: the surface
// it has on each device, what its first frame shows and when anybody is asked,
// what is built as links arrive, and that nothing outlives it.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfProgressBar;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId;
import 'package:skystream/common/extensions/debrid_answer.dart' show DebridStep;
import 'package:skystream/common/sources/source_card.dart';
import 'package:skystream/common/sources/source_filter_strip.dart';
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/features/title/presentation/sources_panel_header.dart';

import '../../support/app_golden.dart';
import 'support/sources_panel_support.dart';
import 'support/title_fakes.dart' show loadedTitle;

/// The box of the kit's surface.
Rect _surface(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byType(SourcesPanelHeader),
        matching: find.byKey(const ValueKey<String>('nf.surface')),
      )
      .last,
);

/// What is built while [act] runs, one widget for each time.
Future<List<Widget>> _buildsOf(Future<void> Function() act) async {
  final built = <Widget>[];
  debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// Takes the panel away with its window and its size of text, for the next one
/// in the same test.
Future<void> _away(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  tester.view.reset();
  tester.platformDispatcher.clearTextScaleFactorTestValue();
}

void main() {
  setUpAll(loadAppTestFonts);

  group('its surface', () {
    for (final (preset, size) in [
      (FormFactorPreset.phonePortrait, const Size(390, 844 * 0.85)),
      (FormFactorPreset.desktopNarrow, const Size(500, 700 * 0.85)),
      // From below it would show one link.
      (FormFactorPreset.phoneLandscape, const Size(340, 390)),
      (FormFactorPreset.tabletPortrait, const Size(400, 1194)),
      (FormFactorPreset.desktop, const Size(400, 900)),
      (FormFactorPreset.tv, const Size(360, 540)),
    ]) {
      testWidgets('${preset.name}: ${size.width} wide, ${size.height} high', (
        tester,
      ) async {
        await openPanel(tester, preset: preset);
        final surface = _surface(tester);
        expect(surface.width, size.width);
        expect(surface.height, moreOrLessEquals(size.height, epsilon: 0.01));
        // What scrolls is cut at the surface's sides, and nowhere before.
        final list = tester.getRect(find.byType(SourceList));
        expect((list.left, list.right), (surface.left, surface.right));
      });
    }

    testWidgets('on a phone on its side it comes from the side, and shows the '
        'header, the strip and two links whole as it opens', (tester) async {
      final page = await openPanel(
        tester,
        preset: FormFactorPreset.phoneLandscape,
      );
      // The lowest there are, of about 360.
      tester.view.physicalSize =
          const Size(640, 360) * tester.view.devicePixelRatio;
      await page.addons(
        {addonA: linked},
        [
          for (final height in const [2160, 1080, 720, 480]) at(height),
        ],
      );
      await page.settle();
      final list = tester.getRect(find.byType(SourceList));
      Iterable<Rect> cards() => [
        for (final card in tester.widgetList<SourceCard>(
          find.byType(SourceCard),
        ))
          tester.getRect(find.byWidget(card)),
      ];
      final best = cards().first;
      expect(best.top, greaterThanOrEqualTo(list.top));
      expect(cards().elementAt(1).bottom, lessThanOrEqualTo(list.bottom));
      // It plays wherever it is pressed.
      expect(find.text('Play'), findsNothing);
      expect(
        find.textContaining(RegExp('top pick', caseSensitive: false)),
        findsNothing,
      );
      expect(find.text('Stremio Sources').hitTestable(), findsOneWidget);
      expect(findStop('sources-details').hitTestable(), findsOneWidget);
      await tester.drag(
        find.byType(SourceList),
        // What a drag needs to be one moves nothing.
        Offset(0, list.top - best.top - kDragSlopDefault),
      );
      await tester.pumpAndSettle();
      expect(
        cards().map((card) => card.intersect(list).height),
        containsAll([best.height, best.height, best.height]),
      );
      await tester.tapAt(list.topCenter + const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(page.picks.single!.picked.facts.height, 2160);
    });

    testWidgets('one that was open as the phone was turned stays below, with '
        'Details in the header: a finger hits each button, and the keys go along '
        'them and down to the list', (tester) async {
      final page = await openPanel(
        tester,
        preset: FormFactorPreset.phonePortrait,
        byKey: true,
      );
      tester.view.physicalSize =
          const Size(640, 390) * tester.view.devicePixelRatio;
      await page.addons({addonA: linked}, [at(2160), at(720)]);
      await page.settle();
      const stops = [
        'sources-details',
        'sources-search',
        'sources-refresh',
        'sources-close',
      ];
      final top = tester.getRect(findStop(stops.first)).top;
      for (final stop in stops) {
        final button = tester.getRect(findStop(stop));
        expect((button.top, button.height), (top, 48), reason: stop);
      }
      // The counter has a line to itself, as wide as the list.
      final strip = tester.getRect(find.byType(SourcesStrip));
      final said = tester.getRect(find.text('2 sources from 1 add-on'));
      expect(said.top, greaterThanOrEqualTo(top + 48));
      expect(strip.height, lessThan(48));

      await keys(tester, 'U');
      expect(focusedStopId(), startsWith('sources-chip.'));
      final chip = focusedStopId()!;
      for (final (at, stop) in stops.indexed) {
        await keys(tester, 'ULLL${'R' * at}');
        expectFocus(stop);
        await keys(tester, 'D');
        expectFocus(chip);
      }
      // With the details open Down goes to them, and not to the chip where the
      // focus was last.
      await keys(tester, 'ULLLO');
      expect(findStop('sources-details-copy'), findsOneWidget);
      for (final way in const ['D', 'UUUULLLRD']) {
        await keys(tester, way);
        expectFocus('sources-details-copy');
      }
    });

    testWidgets('on a phone on its side neither Details nor a torrent that '
        'debrid fetches moves the list, and it keeps its part of the window', (
      tester,
    ) async {
      for (final locale in const [
        Locale('en'),
        Locale('de'),
        Locale('nl'),
        Locale('ta'),
        Locale('ml'),
      ]) {
        for (final scale in const [1.0, 1.35, 1.5, 2.0]) {
          final page = await openPanel(
            tester,
            preset: FormFactorPreset.phoneLandscape,
            debrid: debridOn,
            locale: locale,
            scale: scale,
          );
          await page.addons({addonA: linked}, [stremioTorrent(addonA)]);
          await page.settle();
          // The least of the window that the list keeps. The smallest phone
          // there is has less for it at 200 %.
          for (final (size, least) in const [
            (Size(640, 360), 1 / 4),
            (Size(568, 320), 1 / 5),
          ]) {
            final at = '$locale, $scale, $size';
            tester.view.physicalSize = size * tester.view.devicePixelRatio;
            await tester.pumpAndSettle();
            Rect list() => tester.getRect(find.byType(SourceList));
            final before = list();
            expect(before.height, greaterThan(size.height * least), reason: at);
            await tester.tap(findStop('sources-details'));
            await tester.pumpAndSettle();
            expect(findStop('sources-details-copy'), findsOneWidget);
            expect(list(), before, reason: 'Details, $at');
            await tester.tap(findStop('sources-details'));
            await tester.pumpAndSettle();
            final card = findStop(
              'sources.'
              '${tester.widget<SourceCard>(find.byType(SourceCard)).row.id}',
            );
            // For half a second a press is for what stood there before.
            await tester.pump(const Duration(seconds: 1));
            await tester.tapAt(tester.getRect(card).intersect(list()).center);
            await tester.pumpAndSettle();
            page.debrid.step(DebridStep.fetching, 42);
            await tester.pumpAndSettle();
            expect(findStop('sources-cancel'), findsOneWidget, reason: at);
            expect(list(), before, reason: 'debrid, $at');
            await tester.tap(findStop('sources-cancel'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: at);
          }
          await _away(tester);
        }
      }
    });

    testWidgets('turned with the focus on Details it keeps it, and a screen '
        'reader has the same words before it', (tester) async {
      final semantics = tester.ensureSemantics();
      final page = await openPanel(
        tester,
        preset: FormFactorPreset.phonePortrait,
        byKey: true,
      );
      await page.addons({addonA: linked}, [at(2160), at(720)]);
      await page.settle();
      await keys(tester, 'UU');
      expectFocus('sources-details');
      int said() =>
          tester.getSemantics(find.text('2 sources from 1 add-on')).id;
      final before = said();
      for (final size in const [Size(844, 390), Size(390, 844)]) {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
        expectFocus('sources-details');
        expect(said(), before, reason: '$size');
      }
      // Its line is between the header's and the list again.
      await keys(tester, 'D');
      expect(focusedStopId(), startsWith('sources-chip.'));
      await keys(tester, 'U');
      expectFocus('sources-details');
      await keys(tester, 'U');
      expectFocus('sources-refresh');
      await keys(tester, 'D');
      expectFocus('sources-details');
      semantics.dispose();
    });

    testWidgets('half of a phone held upright has no room for Details in the '
        'header, in no language and at no size of the text', (tester) async {
      for (final locale in const [Locale('en'), Locale('de'), Locale('ta')]) {
        for (final scale in const [1.0, 2.0]) {
          final page = await openPanel(
            tester,
            preset: FormFactorPreset.phonePortrait,
            nuvio: true,
            debrid: debridOn,
            locale: locale,
            scale: scale,
          );
          await page.addons({addonA: linked}, [stremioTorrent(addonA)]);
          await page.settle();
          for (final size in const [Size(320, 400), Size(360, 380)]) {
            final at = '$locale, $scale, $size';
            tester.view.physicalSize = size * tester.view.devicePixelRatio;
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: at);
            expect(
              tester.getRect(findStop('sources-details')).top,
              greaterThan(tester.getRect(findStop('sources-close')).center.dy),
              reason: at,
            );
            expect(
              tester.getRect(findStop('sources-close')).right,
              lessThanOrEqualTo(size.width),
              reason: at,
            );
          }
          await _away(tester);
        }
      }
    });
  });

  testWidgets('its first frame has the header, the counter and three still '
      'cards, and nobody is asked before that', (tester) async {
    final page = await openPanel(tester, nuvio: true, settles: false);
    expect(page.askedInFirstFrame, isFalse);
    expect(find.text('Sources'), findsOneWidget);
    expect(find.text(page.request.title.item.title), findsOneWidget);
    expect(find.text('Searching for sources…'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.byType(NfProgressBar), findsOneWidget);
    expect(find.byType(SourceGhostCard), findsNWidgets(3));
    await page.settle();
    // Once each: one panel is one search.
    expect(page.calls.stremioCalls, hasLength(1));
    expect(page.calls.nuvioCalls, hasLength(1));
  });

  testWidgets('an episode is named by its number and its name', (tester) async {
    final series = stremioLoaded(
      type: 'series',
      id: 'tt0944947',
      videos: const [
        StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
      ],
    );
    final page = await openPanel(
      tester,
      title: series,
      episode: series.item.episodes!.single,
    );
    expect(find.text('S1 E2 · Two'), findsOneWidget);
    expect(page.calls.stremioCalls.single.request.videoId, 'tt0944947:1:2');
  });

  testWidgets('a Special has no season to say, and an episode whose provider '
      'names none is of the first', (tester) async {
    final series = stremioLoaded(
      type: 'series',
      videos: const [
        StremioVideo(id: 'x:0:4', title: 'Before', season: 0, episode: 4),
        StremioVideo(id: 'x:1:1', title: 'One', season: 1, episode: 1),
      ],
    );
    await openPanel(
      tester,
      title: series,
      episode: series.item.episodes!.first,
    );
    expect(find.text('Special 4 · Before'), findsOneWidget);

    final plain = loadedTitle(
      episodes: [
        for (final n in [1, 2])
          Episode(name: 'Part $n', url: 'https://site.test/$n', episode: n),
      ],
    );
    await openPanel(tester, title: plain, episode: plain.item.episodes!.last);
    expect(find.text('S1 E2 · Part 2'), findsOneWidget);
  });

  testWidgets("it starts debrid's settings' first read, which a torrent that "
      'is picked waits for; an AniList title has none', (tester) async {
    final page = await openPanel(tester);
    expect(page.debridReads, 1);
    final other = await openPanel(tester, title: aniListLoaded());
    expect(other.debridReads, 0);
  });

  testWidgets('links fill in, best first, until the search has ended', (
    tester,
  ) async {
    final page = await openPanel(tester);
    await page.addons({addonA: linked, addonB: pending}, [at(720)]);
    await page.settle();
    expect(find.text('Asking add-ons… 1/2'), findsOneWidget);
    expect(find.byType(NfProgressBar), findsOneWidget);
    final strip = tester.getRect(find.byType(SourcesStrip));
    await page.addons(
      {addonA: linked, addonB: linked},
      [at(720), at(2160, by: addonB)],
    );
    await page.settle();
    expect(find.text('2 sources from 2 add-ons'), findsOneWidget);
    expect(find.byType(NfProgressBar), findsNothing);
    // Its room stays: no card moves as it goes.
    expect(tester.getRect(find.byType(SourcesStrip)), strip);
    final heights = [
      for (final card in tester.widgetList<SourceCard>(find.byType(SourceCard)))
        card.row.height,
    ];
    expect(heights, [2160, 720]);
  });

  testWidgets('at rest nothing asks for a frame, also while it waits', (
    tester,
  ) async {
    final page = await openPanel(tester);
    await page.addons({addonA: linked, addonB: pending}, [at(720)]);
    await page.settle();
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('closing it ends every call and test, and what comes later '
      'lands nowhere', (tester) async {
    final page = await openPanel(tester, nuvio: true);
    await page.scrapers(
      {scraperOne: NuvioRunOutcome.links, scraperTwo: NuvioRunOutcome.running},
      [nuvioStream(scraperOne, 'https://n.test/1.mkv')],
    );
    expect(page.probe.running, hasLength(1));
    expect(page.calls.scopes.where((scope) => scope.isCancelled), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourceList), findsNothing);
    expect(page.picks, [null]);
    expect(page.calls.scopes.every((scope) => scope.isCancelled), isTrue);
    expect(page.calls.stremioCalls.single.cancelled, isTrue);
    expect(page.calls.nuvioCalls.single.cancelled, isTrue);
    expect(page.probe.running, isEmpty);
    page.calls.stremioCalls.single.send(const StremioStreamsProgress());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('what is built', () {
    /// A panel with 40 links of add-on A, while the others are asked.
    Future<PanelPage> filled(WidgetTester tester) async {
      final page = await openPanel(tester);
      await page.addons(
        {addonA: linked, addonB: pending, cinema: pending},
        [for (var i = 0; i < 40; i++) at(480, name: '$i')],
      );
      await page.settle();
      return page;
    }

    /// The parts of the panel among [built].
    Set<Type> parts(List<Widget> built) => {
      for (final widget in built)
        if (widget is SourcesPanelHeader ||
            widget is SourcesStrip ||
            widget is SourceFilterStrip ||
            widget is SourceList ||
            widget is SourceCard)
          widget.runtimeType,
    };

    testWidgets('for a tick of the counter: its text and its bar alone', (
      tester,
    ) async {
      final page = await filled(tester);
      final built = await _buildsOf(
        () => page.addons(
          {addonA: linked, addonB: StremioQueryOutcome.empty, cinema: pending},
          [for (var i = 0; i < 40; i++) at(480, name: '$i')],
        ),
      );
      expect(find.text('Asking add-ons… 2/3'), findsOneWidget);
      expect(parts(built), isEmpty);
      debugPrint('built for a tick: ${built.length}');
      expect(built.length, lessThan(30));
    });

    testWidgets('for one more link: the list and the cards that changed', (
      tester,
    ) async {
      final page = await filled(tester);
      final built = await _buildsOf(
        () => page.addons(
          {addonA: linked, addonB: linked, cinema: pending},
          [
            for (var i = 0; i < 40; i++) at(480, name: '$i'),
            at(2160, by: addonB),
          ],
        ),
      );
      // The chips are the same ones.
      expect(parts(built), {SourceList, SourceCard});
      final cards = built.whereType<SourceCard>().length;
      debugPrint('built for a link: ${built.length}, cards: $cards');
      // The new one, and the one that is the best no more.
      expect(cards, lessThanOrEqualTo(2));
    });
  });
}
