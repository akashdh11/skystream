// The title page as a whole: its frame, and what stands on it in each state
// (Rulings 2J-7, 2J-24; the rows of a film's copies are plan 4C's, 4C-6).
//
// - **The frame** (Task 2J-1) paints the app's base colour clear of the system
//   bars, has a floating Back button off a TV (stop `title-back`) and none on
//   one, and shows the title's name as its header when there is one.
// - **The page** (Task 2J-8) shows its title loading, with static skeletons;
//   loaded, a film with Play and a series with its seasons and episodes;
//   failed, with Retry; missing or unable to load, with the Extensions
//   button; and waiting, not described or off for this launch, with their
//   lines. On a TV focus starts on Play, or on the first episode.
import 'dart:async';

import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusMemory,
        InputModalityScope,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfChip,
        NfContext,
        NfIconButton,
        NfRow,
        NfRowPlace,
        NfSkeleton,
        NfSpinner,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionCancelled, ExtensionNetworkFailed, ExtensionTimedOut;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, MaterialUiFinders, expectFocus, findStop, press;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/playback/picture_decoders.dart'
    show pictureDecodersProvider;
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/presentation/episode_list.dart'
    show episodeStops;
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import '../../support/page_names.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart';

/// A target with a name, and one without.
const _named = StremioTitle('movie', 'tt1', name: 'Glass Harbor');
const _nameless = StremioTitle('movie', 'tt1');

/// The Back button, by its stop.
final Finder _back = findStop('title-back');

/// The Back button's whole control: its 48 dp touch target.
Finder get _backButton =>
    find.ancestor(of: _back, matching: find.byType(NfIconButton));

/// Pumps [screen], a frame of the title page, over a view whose Stremio
/// add-ons still load: a Stremio title waits, and loads nothing.
Future<void> _pumpFrame(
  WidgetTester tester,
  Widget screen, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  await pumpAppScreen(
    tester,
    screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: titleOverrides(
      service: FakeTitleService(),
      views: Stream.value(viewOf(const [], stremioPending: true)),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  // -- The frame (Task 2J-1) -------------------------------------------------

  for (final preset in FormFactorPreset.values) {
    testWidgets(
      '${preset.name}: '
      '${preset.isTv ? 'no Back stop, the remote has Back' : 'a floating Back button, named Back, that a screen reader can press'}',
      (tester) async {
        final semantics = tester.ensureSemantics();
        // Disposed in a finally block and not with addTearDown: the framework's
        // end-of-test check runs before the tear-downs (1E Ruling 26).
        try {
          await _pumpFrame(
            tester,
            const TitleScreen(target: _named),
            preset: preset,
          );
          if (preset.isTv) {
            expect(_back, findsNothing);
            expect(find.byType(NfIconButton), findsNothing);
            expect(find.byMaterialTooltip('Back'), findsNothing);
            expect(find.text('Glass Harbor'), findsOneWidget);
          } else {
            expect(_back, findsOneWidget);
            expect(find.byMaterialTooltip('Back'), findsOneWidget);
            expect(
              tester.getSemantics(_backButton),
              isSemantics(label: 'Back', isButton: true, hasTapAction: true),
            );
          }
        } finally {
          semantics.dispose();
        }
      },
    );
  }

  for (final reduceMotion in [true, false]) {
    testWidgets(
      'desktop, Reduce Motion $reduceMotion: Back\'s focus ring grows only '
      'without it',
      (tester) async {
        // Every controller runs at its full length while the app still reads
        // Reduce Motion as on. The harness's Reduce Motion also runs each one
        // at 5 % of its length, so a ring that ignored Reduce Motion would end
        // within a frame, unseen (1E Ruling 29; 1C Ruling 144).
        debugSemanticsDisableAnimations = false;
        addTearDown(() => debugSemanticsDisableAnimations = null);
        await _pumpFrame(
          tester,
          // Back is the page's one stop, and its tooltip shows at once on
          // keyboard focus, fading in over 150 ms whatever Reduce Motion says
          // (1C Ruling 145). Hidden here, so the ring is what is read.
          const TooltipVisibility(
            visible: false,
            child: TitleScreen(target: _named),
          ),
          preset: FormFactorPreset.desktop,
          reduceMotion: reduceMotion,
        );
        final page = tester.element(find.byType(TitleScreen));
        InputModalityScope.revealFocus(page);
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), 'title-back');
        await tester.pump();
        await tester.pump(); // programmatic focus needs two pumps
        // The button's state layer fades in over 50 ms, which Reduce Motion
        // allows, and 60 ms later it has ended. What still runs is the ring's
        // growth, which takes 150 ms, unless it is reduced.
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.hasRunningAnimations, !reduceMotion);
      },
    );
  }

  testWidgets('what the device decodes is asked for once the page shows', (
    tester,
  ) async {
    final askedIn = <SchedulerPhase>[];
    await pumpAppScreen(
      tester,
      const TitleScreen(target: _named),
      preset: FormFactorPreset.phonePortrait,
      overrides: [
        ...titleOverrides(
          service: FakeTitleService(),
          views: Stream.value(viewOf(const [], stremioPending: true)),
        ),
        pictureDecodersProvider.overrideWith((_) async {
          askedIn.add(SchedulerBinding.instance.schedulerPhase);
          return null;
        }),
      ],
    );
    await tester.pump();
    // After the page's first frame, so that it is no part of its build.
    expect(askedIn, [SchedulerPhase.postFrameCallbacks]);
  });

  testWidgets('the name is the page\'s header when there is one', (
    tester,
  ) async {
    // That the title waits is said in the page, and is no heading.
    const waiting = 'Waiting for its extension to load';
    const desktop = FormFactorPreset.desktop;
    await _pumpFrame(
      tester,
      const TitleScreen(target: _named),
      preset: desktop,
    );
    expect(
      find.descendant(of: pageHeader, matching: find.text('Glass Harbor')),
      findsOneWidget,
    );
    expect(find.text(waiting), findsOneWidget);
    expect(
      find.descendant(of: pageHeader, matching: find.text(waiting)),
      findsNothing,
    );
    await _pumpFrame(
      tester,
      const TitleScreen(target: _nameless),
      preset: desktop,
    );
    expect(find.text('Glass Harbor'), findsNothing);
    expect(find.text(waiting), findsOneWidget);
    expect(_back, findsOneWidget, reason: 'Back stays without a name');
  });

  testWidgets("the title's name is the page's for a screen reader", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final preset in FormFactorPreset.values) {
      await _pumpFrame(
        tester,
        const TitleScreen(target: _named),
        preset: preset,
      );
      expect(routeNames(), ['Glass Harbor'], reason: preset.name);
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  // Android says a page once, as its node comes: one that came without a name
  // would never say it.
  testWidgets('a page has no node for its name before it has one', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final nameless = <int>[];
    for (final target in [_named, _nameless]) {
      await _pumpFrame(
        tester,
        TitleScreen(target: target),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(routeNames(), [if (target == _named) 'Glass Harbor']);
      nameless.add(
        find.semantics
            .byPredicate(
              (node) => node.flagsCollection.scopesRoute && node.label.isEmpty,
            )
            .evaluate()
            .length,
      );
      await tester.pumpWidget(const SizedBox());
    }
    expect(nameless.last, nameless.first, reason: "Flutter's own alone");
    semantics.dispose();
  });

  // The final review's I1: a plugin names its own titles, and a scraped name
  // runs long ("Watch X (2024) Full HD Free Online - Site | ..."). Uncapped,
  // such a header took the whole page at large text, and Play and the
  // episodes were never built.
  testWidgets('phone at 200 % text: a 200-character name keeps to four '
      'lines, read whole, and leaves Play drawn and the episodes '
      'reachable', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block and not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      const words =
          'Watch Glass Harbor (2021) Full HD Free Online - Example Site | ';
      final name = (words * 4).substring(0, 200);
      expect(name.length, 200);

      // A film: Play is built, on screen, and the name is the header's,
      // four lines at most (7C-R5), which a screen reader reads whole.
      final film = FakeTitleService();
      await pumpTitlePage(
        tester,
        service: film,
        view: viewOf([pluginEntry]),
        target: titleOf(pluginEntry, title: name),
      );
      final window = windowOf(tester);
      expect(window, const Size(390, 844));
      await answerLoad(
        tester,
        film,
        loadedTitle(title: name, episodes: episodesOf(1)),
      );
      expect(tester.takeException(), isNull, reason: 'no overflow');
      final heading = find.descendant(
        of: pageHeader,
        matching: find.text(name),
      );
      expect(heading, findsOneWidget);
      final text = tester.widget<Text>(heading);
      expect(text.maxLines, 4);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(tester.getSemantics(heading), isSemantics(label: name));
      expect(findStop('title-play'), findsOneWidget);
      expect(
        tester.getRect(findStop('title-play')).bottom,
        lessThanOrEqualTo(window.height),
        reason: 'Play is on screen',
      );

      // A series: its first episode is built, and its last is reached.
      final series = FakeTitleService();
      await pumpTitlePage(
        tester,
        service: series,
        view: viewOf([pluginEntry]),
        target: titleOf(pluginEntry, title: name),
      );
      await answerLoad(
        tester,
        series,
        loadedTitle(title: name, episodes: episodesOf(8)),
      );
      expect(tester.takeException(), isNull, reason: 'no overflow');
      expect(findStop('title-episode-1-1'), findsOneWidget);
      await tester.scrollUntilVisible(
        findStop('title-episode-1-8'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(TitleScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Its last step is a jump, laid out in the next frame.
      await tester.pump();
      expect(
        tester.getRect(findStop('title-episode-1-8')).bottom,
        lessThanOrEqualTo(window.height),
        reason: 'the last episode is on screen',
      );
      // Its heading may be out of the tree by now, and the page keeps its name.
      expect(routeNames(), [name]);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('the page paints the app\'s base colour, and keeps clear of the '
      'system bars', (tester) async {
    await _pumpFrame(
      tester,
      const TitleScreen(target: _named),
      preset: FormFactorPreset.phoneLandscape,
    );
    // A status bar, a notch at each side and a home indicator, in pixels.
    const bars = FakeViewPadding(left: 132, top: 72, right: 132, bottom: 102);
    tester.view.padding = bars;
    tester.view.viewPadding = bars;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pump();
    final t = tokensOf(tester);
    final inset = EdgeInsets.fromViewPadding(
      bars,
      tester.view.devicePixelRatio,
    );
    final room = (t.sizes.touchTarget - t.sizes.buttonM) / 2;
    final back = tester.getRect(_backButton);
    // Clear of the notch, which takes more than the 32 there are without one.
    expect(back.left + room, closeTo(inset.left, 0.01));
    expect(back.top + room, closeTo(inset.top + 32, 0.01));
    final page = find
        .descendant(
          of: find.byType(TitleScreen),
          matching: find.byType(Material),
        )
        .first;
    expect(tester.widget<Material>(page).color, t.colors.base);
    expect(tester.getRect(page), Offset.zero & windowOf(tester));
    expect(tester.takeException(), isNull);
  });

  // -- The page (Task 2J-8) --------------------------------------------------

  testWidgets("loading shows the name and static skeletons, then the title's "
      'poster, name, year and description', (tester) async {
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: viewOf([pluginEntry]));
    expect(pageStateOf(tester), const TitleLoading(name: 'Glass Harbor'));
    expect(
      find.descendant(of: pageHeader, matching: find.text('Glass Harbor')),
      findsOneWidget,
    );
    expect(find.byType(NfSkeleton), findsWidgets);
    expect(find.byType(NfSpinner), findsNothing);
    // Nothing moves while it loads (spec §6), so no frame is asked (§7).
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await answerLoad(
      tester,
      service,
      loadedTitle(title: 'Glass Harbor: Part One', episodes: episodesOf(1)),
    );
    expect(find.byType(NfSkeleton), findsNothing);
    expect(
      find.descendant(
        of: pageHeader,
        matching: find.text('Glass Harbor: Part One'),
      ),
      findsOneWidget,
      reason: "the loaded title's name heads the page",
    );
    expect(find.text('2021'), findsOneWidget);
    expect(find.text('A desert planet.'), findsOneWidget);
    final poster = tester.widget<NfArtwork>(find.byType(NfArtwork));
    expect(poster.kind, ArtworkKind.poster);
    expect(poster.fallbackTitle, 'Glass Harbor: Part One');
    expect(find.widgetWithText(NfButton, 'Play'), findsOneWidget);
  });

  testWidgets("the poster is the title's, fetched with its headers", (
    tester,
  ) async {
    final service = FakeTitleService();
    final cache = SilentCacheManager();
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      around: (screen) => NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: cache,
        child: screen,
      ),
    );
    await answerLoad(
      tester,
      service,
      loadedTitle(
        posterUrl: 'https://img.test/dune.jpg',
        headers: const {'Referer': 'https://site.test'},
      ),
    );
    expect(cache.asked.single.url, 'https://img.test/dune.jpg');
    expect(cache.asked.single.headers, {'Referer': 'https://site.test'});
  });

  testWidgets('a failure says why, never in its own words, and Retry loads '
      'again', (tester) async {
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: viewOf([pluginEntry]));
    service.loads.single.fail(
      ExtensionNetworkFailed(pluginEntry.plugin, 'no route to h.test'),
    );
    await showChange(tester);
    expect(find.text("Couldn't connect"), findsOneWidget);
    expect(find.textContaining('h.test'), findsNothing);
    expect(findStop('title-retry'), findsOneWidget);
    expect(findStop('title-extensions'), findsNothing);

    await tester.tap(findStop('title-retry'));
    await showChange(tester);
    expect(service.loads, hasLength(2));
    expect(pageStateOf(tester), const TitleLoading(name: 'Glass Harbor'));
    expect(find.byType(NfSkeleton), findsWidgets);
  });

  // Ruling 2J-51 (4): a cancel the page did not ask for, as when its runtime
  // is built again, or its plugin goes, before it answers.
  testWidgets('a load cut short says it stopped before answering, with Retry', (
    tester,
  ) async {
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: viewOf([pluginEntry]));
    service.loads.single.fail(ExtensionCancelled(pluginEntry.plugin));
    await showChange(tester);
    expect(find.text('It stopped before answering'), findsOneWidget);
    expect(find.text('Something went wrong'), findsNothing);
    expect(findStop('title-retry'), findsOneWidget);

    await tester.tap(findStop('title-retry'));
    await showChange(tester);
    expect(service.loads, hasLength(2));
  });

  // Ruling 2J-51 (3): a plugin or an add-on can answer with no name.
  testWidgets("a loaded title with a blank name keeps the target's in its "
      'header and on its poster', (tester) async {
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: viewOf([pluginEntry]));
    expect(
      find.descendant(of: pageHeader, matching: find.text('Glass Harbor')),
      findsOneWidget,
    );
    await answerLoad(
      tester,
      service,
      loadedTitle(title: '', episodes: episodesOf(1)),
    );
    expect(pageStateOf(tester), isA<TitleLoaded>());
    expect(
      find.descendant(of: pageHeader, matching: find.text('Glass Harbor')),
      findsOneWidget,
      reason: 'the name stays',
    );
    expect(
      tester.widget<NfArtwork>(find.byType(NfArtwork)).fallbackTitle,
      'Glass Harbor',
    );
  });

  for (final (target, page) in <(TitleTarget, SettingsPage)>[
    (pluginTitle, SettingsPage.skystream),
    (titleOf(csEntry('Alpha', provider: 'Alpha')), SettingsPage.cloudstream),
  ]) {
    testWidgets(
      "missing's button opens its own system's page, ${page.name}'s",
      (tester) async {
        final service = FakeTitleService();
        final navigator = FakeNavigator();
        await pumpTitlePage(
          tester,
          service: service,
          view: viewOf([skyEntry('com.other')]),
          target: target,
          navigator: navigator,
        );
        expect(pageStateOf(tester), const TitleMissing(name: 'Glass Harbor'));
        expect(
          find.text(
            "This title's extension isn't installed, or it's switched off",
          ),
          findsOneWidget,
        );
        expect(findStop('title-retry'), findsNothing);
        await tester.tap(findStop('title-extensions'));
        await tester.pump();
        expect(navigator.pages, [page]);
        expect(service.loads, isEmpty, reason: 'it asks nothing');
      },
    );
  }

  testWidgets('waiting and safe start say so, with no button, and a title '
      'nobody describes with Retry', (tester) async {
    for (final (what, view, target, line) in [
      (
        'waiting',
        viewOf([
          skyEntry('com.example.plugin', state: SearchableState.pending),
        ]),
        pluginTitle,
        'Waiting for its extension to load',
      ),
      (
        'not described',
        viewOf(const []),
        _named,
        'No add-on could describe this title',
      ),
      (
        'safe start',
        const SearchableProviders([], safeStart: true),
        pluginTitle,
        "Extensions are off for this launch, because the app didn't start "
            'properly. They load again next time.',
      ),
    ]) {
      final service = FakeTitleService();
      await pumpTitlePage(tester, service: service, view: view, target: target);
      if (what == 'not described') await answerLoad(tester, service, null);
      expect(find.text(line), findsOneWidget, reason: what);
      expect(
        findStop('title-retry'),
        what == 'not described' ? findsOneWidget : findsNothing,
        reason: what,
      );
      expect(findStop('title-extensions'), findsNothing, reason: what);
      // A press on it waits, as while the title loads.
      expect(
        findStop('title-play'),
        what == 'waiting' ? findsOneWidget : findsNothing,
        reason: what,
      );
    }
  });

  testWidgets('a film has Play and no episodes; a series of one season has '
      'Play, its episodes and no chips', (tester) async {
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: viewOf([pluginEntry]));
    await answerLoad(tester, service, aFilm());
    expect(findStop('title-play'), findsOneWidget);
    expect(find.byType(NfChip), findsNothing);
    expect(find.byType(EpisodeTools), findsNothing);

    final second = FakeTitleService();
    await pumpTitlePage(tester, service: second, view: viewOf([pluginEntry]));
    await answerLoad(tester, second, loadedTitle(episodes: episodesOf(3)));
    expect(findStop('title-play'), findsOneWidget);
    expect(find.text('Play E1'), findsOneWidget, reason: 'one season');
    expect(find.byType(NfChip), findsNothing, reason: 'one season');
    expect(find.byType(EpisodeTools), findsOneWidget);
    // Its number once, though its provider named it by that (4C-R5).
    for (var e = 1; e <= 3; e++) {
      expect(findStop('title-episode-1-$e'), findsOneWidget);
      expect(find.text('Episode $e'), findsOneWidget);
    }
  });

  // The review of 4B-1, 3: an SD copy is what plays where the HD one is dead,
  // or too heavy for the TV.
  LoadedTitle channel(
    int entries, [
    MultimediaContentType type = MultimediaContentType.livestream,
  ]) => skyLoaded(
    type: type,
    episodes: [
      for (final name in ['HD', 'SD', '4K'].take(entries))
        Episode(name: name, url: 'https://site.test/$name'),
    ],
  );

  for (final type in [
    MultimediaContentType.livestream,
    MultimediaContentType.movie,
  ]) {
    testWidgets('a ${type.name} sent in two copies has Play, which opens the '
        'first, and lists both as its sources', (tester) async {
      final loaded = channel(2, type);
      final (:target, :view) = targetOf(loaded);
      final service = FakeTitleService();
      final navigator = FakeNavigator();
      await pumpTitlePage(
        tester,
        service: service,
        view: view,
        target: target,
        navigator: navigator,
      );
      await answerLoad(tester, service, loaded);
      expect(find.text('Sources'), findsOneWidget);
      expect(find.text('Episodes'), findsNothing);
      expect(find.byType(NfChip), findsNothing);
      expect(
        [
          for (final row in tester.widgetList<NfRow>(find.byType(NfRow)))
            (row.title, row.line),
        ],
        [('HD', null), ('SD', null)],
        reason: 'no numbers: they have none',
      );
      await tester.tap(find.text('SD'));
      await tester.pumpAndSettle();
      await tester.tap(findStop('title-play'));
      await tester.pumpAndSettle();
      expect(
        [
          for (final launch in navigator.launches)
            (launch.videoUrl, launch.item.contentType),
        ],
        [('https://site.test/SD', type), ('https://site.test/HD', type)],
      );
    });
  }

  testWidgets('a film sent as a sub and a dub says which is which', (
    tester,
  ) async {
    final film = skyLoaded(
      episodes: [
        for (final dub in [DubStatus.subbed, DubStatus.dubbed])
          Episode(
            name: 'The Film',
            url: 'https://site.test/${dub.name}',
            season: 1,
            episode: 1,
            dubStatus: dub,
          ),
      ],
    );
    final (:target, :view) = targetOf(film);
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: view, target: target);
    await answerLoad(tester, service, film);
    expect(
      [
        for (final row in tester.widgetList<NfRow>(find.byType(NfRow)))
          (row.title, row.line),
      ],
      [('The Film', 'Sub'), ('The Film', 'Dub')],
    );
  });

  for (final (preset, isApart) in [
    (FormFactorPreset.phonePortrait, false),
    (FormFactorPreset.tv, true),
  ]) {
    testWidgets('a channel\'s sources are '
        '${isApart ? 'a card each' : 'one card'}: ${preset.name}', (
      tester,
    ) async {
      final (:target, :view) = targetOf(channel(3));
      final service = FakeTitleService();
      await pumpTitlePage(
        tester,
        service: service,
        view: view,
        target: target,
        preset: preset,
      );
      await answerLoad(tester, service, channel(3));
      final rows = find.byType(NfRow);
      expect(
        [for (final row in tester.widgetList<NfRow>(rows)) row.place],
        [NfRowPlace.first, NfRowPlace.middle, NfRowPlace.last],
      );
      final gap = tester.element(rows.first).nf.sizes.rowsApart;
      expect(gap, isApart ? greaterThan(0) : 0);
      final at = [for (var i = 0; i < 3; i++) tester.getRect(rows.at(i))];
      expect(at[1].top - at[0].bottom, moreOrLessEquals(gap));
      expect(at[2].top - at[1].bottom, moreOrLessEquals(gap));
    });
  }

  testWidgets('a live channel with one entry has Play alone', (tester) async {
    final (:target, :view) = targetOf(channel(1));
    final service = FakeTitleService();
    await pumpTitlePage(tester, service: service, view: view, target: target);
    await answerLoad(tester, service, channel(1));
    expect(findStop('title-play'), findsOneWidget);
    expect(find.text('Sources'), findsNothing);
    expect(find.byType(NfRow), findsNothing);
  });

  testWidgets("TV: Play first on a live channel, and Down goes on to its "
      'sources', (tester) async {
    final (:target, :view) = targetOf(channel(2));
    final service = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: service,
      view: view,
      target: target,
      preset: FormFactorPreset.tv,
    );
    await answerLoad(tester, service, channel(2));
    expectFocus('title-play');
    await press(tester, 'D');
    expectFocus('title-episode-1-0');
    await press(tester, 'D');
    expectFocus('title-episode-1-0-2');
    await press(tester, 'U U');
    expectFocus('title-play');
  });

  // The app gives every push a key of its own, so it never does this.
  testWidgets('a page given another title in place shows that one', (
    tester,
  ) async {
    final (target: one, view: _) = targetOf(channel(1));
    final other = loadedTitle(title: 'Another', episodes: episodesOf(3));
    final service = FakeTitleService();
    final target = ValueNotifier(one);
    addTearDown(target.dispose);
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      target: one,
      around: (_) => ValueListenableBuilder(
        valueListenable: target,
        builder: (context, target, _) => TitleScreen(target: target),
      ),
    );
    await answerLoad(tester, service, channel(1));
    expect(findStop('title-play'), findsOneWidget);
    target.value = pluginTitle;
    await showChange(tester);
    expect(pageStateOf(tester), const TitleLoading(name: 'Glass Harbor'));
    expect(find.text('Sources'), findsNothing);
    await answerLoad(tester, service, other);
    expect(find.text('Play E1'), findsOneWidget);
    expect(findStop('title-episode-1-3'), findsOneWidget);
  });

  test('episodes that share a number, as a dub and a sub do, have stops of '
      'their own', () {
    Episode episode(int number) => Episode(
      name: 'Episode $number',
      url: 'https://site.test/e$number',
      season: 2,
      episode: number,
    );
    expect(episodeStops(2, [episode(1), episode(1), episode(2), episode(1)]), [
      'title-episode-2-1',
      'title-episode-2-1-2',
      'title-episode-2-2',
      'title-episode-2-1-3',
    ]);
    expect(seasonStop(3), 'title-season-3');
  });

  testWidgets('TV: Play first on a film', (tester) async {
    final service = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      preset: FormFactorPreset.tv,
    );
    await answerLoad(tester, service, aFilm());
    expectFocus('title-play');
    expect(_back, findsNothing, reason: 'TV pages have no on-screen Back');
  });

  testWidgets('TV: on a series, Play, the chips, then the episodes', (
    tester,
  ) async {
    final service = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      preset: FormFactorPreset.tv,
    );
    await answerLoad(tester, service, aSeries());
    expectFocus('title-play');
    await press(tester, 'D');
    expectFocus('title-season-1');
    await press(tester, 'DD');
    expectFocus('title-episode-1-1');
    await press(tester, 'R');
    expectFocus('title-episode-1-2');
    // Up from the first row goes by the tools to the chips, the shown season's
    // first.
    await press(tester, 'UU');
    expectFocus('title-season-1');
    await press(tester, 'R');
    expectFocus('title-season-2');
    await press(tester, 'O');
    await showChange(tester);
    expect(shelfOf(tester).season, 2);
    expect(findStop('title-episode-1-1'), findsNothing);
    expect(findStop('title-episode-2-1'), findsOneWidget);
    expectFocus('title-season-2');
    // Down goes back to the episodes, the new season's first.
    await press(tester, 'DD');
    expectFocus('title-episode-2-1');
    await press(tester, 'RR');
    expectFocus('title-episode-2-3');
  });

  // Ruling 2J-51 (5): the selection is said, not only drawn.
  testWidgets("the shown season's chip is selected, to a screen reader as to "
      'the eye', (tester) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block and not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      final service = FakeTitleService();
      await pumpTitlePage(
        tester,
        service: service,
        view: viewOf([pluginEntry]),
      );
      await answerLoad(tester, service, aSeries());
      final first = find.ancestor(
        of: findStop('title-season-1'),
        matching: find.byType(NfChip),
      );
      final second = find.ancestor(
        of: findStop('title-season-2'),
        matching: find.byType(NfChip),
      );
      expect(tester.widget<NfChip>(first).selected, isTrue);
      expect(tester.widget<NfChip>(second).selected, isFalse);
      expect(tester.getSemantics(first), isSemantics(isSelected: true));
      expect(tester.getSemantics(second), isSemantics(isSelected: false));

      await tester.tap(findStop('title-season-2'));
      await showChange(tester);
      expect(tester.getSemantics(first), isSemantics(isSelected: false));
      expect(tester.getSemantics(second), isSemantics(isSelected: true));
    } finally {
      semantics.dispose();
    }
  });

  // Ruling 2J-51 (5): each state with a button starts on it on a TV.
  testWidgets("TV: a failure's first stop is Retry, and a missing or failed "
      "extension's is Extensions", (tester) async {
    final failed = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: failed,
      view: viewOf([pluginEntry]),
      preset: FormFactorPreset.tv,
    );
    failed.loads.single.fail(
      ExtensionTimedOut(pluginEntry.plugin, const Duration(seconds: 90)),
    );
    await answerLoad(tester, failed, null, alreadyAnswered: true);
    expectFocus('title-retry');

    for (final view in [
      viewOf([skyEntry('com.other')]),
      viewOf([skyEntry('com.example.plugin', state: SearchableState.failed)]),
    ]) {
      await pumpTitlePage(
        tester,
        service: FakeTitleService(),
        view: view,
        preset: FormFactorPreset.tv,
      );
      await showChange(tester);
      expectFocus('title-extensions');
    }
  });

  testWidgets('TV: OK on Retry, then the film: Play takes focus', (
    tester,
  ) async {
    final service = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      preset: FormFactorPreset.tv,
    );
    service.loads.single.fail(
      ExtensionTimedOut(pluginEntry.plugin, const Duration(seconds: 90)),
    );
    await answerLoad(tester, service, null, alreadyAnswered: true);
    expectFocus('title-retry');
    await press(tester, 'O');
    await showChange(tester);
    expect(service.loads, hasLength(2));
    await answerLoad(tester, service, aFilm());
    expectFocus('title-play');
  });

  // 4B-R3: what the title adds takes its place at once. Nothing fades in.
  testWidgets('desktop: the title lands with nothing animating', (
    tester,
  ) async {
    // As the frame's ring test reads it (1E Ruling 29; 1C Ruling 144).
    debugSemanticsDisableAnimations = false;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    final service = FakeTitleService();
    await pumpTitlePage(
      tester,
      service: service,
      view: viewOf([pluginEntry]),
      preset: FormFactorPreset.desktop,
    );
    expect(tester.hasRunningAnimations, isFalse, reason: 'loading is still');
    service.loads.single.answer(aFilm());
    await letLand(tester);
    expect(pageStateOf(tester), isA<TitleLoaded>());
    expect(tester.hasRunningAnimations, isFalse);
  });
}
