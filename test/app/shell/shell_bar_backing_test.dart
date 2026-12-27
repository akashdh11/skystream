// What the shell lays behind the system's status bar, over the real pages (plan
// 3I, Task 3I-13): a shade once the page is off its top, no higher than the bar,
// that leaves what passes to be seen and the clock to be read (the owner, 26
// December 2026); and nothing at the top, where a hero's own shade serves them.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfBottomPill, NfHero, NfTopPill, NfTvRail;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/shell_bar_backing.dart';
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/library/application/library_bookmarks.dart'
    show libraryBookmarksProvider;
import 'package:skystream/features/library/application/library_tab.dart'
    show LibraryCounts, libraryCountsProvider;
import 'package:skystream/features/title/presentation/title_screen.dart'
    show TitleScreen;

import '../../common/home/support/home_fakes.dart';
import '../../features/explore/support/explore_fakes.dart';
import '../../features/home/support/home_screen_fakes.dart';
import '../../features/library/support/shelf.dart' show filmAt;
import '../../features/search/support/held_search.dart';
import '../../support/app_golden.dart';
import '../../support/contrast.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';

const _phone = FormFactorPreset.phonePortrait;
const _sideways = FormFactorPreset.phoneLandscape;

/// The sources Search has answers of.
final _sources = [for (var i = 0; i < 6; i++) skyEntry('com.s$i', name: 'S$i')];

/// Home over its rows and Explore over its films, each with a hero, Search over
/// what "dune" found, and Library over forty bookmarks.
List<Override> _pages() {
  final others = [
    exploreFeedProvider.overrideWith(
      () => FixedExploreFeed(
        exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            hero: exploreTmdbHero(3),
            rows: {0: exploreTmdbRow(6)},
          ),
        ),
      ),
    ),
    ...searchOverrides(
      sources: FakeSearchSources(),
      views: Stream.value(viewOf(_sources)),
    ),
    heldSearch,
    KeylessTmdb().override,
    libraryCountsProvider.overrideWithValue(
      const LibraryCounts(
        downloads: AsyncData(0),
        bookmarks: AsyncData(40),
        history: AsyncData(false),
      ),
    ),
    libraryBookmarksProvider.overrideWith(
      (ref) => Stream.value([
        for (var i = 0; i < 40; i++) (bookmark: filmAt(i), progress: null),
      ]),
    ),
  ];
  final taken = {for (final override in others) override.origin};
  return [
    for (final override in homeScreenOverrides(
      choice: HomeChosen(alphaBase.id),
      view: const AsyncData(HomeProviders([alphaBase])),
      feed: rowsFeed(posters: false),
      continueWatching: const [],
    ))
      // The router harness gives its own navigator.
      if (override.origin != appNavigatorProvider &&
          !taken.contains(override.origin))
        override,
    ...others,
  ];
}

/// Pumps the app at Home in a window of [size] under a system bar of [bar] dp.
Future<RouterHarness> _pump(
  WidgetTester tester,
  FormFactorPreset preset, {
  Size? size,
  double bar = 24,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    reduceMotion: reduceMotion,
    overrides: _pages(),
  );
  final top = FakeViewPadding(top: bar * preset.devicePixelRatio);
  tester.view
    ..physicalSize = (size ?? preset.logicalSize) * preset.devicePixelRatio
    ..padding = top
    ..viewPadding = top;
  addTearDown(tester.view.reset);
  await tester.pumpAndSettle();
  app.container
      .read(heldSearchState.notifier)
      .give(heldQuery(landedSections(_sources, hits: 8)));
  await tester.pumpAndSettle();
  return app;
}

/// Goes to [tab] and waits until it is still. Library opens on its bookmarks,
/// the first of its tabs with anything in it.
Future<void> _go(
  WidgetTester tester,
  RouterHarness app,
  AppDestination tab,
) async {
  app.container.read(appNavigatorProvider).goTab(tab);
  await tester.pumpAndSettle();
}

/// Where the lists down the page on show stand, those that have somewhere to
/// scroll.
List<ScrollPosition> _lists() => [
  for (final element in find.byType(Scrollable).evaluate())
    if (element.findAncestorWidgetOfExactType<Scrollable>() == null)
      if ((element as StatefulElement).state
          case ScrollableState(:final position)
          when position.axis == Axis.vertical && position.maxScrollExtent > 0)
        position,
];

/// The band: its box, how much of it shows, by the fades over it up to the
/// shell, and its colours down it. Null where there is none.
({Rect box, double opacity, LinearGradient down})? _bandOf(
  WidgetTester tester,
) {
  final band = find.descendant(
    of: find.byType(ShellBarBacking, skipOffstage: false),
    matching: find.byType(DecoratedBox, skipOffstage: false),
    skipOffstage: false,
  );
  if (band.evaluate().isEmpty) return null;
  return (
    box: tester.getRect(band),
    opacity: _opacityOver(tester, band),
    down:
        (tester.widget<DecoratedBox>(band).decoration as BoxDecoration)
                .gradient!
            as LinearGradient,
  );
}

/// What the fades between the shell and [part] leave of it.
double _opacityOver(WidgetTester tester, Finder part) {
  var opacity = 1.0;
  tester.element(part).visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is FadeTransition) opacity *= widget.opacity.value;
    return widget is! AppShell;
  });
  return opacity;
}

/// The words of the page on show, by where each starts: not the chrome's.
Map<RenderParagraph, double> _words() => {
  for (final element in find.byType(RichText).evaluate())
    if (element.findAncestorWidgetOfExactType<NfBottomPill>() == null &&
        element.findAncestorWidgetOfExactType<NfTopPill>() == null &&
        element.findAncestorWidgetOfExactType<ShellWordmark>() == null)
      if (element.renderObject case final RenderParagraph words
          when words.hasSize && words.size.width > 0)
        words: words.localToGlobal(Offset.zero).dy,
};

void main() {
  setUpAll(loadAppTestFonts);

  // Windows low enough for the pages to have somewhere to scroll.
  for (final (preset, size, scale) in [
    for (final scale in [1.0, 2.0])
      for (final (preset, size) in const [
        (_phone, Size(360, 600)),
        (FormFactorPreset.tabletPortrait, Size(720, 800)),
        (FormFactorPreset.tabletLandscape, Size(1024, 600)),
      ])
        (preset, size, scale),
  ]) {
    testWidgets(
      'on every tab of a ${preset.name} at ${scale * 100} %: nothing at the top; a shade as high as the bar before the first line gets there, with the clock 4.5:1 over a white picture; nothing back at the top',
      (tester) async {
        const bar = 47.0;
        final app = await _pump(
          tester,
          preset,
          size: size,
          bar: bar,
          textScale: scale,
        );
        final scrolled = <AppDestination>{};
        for (final tab in AppDestination.values) {
          await _go(tester, app, tab);
          final why = tab.name;
          expect(tester.takeException(), isNull, reason: why);
          expect(_bandOf(tester)!.opacity, 0, reason: '$why at rest');
          final before = _words();
          // The first line of every page starts 8 dp under the bar or lower.
          expect(
            before.values.reduce(math.min),
            greaterThanOrEqualTo(bar + 8),
            reason: why,
          );
          for (final list in _lists()) {
            scrolled.add(tab);
            for (final to in [1.0, math.min(60.0, list.maxScrollExtent)]) {
              list.jumpTo(to);
              await tester.pumpAndSettle();
              final (:box, :opacity, :down) = _bandOf(tester)!;
              expect(opacity, 1, reason: '$why at $to');
              expect(box, Rect.fromLTWH(0, 0, size.width, bar), reason: why);
              // Down to the clock's feet, and out softly under them.
              const white = Color(0xFFFFFFFF);
              for (var y = 0.0; y <= bar * .8; y++) {
                final shade = rampAt(down, y / bar);
                expect(shade.a, lessThanOrEqualTo(.8), reason: why);
                expect(
                  contrastOf(white, Color.alphaBlend(shade, white)),
                  greaterThanOrEqualTo(4.5),
                  reason: '$why, $y dp down',
                );
              }
              expect(rampAt(down, 1).a, 0, reason: why);
            }
            list.jumpTo(0);
            await tester.pumpAndSettle();
            expect(_bandOf(tester)!.opacity, 0, reason: '$why back');
          }
        }
        // Settings and Explore may fit a tablet's window whole.
        expect(
          scrolled,
          containsAll(
            preset == _phone
                ? AppDestination.values
                : [
                    AppDestination.home,
                    AppDestination.search,
                    AppDestination.library,
                  ],
          ),
        );
      },
    );
  }

  testWidgets(
    "at the top the hero's own scrim keeps the clock and the signs 4.5:1 over a plain white picture, all along the bar and across it, on Home and Explore",
    (tester) async {
      const white = Color(0xFFFFFFFF);
      final low = <String, double>{};
      for (final (preset, size, bar) in [
        for (final bar in [24.0, 47.0, 59.0])
          for (final (preset, size) in const [
            (_phone, Size(390, 844)),
            (_phone, Size(360, 640)),
            (FormFactorPreset.tabletPortrait, Size(600, 960)),
            (FormFactorPreset.tabletPortrait, Size(834, 1194)),
            (FormFactorPreset.tabletLandscape, Size(1194, 834)),
            (FormFactorPreset.tabletLandscape, Size(960, 600)),
          ])
            (preset, size, bar),
        (_sideways, const Size(844, 390), 24.0),
        (_sideways, const Size(640, 360), 24.0),
      ]) {
        final app = await _pump(tester, preset, size: size, bar: bar);
        for (final tab in [AppDestination.home, AppDestination.explore]) {
          await _go(tester, app, tab);
          final why = '${tab.name}, ${size.width}x${size.height}, $bar dp';
          expect(_bandOf(tester)!.opacity, 0, reason: why);
          final shade = await ShadeOverWhite.of(tester);
          final art = shade.art;
          // Behind the whole bar, from edge to edge.
          expect(
            (art.top, art.left, art.right),
            (0, 0, size.width),
            reason: why,
          );
          var least = double.infinity;
          for (var y = 0.0; y < bar; y++) {
            for (final x in [0.0, .5, 1.0]) {
              least = math.min(
                least,
                contrastOf(white, shade.behind(Offset(x * size.width, y))),
              );
            }
          }
          if (least < 4.5) low[why] = least;
        }
      }
      expect(low, isEmpty);
    },
  );

  testWidgets('a tab has it from its first frame as the tab was left', (
    tester,
  ) async {
    final app = await _pump(tester, _phone);
    void go(AppDestination tab) =>
        app.container.read(appNavigatorProvider).goTab(tab);
    // Not so far that the pill or the wordmark would give way.
    _lists().single.jumpTo(10);
    await tester.pumpAndSettle();
    expect(_bandOf(tester)!.opacity, 1);
    for (var turn = 0; turn < 2; turn++) {
      go(AppDestination.explore);
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_bandOf(tester)!.opacity, 0, reason: "Explore's frame $frame");
      }
      go(AppDestination.home);
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_bandOf(tester)!.opacity, 1, reason: "Home's frame $frame");
      }
      expect(_lists().single.pixels, 10);
    }
  });

  testWidgets('Settings in two panes has it while either list is off its top', (
    tester,
  ) async {
    const preset = FormFactorPreset.tabletLandscape;
    final app = await _pump(
      tester,
      preset,
      size: const Size(1024, 600),
      textScale: 2,
    );
    await _go(tester, app, AppDestination.settings);
    // A lower window is a phone's, so a keyboard leaves so little of this one
    // that both lists have somewhere to scroll.
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * preset.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    final lists = _lists();
    expect(lists, hasLength(2));
    double shown() => _bandOf(tester)!.opacity;
    for (final (one, other) in [
      (lists.first, lists.last),
      (lists.last, lists.first),
    ]) {
      expect(shown(), 0);
      one.jumpTo(40);
      await tester.pumpAndSettle();
      expect(shown(), 1);
      other.jumpTo(40);
      await tester.pumpAndSettle();
      one.jumpTo(0);
      await tester.pumpAndSettle();
      expect(shown(), 1, reason: 'the other is still down');
      other.jumpTo(0);
      await tester.pumpAndSettle();
    }
    expect(shown(), 0);

    // Back from another tab, the list still at its top may tell first.
    for (final side in [0, 1]) {
      _lists()[side].jumpTo(40);
      await tester.pumpAndSettle();
      await _go(tester, app, AppDestination.library);
      app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(shown(), 1, reason: "list $side's frame $frame");
      }
      expect([for (final list in _lists()) list.pixels][side], 40);
      _lists()[side].jumpTo(0);
      await tester.pumpAndSettle();
      expect(shown(), 0);
    }
  });

  testWidgets(
    'it goes with the pill as a page comes over the root, and comes back with it, under a swipe held back too',
    (tester) async {
      final app = await _pump(tester, _phone, size: const Size(360, 600));
      await _go(tester, app, AppDestination.settings);
      _lists().single.jumpTo(100);
      await tester.pumpAndSettle();
      void expectWithPill(String when) {
        final band = _bandOf(tester)!.opacity;
        expect(band, inExclusiveRange(0, 1), reason: when);
        expect(
          band,
          _opacityOver(tester, find.byType(NfBottomPill, skipOffstage: false)),
          reason: when,
        );
      }

      unawaited(app.router.push<void>('/settings/general'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expectWithPill('half way in');
      await tester.pumpAndSettle();
      expect(_bandOf(tester), isNull, reason: 'the page has its own header');

      // Held part of the way back.
      final swipe = await tester.startGesture(const Offset(5, 300));
      for (var step = 0; step < 4; step++) {
        await swipe.moveBy(const Offset(40, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expectWithPill('held');
      await tester.pump(const Duration(seconds: 1));
      expectWithPill('held still');
      await swipe.moveBy(const Offset(120, 0));
      await swipe.up();
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expect(_bandOf(tester)!.opacity, 1);

      unawaited(app.router.push<void>('/settings/general'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expectWithPill('half way out');
      await tester.pumpAndSettle();
      expect(_bandOf(tester)!.opacity, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('it lies over the page and under the pill and the wordmark', (
    tester,
  ) async {
    for (final preset in [_phone, _sideways, FormFactorPreset.tabletPortrait]) {
      await _pump(tester, preset);
      // In the order they are painted, the later over the earlier.
      final painted = [
        for (final element in find.byElementPredicate((_) => true).evaluate())
          if (element.widget
              case HomeScreen() ||
                  ShellBarBacking() ||
                  ShellWordmark() ||
                  NfBottomPill() ||
                  NfTopPill())
            element.widget.runtimeType,
      ];
      expect(painted, [
        HomeScreen,
        ShellBarBacking,
        if (preset == _phone) NfBottomPill else ...[ShellWordmark, NfTopPill],
      ], reason: preset.name);
    }
  });

  testWidgets('a view with no bar has none, nor has a TV', (tester) async {
    for (final preset in [
      _phone,
      _sideways,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.desktopNarrow,
    ]) {
      await _pump(tester, preset, bar: 0);
      _lists().single.jumpTo(100);
      await tester.pumpAndSettle();
      expect(_bandOf(tester), isNull, reason: preset.name);
    }
    await _pump(tester, FormFactorPreset.tv);
    expect(find.byType(NfTvRail), findsOneWidget);
    expect(find.byType(ShellBarBacking), findsNothing);
  });

  testWidgets('a scroll of 500 dp and back shows and hides it, and builds '
      'neither it, nor the shell, nor the page', (tester) async {
    await _pump(tester, _phone);
    final list = _lists().single;
    expect(list.maxScrollExtent, greaterThan(500));
    final built = <Type>[];
    debugOnRebuildDirtyWidget = (element, _) {
      final widget = element.widget;
      if (widget is AppShell ||
          widget is HomeScreen ||
          widget is NfHero ||
          widget is ShellBarBacking ||
          element.findAncestorWidgetOfExactType<ShellBarBacking>() != null) {
        built.add(widget.runtimeType);
      }
    };
    try {
      for (var to = 0.0; to <= 500; to += 25) {
        list.jumpTo(to);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(_bandOf(tester)!.opacity, 1);
      for (var to = 500.0; to >= 0; to -= 25) {
        list.jumpTo(to);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    expect(built, isEmpty);
    expect(_bandOf(tester)!.opacity, 0);
  });

  testWidgets('it fades, but not under Reduce Motion', (tester) async {
    for (final reduceMotion in [false, true]) {
      await _pump(tester, _phone, reduceMotion: reduceMotion);
      final list = _lists().single;
      for (final (to, end) in [(30.0, 1.0), (0.0, 0.0)]) {
        list.jumpTo(to);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          _bandOf(tester)!.opacity,
          reduceMotion ? end : inExclusiveRange(0, 1),
          reason: 'to $to, reduced: $reduceMotion',
        );
        await tester.pumpAndSettle();
        expect(_bandOf(tester)!.opacity, end);
      }
    }
  });

  testWidgets('a tap on the bar reaches the page, with the band and without', (
    tester,
  ) async {
    for (final to in [0.0, 20.0]) {
      await _pump(tester, _phone, bar: 47);
      _lists().single.jumpTo(to);
      await tester.pumpAndSettle();
      expect(_bandOf(tester)!.opacity, to == 0 ? 0 : 1);
      // The hero's art lies there, whose tap opens its title.
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget, reason: 'at $to');
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(
      find.descendant(
        of: find.byType(ShellBarBacking),
        matching: find.byType(Focus),
      ),
      findsNothing,
    );
  });

  for (final tab in [AppDestination.home, AppDestination.settings]) {
    testWidgets('golden: the status bar over ${tab.name} scrolled', (
      tester,
    ) async {
      final app = await _pump(
        tester,
        _phone,
        size: const Size(390, 600),
        bar: 47,
      );
      await _go(tester, app, tab);
      _lists().single.jumpTo(100);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile('goldens/shell_bar_${tab.name}.png'),
      );
    }, skip: skipGoldens);
  }
}
