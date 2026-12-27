// Task 1E-5: the container that mounts only the current tab. The first test is
// the brief's: an inactive tab holds no widgets and no decoded images, and
// coming back restores its scroll and focus. The rest pin, through the real
// CurrentTabContainer, TabMemory and TabPage, what 1E-1's spike pinned for a bare
// builder, and what the tabs keep through a switch. TabMemory's and TabPage's own
// tests are in tab_memory_test.dart. Task 3B-9 adds a group: what a tab switch
// frees of the image cache, and when (Ruling 3B-20).
//
// Plan 3E (Task 3E-9b; Ruling 3E-5; the pre-flight's M10, its re-review's N4
// and N5) adds the last group: the container hears Home's feed through a weak
// listener, and when the feed reads HomeFeedDropped it forgets Home's root
// page's bucket and focus memory. Its case runs under a provider container of
// its own over a fixed feed; every other case pumps the container with no
// provider scope, where it listens to nothing (N4).
//
// Plan 3F (Task 3F-13b; Ruling 3F-18) adds a group for Explore's feed, which
// the container hears as it hears Home's: at ExploreFeedDropped it forgets
// Explore's root page's bucket and focus memory, and no other page, by each
// of the three ways the real feed drops; and its listener is weak. Its cases
// put Explore at branch 2, `AppDestination.explore`'s, as the route table
// does. Ruling 3F-82 (I2, I3) adds one more: a forget reaches a root page
// that is mounted, as under a page over the shell, which builds its screen
// afresh on the new bucket; and only that root's page hears it.
import 'dart:async' show Completer, unawaited;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui show Image;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Consumer, ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nightfall/nightfall.dart' show FocusMemory, InitialFocus;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, MemoryPressureLevel;
import 'package:sky_data/sky_data.dart' show AniListTitleLanguage;
import 'package:skystream/app/shell/tab_memory.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart'
    show ExploreFilters, ExploreMode, kExploreDefaultLanguage;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../features/explore/support/explore_fakes.dart'
    show ExploreScript, exploreClientOverrides;
import '../support/test_preferences.dart';
import 'support/shell_harness.dart';

/// A 1×1 transparent PNG: a real image, so it decodes, and stays live while a
/// widget shows it.
final Uint8List kTransparentImage = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

GoRouter _router() => GoRouter(
  initialLocation: '/a',
  routes: [
    StatefulShellRoute(
      navigatorContainerBuilder: (c, shell, children) =>
          CurrentTabContainer(navigationShell: shell, children: children),
      builder: (c, s, shell) => shell,
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/a',
              builder: (c, s) => TabPage(
                pageKey: s.pageKey,
                child: InitialFocus(
                  stopId: 'a0',
                  child: ListView(
                    key: const PageStorageKey('list'),
                    children: [
                      for (var i = 0; i < 30; i++)
                        TestStop(
                          'a$i',
                          order: i,
                          size: const Size(300, 60),
                          child: Image.memory(kTransparentImage),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/b',
              builder: (c, s) => const TestStop('b0', size: Size(60, 60)),
            ),
          ],
        ),
      ],
    ),
  ],
);

// What the tests after the brief's share.

/// A page that tells when its State is built, so a State that was kept can be
/// told from one that was built anew.
class _Page extends StatefulWidget {
  const _Page(this.label, this.built);
  final String label;
  final List<String> built;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    widget.built.add(widget.label);
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}

/// Two tabs: `/a` with a page `/a/sub` that can be pushed on it, and `/b`. Every
/// page is wrapped in [TabPage], as every tab route is.
GoRouter _stackRouter(List<String> built) => shellRouter([
  shellTab(
    '/a',
    (s) => TabPage(pageKey: s.pageKey, child: _Page('a', built)),
    routes: [
      GoRoute(
        path: 'sub',
        builder: (c, s) =>
            TabPage(pageKey: s.pageKey, child: _Page('a-sub', built)),
      ),
    ],
  ),
  shellTab('/b', (s) => TabPage(pageKey: s.pageKey, child: _Page('b', built))),
]);

/// A long list that remembers its offset under a [PageStorageKey], as a screen's
/// does. Every page uses the same key, as screens do: what keeps their offsets
/// apart is the page's own storage.
Widget _list(String label) => ListView(
  key: const PageStorageKey<String>('list'),
  children: [
    for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('$label $i')),
  ],
);

/// Two tabs, `/a` with a pushable `/a/sub`, each a [_list]. [remember] wraps the
/// pages in [TabPage]; without it they keep only what their route keeps.
GoRouter _listRouter({required bool remember}) {
  Widget screen(GoRouterState s, String label) => remember
      ? TabPage(pageKey: s.pageKey, child: _list(label))
      : _list(label);
  return shellRouter([
    shellTab(
      '/a',
      (s) => screen(s, 'a'),
      routes: [GoRoute(path: 'sub', builder: (c, s) => screen(s, 'a-sub'))],
    ),
    shellTab('/b', (s) => const Text('b')),
  ]);
}

/// Two tabs: `/a`, a list, and `/b` with pages `/b/:id` to push on it, each a
/// list. Every page is in a [TabPage], as every tab route is.
GoRouter _pagesRouter() => shellRouter([
  shellTab('/a', (s) => TabPage(pageKey: s.pageKey, child: _list('a'))),
  shellTab(
    '/b',
    (s) => TabPage(pageKey: s.pageKey, child: const Text('b')),
    routes: [
      GoRoute(
        path: ':id',
        builder: (c, s) => TabPage(
          pageKey: s.pageKey,
          child: _list('b-${s.pathParameters['id']}'),
        ),
      ),
    ],
  ),
]);

/// One tab, `/a`, with a page `/a/sub` that is reached by `go`: a long list of
/// focus stops, `sub0` its initial one.
GoRouter _reopenRouter() => shellRouter([
  shellTab(
    '/a',
    (s) => TabPage(pageKey: s.pageKey, child: const Text('root')),
    routes: [
      GoRoute(
        path: 'sub',
        builder: (c, s) => TabPage(
          pageKey: s.pageKey,
          child: InitialFocus(
            stopId: 'sub0',
            child: ListView(
              key: const PageStorageKey<String>('list'),
              children: [
                for (var i = 0; i < 30; i++)
                  TestStop('sub$i', order: i, size: const Size(300, 60)),
              ],
            ),
          ),
        ),
      ),
    ],
  ),
]);

/// The rows of the list [label] that are built: `a 3`, `a-sub 7`. A row that is
/// scrolled out of reach is not built, so which ones are depends on the offset.
Finder _rows(String label) => find.textContaining(RegExp('^$label \\d+\$'));

/// The scroll offset of the one list on show.
double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

Future<void> _scroll(WidgetTester tester, double by) async {
  await tester.drag(find.byType(ListView), Offset(0, -by));
  await tester.pumpAndSettle();
}

// What the tests of the trim share (Ruling 3B-20).

/// A picture of its own: a copy of [kTransparentImage]. `MemoryImage` compares
/// its bytes by identity, so each copy is a key of its own in the image cache.
Uint8List _picture() => Uint8List.fromList(kTransparentImage);

/// The [Image] of [bytes], as a card shows its art.
Widget _image(Uint8List bytes) => Image.memory(bytes, width: 60, height: 60);

/// Two tabs whose root pages show [a] and [b], and `/a` with a page `/a/sub`
/// to push on it, which shows no picture. Every page is in a [TabPage], as
/// every tab route is.
GoRouter _picturesRouter({required Widget a, required Widget b}) =>
    shellRouter([
      shellTab(
        '/a',
        (s) => TabPage(pageKey: s.pageKey, child: a),
        routes: [
          GoRoute(
            path: 'sub',
            builder: (c, s) =>
                TabPage(pageKey: s.pageKey, child: const Text('a-sub')),
          ),
        ],
      ),
      shellTab('/b', (s) => TabPage(pageKey: s.pageKey, child: b)),
    ]);

/// Empties the image cache, which is the app's one and every test's: of its
/// entries, its loads on their way and its live images.
void _emptyImageCache() => PaintingBinding.instance.imageCache
  ..clear()
  ..clearLiveImages();

/// What the image cache knows of the picture [bytes].
ImageCacheStatus _status(Uint8List bytes) =>
    PaintingBinding.instance.imageCache.statusForKey(MemoryImage(bytes));

/// The decode that the [Image] of [bytes] paints, or null while it is on its
/// way.
ui.Image? _painted(WidgetTester tester, Uint8List bytes) => tester
    .widget<RawImage>(
      find.descendant(
        of: find.image(MemoryImage(bytes)),
        matching: find.byType(RawImage),
      ),
    )
    .image;

/// How many handles are open on the decode that [picture] is a handle of,
/// whether or not [picture] itself is still open.
int _openHandles(ui.Image picture) =>
    picture.debugGetOpenHandleStackTraces()!.length;

// What the drop's case shares (plan 3E, Ruling 3E-5).

/// Home's feed held at what the case gives ([emit]), each build counted in
/// [builds]: the shell's listener is weak, so it builds nothing.
final class _HeldFeed extends HomeFeed {
  _HeldFeed(this._first, this.builds);

  final HomeFeedState _first;

  /// How many times a feed of the case was built.
  final List<HomeFeedState> builds;

  @override
  HomeFeedState build() {
    builds.add(_first);
    return _first;
  }

  /// Gives [next], as the feed's own changes do.
  void emit(HomeFeedState next) => state = next;
}

/// A made-up provider's home at [phase], of [sections] sections.
HomeFeedShown _home(HomeFeedPhase phase, {int sections = 1}) => HomeFeedShown(
  providerId: 'skystream:dev.skystream.shell.home',
  name: 'Home Provider',
  sections: [
    for (var s = 1; s <= sections; s++) HomeSection('Section $s', const []),
  ],
  phase: phase,
);

/// Two tabs, Home's at branch 0 (`AppDestination.home`'s), with a page
/// `/a/sub` to push on it, and `/b`. Each tab's first page is a root
/// [TabPage], as the route table makes the five tab roots, and each page a
/// [_list]; [pages] gets a context inside each, by its label, as it is built.
GoRouter _homeRouter(Map<String, BuildContext> pages) {
  Widget page(GoRouterState s, String label, {bool root = false}) => TabPage(
    pageKey: s.pageKey,
    root: root,
    child: Builder(
      builder: (c) {
        pages[label] = c;
        return _list(label);
      },
    ),
  );
  return shellRouter([
    shellTab(
      '/a',
      (s) => page(s, 'a', root: true),
      routes: [GoRoute(path: 'sub', builder: (c, s) => page(s, 'a-sub'))],
    ),
    shellTab('/b', (s) => page(s, 'b', root: true)),
  ]);
}

/// The page key of the page that [context] is in.
LocalKey _keyOf(BuildContext context) =>
    FocusMemory.routeKeyOf(context) as LocalKey;

/// Explore's feed held at what the case gives ([emit]), each build counted
/// in [builds], and its leave and its return noted in [calls]: the shell's
/// listener is weak, so it builds nothing and keeps nothing active.
final class _HeldExplore extends ExploreFeed {
  _HeldExplore(this.builds);

  /// How many times a feed of the case was built.
  final List<ExploreFeedState> builds;

  /// `onCancel` and `onResume`, in order: the feed left with no active
  /// listener, and given one back.
  final calls = <String>[];

  @override
  ExploreFeedState build() {
    ref
      ..onCancel(() => calls.add('onCancel'))
      ..onResume(() => calls.add('onResume'));
    final first = _explore();
    builds.add(first);
    return first;
  }

  /// Gives [next], as the feed's own changes do.
  void emit(ExploreFeedState next) => state = next;
}

/// Explore's feed, live, in TMDB mode, each mode's page at its own
/// generation, from [generation] on: no row, and nothing asked.
ExploreFeedLive _explore({int generation = 1}) {
  ExploreModeFeed page(int generation) => ExploreModeFeed(
    filters: const ExploreFilters(),
    generation: generation,
    key: ExploreKeyState.usable,
    hero: const ExploreHeroIdle(),
    rows: const [],
  );
  return ExploreFeedLive(
    mode: ExploreMode.tmdb,
    language: kExploreDefaultLanguage,
    titleLanguage: AniListTitleLanguage.english,
    tmdb: page(generation),
    anime: page(generation + 1),
  );
}

/// Three tabs, as the route table's first three: `/a` at Home's branch, 0,
/// `/b` at Search's, 1, and `/c` at Explore's, 2, with a page `/c/sub` to
/// push on it; and `/cover`, a page over the shell, as a title page is.
/// Each tab's first page is a root [TabPage], and each page a [_list];
/// with [watch], Explore's root watches Explore's feed, as Explore's
/// screen does through its controller. [pages] gets a context inside each
/// page, by its label, as it is built.
GoRouter _exploreRouter(Map<String, BuildContext> pages, {bool watch = false}) {
  Widget page(
    GoRouterState s,
    String label, {
    bool root = false,
    bool watching = false,
  }) => TabPage(
    pageKey: s.pageKey,
    root: root,
    child: Consumer(
      builder: (c, ref, _) {
        if (watching) ref.watch(exploreFeedProvider);
        pages[label] = c;
        return _list(label);
      },
    ),
  );
  return shellRouter(
    [
      shellTab('/a', (s) => page(s, 'a', root: true)),
      shellTab('/b', (s) => page(s, 'b', root: true)),
      shellTab(
        '/c',
        (s) => page(s, 'c', root: true, watching: watch),
        routes: [GoRoute(path: 'sub', builder: (c, s) => page(s, 'c-sub'))],
      ),
    ],
    over: [GoRoute(path: '/cover', builder: (c, s) => const Text('cover'))],
  );
}

/// A critical memory warning on [container]'s bus, as the platform gives
/// one, with talker's line for it kept off the console.
void _warn(ProviderContainer container) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    container
        .read(memoryPressureBusProvider)
        .emit(MemoryPressureLevel.critical);
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// The ways Explore's feed drops (Ruling 3F-18), the second and the third
/// each by a tab and by a cover.
enum _ExploreDrop {
  away('at once while another tab shows'),
  left('once Explore is left for another tab'),
  covered('at once under a covering page'),
  leftByCover('once a covering page hides Explore');

  const _ExploreDrop(this.why);

  /// What the way is, in a reason's words.
  final String why;
}

/// Lands the decode of [bytes]: a real one, since under the fake clock a decode
/// never finishes (1E Ruling 36). A shown picture's load is the one its [Image]
/// started, which this waits for. A picture that nothing shows is loaded here,
/// and the image cache alone keeps it, as it keeps the art of a card that
/// scrolled out of a rail (1F Ruling 18).
///
/// An [Image] that waits for the picture paints it in the next frame.
///
/// A decode that fails fails the test, through `runAsync`, rather than leave it
/// waiting.
Future<void> _decode(WidgetTester tester, Uint8List bytes) async {
  await tester.runAsync(() async {
    final stream = MemoryImage(bytes).resolve(ImageConfiguration.empty);
    final landed = Completer<void>();
    final listener = ImageStreamListener(
      (info, _) {
        info.dispose();
        if (!landed.isCompleted) landed.complete();
      },
      onError: (error, stack) {
        if (!landed.isCompleted) landed.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    try {
      await landed.future;
    } finally {
      stream.removeListener(listener);
    }
  });
}

void main() {
  for (final preset in FormFactorPreset.values) {
    for (final dir in TextDirection.values) {
      testWidgets(
        '${preset.name}, ${dir.name}: an inactive tab holds nothing, and coming back restores its scroll and focus',
        (tester) async {
          final router = _router();
          addTearDown(router.dispose);
          // each variant starts with no image
          PaintingBinding.instance.imageCache
            ..clear()
            ..clearLiveImages();
          await pumpNfRouter(
            tester,
            (_) => router,
            preset: preset,
            textDirection: dir,
          );
          // A real decode: under the fake clock a decode never finishes, and a
          // pending image stays live after its widget goes (1E Ruling 36).
          await tester.runAsync(
            () => precacheImage(
              MemoryImage(kTransparentImage),
              tester.element(find.byType(ListView)),
            ),
          );
          await tester.pumpAndSettle();
          if (preset.isTv) {
            // the remote scrolls by moving focus
            await press(tester, 'DDDDDDDDDDDD');
          } else {
            await tester.drag(find.byType(ListView), const Offset(0, -600));
            await tester.pumpAndSettle();
          }
          final offset = tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position
              .pixels;
          expect(offset, greaterThan(0));
          final focused = focusedStopId();
          expect(
            PaintingBinding.instance.imageCache.liveImageCount,
            greaterThan(0),
          );
          router.go('/b');
          await tester.pumpAndSettle();
          expect(find.byType(ListView, skipOffstage: false), findsNothing);
          expect(PaintingBinding.instance.imageCache.liveImageCount, 0);
          tester
              .state<StatefulNavigationShellState>(
                find.byType(StatefulNavigationShell),
              )
              .goBranch(0);
          await tester.pumpAndSettle();
          expect(
            tester
                .state<ScrollableState>(find.byType(Scrollable))
                .position
                .pixels,
            offset,
          );
          if (preset.isTv) expectFocus(focused!);
        },
      );
    }
  }

  group('what the container mounts', () {
    testWidgets(
      'switching away unmounts the branch; switching back builds a new State for its top page, with the stack under it',
      (tester) async {
        final built = <String>[];
        final router = _stackRouter(built);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        expect(find.text('a-sub'), findsOneWidget);
        expect(
          find.text('a', skipOffstage: false),
          findsOneWidget,
          reason: 'the page under the pushed one is kept built',
        );
        expect(built, ['a', 'a-sub']);

        await goBranch(tester, 1);
        expect(find.text('b'), findsOneWidget);
        expect(
          find.text('a', skipOffstage: false),
          findsNothing,
          reason: 'the stack of the inactive tab is not mounted',
        );
        expect(find.text('a-sub', skipOffstage: false), findsNothing);

        await goBranch(tester, 0);
        expect(find.text('a-sub'), findsOneWidget);
        expect(
          find.text('b', skipOffstage: false),
          findsNothing,
          reason: 'the tab that was left is unmounted in its turn',
        );
        expect(
          built.where((c) => c == 'a-sub'),
          hasLength(2),
          reason:
              'a new State for the top page: the branch was really unmounted',
        );
        expect(
          built.where((c) => c == 'a'),
          hasLength(2),
          reason: 'and for the page under it: its stack comes from go_router, not from the tree',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('a'), findsOneWidget);
        expect(find.text('a-sub', skipOffstage: false), findsNothing);
      },
    );
  });

  group('what the tab keeps', () {
    testWidgets(
      'a page that is pushed on a tab keeps its scroll through a tab switch too, apart from the page under it',
      (tester) async {
        final router = _listRouter(remember: true);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _scroll(tester, 300);
        final root = _offset(tester);
        expect(root, greaterThan(0));
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        expect(
          _rows('a-sub'),
          findsWidgets,
          reason: 'the pushed page is on top',
        );
        expect(_offset(tester), 0, reason: 'a new page starts at the top');
        await _scroll(tester, 200);
        final pushed = _offset(tester);
        expect(pushed, greaterThan(0));
        expect(pushed, isNot(root));

        await goBranch(tester, 1);
        await goBranch(tester, 0);
        expect(_rows('a-sub'), findsWidgets, reason: 'the pushed page is back');
        expect(_offset(tester), pushed);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_rows('a-sub'), findsNothing);
        expect(_rows('a'), findsWidgets, reason: 'the tab\'s root is back');
        expect(_offset(tester), root);
      },
    );

    testWidgets(
      'without TabPage a rebuilt tab starts at the top: a route\'s own storage dies with the route',
      (tester) async {
        final router = _listRouter(remember: false);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _scroll(tester, 300);
        expect(_offset(tester), greaterThan(0));
        await goBranch(tester, 1);
        await goBranch(tester, 0);
        expect(_offset(tester), 0);
      },
    );
  });

  // 1E Ruling 41: a page's memory ends with the page. A page that is pushed has
  // a key of its own each time, so what its popping leaves behind would only
  // ever push a live page out of the 32 buckets.
  group('what ends with a page', () {
    testWidgets(
      'pages pushed and popped in another tab never push a tab root out of the memory',
      (tester) async {
        final router = _pagesRouter();
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _scroll(tester, 300);
        final root = _offset(tester);
        expect(root, greaterThan(0));

        await goBranch(tester, 1);
        for (var i = 0; i < 40; i++) {
          unawaited(router.push('/b/$i'));
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        await goBranch(tester, 0);
        expect(
          _offset(tester),
          root,
          reason: '40 pages came and went, and the memory keeps 32 buckets',
        );
      },
    );

    testWidgets(
      'pages that replace one another in another tab never push a tab root out of the memory',
      (tester) async {
        final router = _pagesRouter();
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _scroll(tester, 300);
        final root = _offset(tester);
        expect(root, greaterThan(0));

        await goBranch(tester, 1);
        unawaited(router.push('/b/0'));
        await tester.pumpAndSettle();
        for (var i = 1; i <= 40; i++) {
          unawaited(router.pushReplacement('/b/$i'));
          await tester.pumpAndSettle();
        }
        expect(_rows('b-40'), findsWidgets, reason: 'the last one is on top');
        await goBranch(tester, 0);
        expect(
          _offset(tester),
          root,
          reason: '41 pages came and went, and the memory keeps 32 buckets',
        );
      },
    );

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      testWidgets(
        '${preset.name}: a page opened again by go after a pop starts at the top${preset.isTv ? ', on its initial stop' : ''}',
        (tester) async {
          final router = _reopenRouter();
          addTearDown(router.dispose);
          await pumpNfRouter(tester, (_) => router, preset: preset);
          router.go('/a/sub');
          await tester.pumpAndSettle();
          if (preset.isTv) {
            await press(tester, 'DDDDDDDDDDDD');
            expectFocus('sub12');
          } else {
            await _scroll(tester, 600);
          }
          expect(_offset(tester), greaterThan(0));

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(ListView, skipOffstage: false), findsNothing);
          router.go('/a/sub');
          await tester.pumpAndSettle();
          expect(
            _offset(tester),
            0,
            reason: 'a page that is opened again is a new page',
          );
          if (preset.isTv) {
            expectFocus('sub0');
          }
        },
      );
    }
  });

  // Ruling 3B-20 (D7): the container trims the image cache as a tab switch is
  // built, before the new tab resolves its art. The old tab's decodes are gone
  // by the end of that frame, since its Images go with it, and the new tab's
  // loads, on their way at the trim, still enter the cache. A trim after the
  // frame would drop those on their way, and they would never enter it (F§3.5).
  group('what a tab switch frees', () {
    setUp(_emptyImageCache);
    tearDown(_emptyImageCache);

    testWidgets(
      "a tab switch frees the old tab's decodes by the end of the switch's frame: no keep-alive entry, no live image, no open handle, and no frame of its own",
      (tester) async {
        final shown = _picture();
        final gone = _picture();
        final showGone = ValueNotifier(true);
        addTearDown(showGone.dispose);
        // Whether a frame has been asked for by the end of the switch's frame.
        // The new tab reads it in a callback it adds as it is built, so after
        // the trim, which comes before that build, and after any callback the
        // container adds. Not once the frame is over: the focus that moves
        // into the new tab then asks for a frame, in the microtasks after the
        // frame, with or without a trim.
        bool? askedForFrame;
        final router = _picturesRouter(
          a: Column(
            children: [
              _image(shown),
              ValueListenableBuilder<bool>(
                valueListenable: showGone,
                builder: (c, on, _) => on ? _image(gone) : const SizedBox(),
              ),
            ],
          ),
          b: Builder(
            builder: (context) {
              SchedulerBinding.instance.addPostFrameCallback(
                (_) =>
                    askedForFrame = SchedulerBinding.instance.hasScheduledFrame,
              );
              return const Text('b');
            },
          ),
        );
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _decode(tester, shown);
        await _decode(tester, gone);
        await tester.pump();
        final shownPicture = _painted(tester, shown)!;
        final gonePicture = _painted(tester, gone)!;
        // One card goes, as a card that scrolls out of a rail does: the cache
        // keeps its decode for the scroll back (1F Ruling 18).
        showGone.value = false;
        await tester.pumpAndSettle();
        final cache = PaintingBinding.instance.imageCache;
        expect(
          [
            cache.currentSize,
            cache.liveImageCount,
            _status(gone).live,
            tester.binding.hasScheduledFrame,
          ],
          [2, 1, false, false],
          reason: 'two decodes kept, one of them shown, and nothing to draw',
        );
        expect([
          _openHandles(shownPicture),
          _openHandles(gonePicture),
        ], everyElement(isPositive));

        shellState(tester).goBranch(1);
        await tester.pump(); // the switch's frame, and no other
        expect(find.text('b'), findsOneWidget);
        expect(
          [
            cache.currentSize,
            cache.liveImageCount,
            _openHandles(shownPicture),
            _openHandles(gonePicture),
            askedForFrame,
          ],
          [0, 0, 0, 0, false],
          reason:
              'no keep-alive entry, no live image, no open handle on either '
              'decode, and no frame asked for',
        );
      },
    );

    testWidgets(
      'a load the new tab starts as it is shown still enters the image cache',
      (tester) async {
        final old = _picture();
        final incoming = _picture();
        final router = _picturesRouter(a: _image(old), b: _image(incoming));
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _decode(tester, old);
        await tester.pump();

        shellState(tester).goBranch(1);
        // The switch's frame: the new tab resolves its picture as it is built.
        await tester.pump();
        expect(
          [_painted(tester, incoming), _status(incoming).live],
          [isNull, isTrue],
          reason: 'its load started with the tab, and is on its way',
        );
        await _decode(tester, incoming);
        await tester.pump();
        expect(_painted(tester, incoming), isNotNull);
        expect(
          PaintingBinding.instance.imageCache
              .statusForKey(MemoryImage(incoming))
              .keepAlive,
          isTrue,
          reason: 'kept for the scroll back, with nothing to decode again',
        );
      },
    );

    // The 3B-9 review's M3 (Ruling 3B-58): a switch back to a tab before the
    // one shown trims as a switch on does. A trim made only on a switch to a
    // later tab passed every switch from tab 0 to tab 1.
    testWidgets(
      "a switch back, from tab 1 to tab 0, frees tab 1's decodes by the end of the switch's frame",
      (tester) async {
        final first = _picture();
        final second = _picture();
        final router = _picturesRouter(a: _image(first), b: _image(second));
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _decode(tester, first);
        await tester.pump();
        shellState(tester).goBranch(1);
        await tester.pump();
        await _decode(tester, second);
        await tester.pump();
        final secondPicture = _painted(tester, second)!;
        expect(
          [_status(second).keepAlive, _status(second).live],
          [true, true],
          reason: 'tab 1 shows its decode, which the cache keeps',
        );

        shellState(tester).goBranch(0);
        await tester.pump(); // the switch's frame
        expect(find.byType(Image), findsOneWidget, reason: 'tab 0 alone');
        expect(
          [
            _status(second).keepAlive,
            _status(second).live,
            _openHandles(secondPicture),
          ],
          [false, false, 0],
          reason:
              "tab 1's decode left with it: no keep-alive entry, no live "
              'image and no open handle',
        );
      },
    );

    testWidgets('a decode both tabs show stays in the cache', (tester) async {
      final both = _picture();
      final oldOnly = _picture();
      final router = _picturesRouter(
        a: Column(children: [_image(both), _image(oldOnly)]),
        b: _image(both),
      );
      addTearDown(router.dispose);
      await pumpNfRouter(tester, (_) => router);
      await _decode(tester, both);
      await _decode(tester, oldOnly);
      await tester.pump();
      final picture = _painted(tester, both)!;

      shellState(tester).goBranch(1);
      await tester.pump(); // the switch's frame
      expect(
        _painted(tester, both)?.isCloneOf(picture),
        isTrue,
        reason: 'the new tab paints the old one\'s decode at once',
      );
      expect(
        [
          _status(both).keepAlive,
          _status(both).live,
          _status(oldOnly).keepAlive,
          _status(oldOnly).live,
        ],
        [true, true, false, false],
        reason: 'the shared decode is kept, and the old tab\'s own one went',
      );
    });

    testWidgets(
      "a page pushed and popped on the tab, a return to the tab's own root, and the first build trim nothing",
      (tester) async {
        // A decode that the cache keeps and nothing shows, from before the
        // shell's first build: any trim drops it. The root page's own picture
        // would not show a trim on a push: the page resolves it again as the
        // pushed page covers it, which puts it back in the cache.
        final kept = _picture();
        await _decode(tester, kept);
        final shown = _picture();
        final router = _picturesRouter(a: _image(shown), b: const Text('b'));
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await _decode(tester, shown);
        await tester.pump();
        void expectNoTrim(String after) => expect(
          [_status(kept).keepAlive, _status(shown).keepAlive],
          [true, true],
          reason: 'after $after',
        );
        expectNoTrim('the first build');

        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        expect(find.text('a-sub'), findsOneWidget);
        expectNoTrim('a push');

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('a-sub', skipOffstage: false), findsNothing);
        expectNoTrim('a pop');

        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        // The tab's own item chosen again, as `ShellBranchSwitcher.goTab`
        // does it: the tab goes back to its root.
        shellState(tester).goBranch(0, initialLocation: true);
        await tester.pumpAndSettle();
        expect(find.text('a-sub', skipOffstage: false), findsNothing);
        expect(find.image(MemoryImage(shown)), findsOneWidget);
        expectNoTrim("a return to the tab's own root");
      },
    );
  });

  // Plan 3E (Ruling 3E-5; M10, N5): a drop of Home's feed is the owner's
  // reload, so Home's own memory goes with it: the container, which owns the
  // tabs' memory, hears the feed through a weak listener, and at
  // HomeFeedDropped forgets the bucket and the focus memory of the page that
  // TabMemory.rootKeyOf(AppDestination.home.branchIndex) names. Here Home is
  // branch 0, the feed is held, and Home's tab is not on show as it drops, as
  // after a warning while another tab is current. home_return_test.dart walks
  // the three ways the real feed drops over the real Home.
  group("Home's place after its feed drops", () {
    testWidgets(
      "when Home's feed reads HomeFeedDropped, Home's root page's offsets and focus memory are forgotten, and no other page's; a refresh or a landing forgets nothing",
      (tester) async {
        final builds = <HomeFeedState>[];
        final container = ProviderContainer.test(
          overrides: [
            homeFeedProvider.overrideWith(
              () => _HeldFeed(_home(HomeFeedPhase.loaded), builds),
            ),
          ],
        );
        final pages = <String, BuildContext>{};
        final router = _homeRouter(pages);
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          above: (app) =>
              UncontrolledProviderScope(container: container, child: app),
        );
        expect(
          builds,
          isEmpty,
          reason: "the container's listener is weak: it builds no feed",
        );

        // Home's root scrolled, with a stop remembered; a page pushed on
        // Home's tab, scrolled, with its own; and another tab's root, the
        // same.
        await _scroll(tester, 300);
        final homeOffset = _offset(tester);
        final home = _keyOf(pages['a']!);
        final memory = TabMemory.maybeOf(pages['a']!)!;
        final focus = FocusMemory.of(pages['a']!);
        focus.remember(home, 'row', 'home-stop');
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        await _scroll(tester, 200);
        final pushedOffset = _offset(tester);
        final pushed = _keyOf(pages['a-sub']!);
        expect(pushed, isNot(home), reason: 'a page of its own');
        focus.remember(pushed, 'row', 'pushed-stop');
        await goBranch(tester, 1);
        await _scroll(tester, 400);
        final otherOffset = _offset(tester);
        final other = _keyOf(pages['b']!);
        focus.remember(other, 'row', 'other-stop');
        expect(memory.rootKeyOf(0), home, reason: "Home's root, as noted");

        final feed = container.read(homeFeedProvider.notifier) as _HeldFeed;
        final homeBucket = memory.bucketFor(home);
        final pushedBucket = memory.bucketFor(pushed);
        final otherBucket = memory.bucketFor(other);
        // A refresh, and a landing, forget nothing.
        feed
          ..emit(_home(HomeFeedPhase.loading))
          ..emit(_home(HomeFeedPhase.loaded, sections: 2));
        await tester.pump();
        expect(memory.bucketFor(home), same(homeBucket), reason: 'a landing');
        expect(focus.lastStop(home, 'row'), 'home-stop');

        // The drop forgets Home's root page, and it alone.
        feed.emit(const HomeFeedDropped());
        await tester.pump();
        expect(
          memory.bucketFor(home),
          isNot(same(homeBucket)),
          reason: "Home's root's offsets went",
        );
        expect(focus.lastStop(home, 'row'), isNull, reason: 'and its focus');
        expect(memory.bucketFor(pushed), same(pushedBucket));
        expect(focus.lastStop(pushed, 'row'), 'pushed-stop');
        expect(memory.bucketFor(other), same(otherBucket));
        expect(focus.lastStop(other, 'row'), 'other-stop');

        // What a person sees: the other tab and the pushed page where they
        // were, and Home's root at its top.
        expect(_offset(tester), otherOffset);
        await goBranch(tester, 0);
        expect(_rows('a-sub'), findsWidgets);
        expect(_offset(tester), pushedOffset);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_rows('a'), findsWidgets, reason: "Home's root is back");
        expect(_offset(tester), 0, reason: 'at its top, a fresh Home');
        expect([
          homeOffset,
          pushedOffset,
          otherOffset,
        ], everyElement(isPositive));
        expect(builds, hasLength(1), reason: "the case's own read built it");
      },
    );
  });

  // Plan 3F (Task 3F-13b; Ruling 3F-18): a drop of Explore's feed is a
  // reload too, so the container hears Explore's feed as it hears Home's,
  // weakly, and at ExploreFeedDropped forgets Explore's root page, the one
  // TabMemory.rootKeyOf names for Explore's branch, 2. The first case holds
  // both feeds; the second runs the real Explore feed under a root page
  // that watches it, as Explore's screen does; the third holds Explore's
  // alone. explore_return_test.dart walks the drops over the real Explore.
  group("Explore's place after its feed drops", () {
    testWidgets(
      "at ExploreFeedDropped the container forgets Explore's root page, its bucket and its focus memory, and no other page",
      (tester) async {
        final homeBuilds = <HomeFeedState>[];
        final exploreBuilds = <ExploreFeedState>[];
        final container = ProviderContainer.test(
          overrides: [
            homeFeedProvider.overrideWith(
              () => _HeldFeed(_home(HomeFeedPhase.loaded), homeBuilds),
            ),
            exploreFeedProvider.overrideWith(() => _HeldExplore(exploreBuilds)),
          ],
        );
        final pages = <String, BuildContext>{};
        final router = _exploreRouter(pages);
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          above: (app) =>
              UncontrolledProviderScope(container: container, child: app),
        );

        // Home's root, Explore's root, a page pushed on Explore's tab and
        // another tab's root, each scrolled, each with a stop remembered.
        await _scroll(tester, 300);
        final homeOffset = _offset(tester);
        final home = _keyOf(pages['a']!);
        final memory = TabMemory.maybeOf(pages['a']!)!;
        final focus = FocusMemory.of(pages['a']!);
        focus.remember(home, 'row', 'home-stop');
        await goBranch(tester, AppDestination.explore.branchIndex);
        await _scroll(tester, 250);
        final exploreOffset = _offset(tester);
        final explore = _keyOf(pages['c']!);
        focus.remember(explore, 'row', 'explore-stop');
        unawaited(router.push('/c/sub'));
        await tester.pumpAndSettle();
        await _scroll(tester, 200);
        final pushedOffset = _offset(tester);
        final pushed = _keyOf(pages['c-sub']!);
        expect(pushed, isNot(explore), reason: 'a page of its own');
        focus.remember(pushed, 'row', 'pushed-stop');
        await goBranch(tester, 1);
        await _scroll(tester, 400);
        final otherOffset = _offset(tester);
        final other = _keyOf(pages['b']!);
        focus.remember(other, 'row', 'other-stop');
        expect(
          memory.rootKeyOf(AppDestination.explore.branchIndex),
          explore,
          reason: "Explore's root, as noted",
        );
        expect(
          [homeBuilds, exploreBuilds],
          everyElement(isEmpty),
          reason: "the container's listeners are weak: they build no feed",
        );

        final feed =
            container.read(exploreFeedProvider.notifier) as _HeldExplore;
        final homeBucket = memory.bucketFor(home);
        final exploreBucket = memory.bucketFor(explore);
        final pushedBucket = memory.bucketFor(pushed);
        final otherBucket = memory.bucketFor(other);
        // A new generation forgets nothing.
        feed.emit(_explore(generation: 3));
        await tester.pump();
        expect(memory.bucketFor(explore), same(exploreBucket));
        expect(focus.lastStop(explore, 'row'), 'explore-stop');

        // The drop forgets Explore's root page, and it alone.
        feed.emit(
          const ExploreFeedDropped(
            tmdbFilters: ExploreFilters(year: 2020),
            animeFilters: ExploreFilters(),
          ),
        );
        await tester.pump();
        expect(
          memory.bucketFor(explore),
          isNot(same(exploreBucket)),
          reason: "Explore's root's offsets went",
        );
        expect(focus.lastStop(explore, 'row'), isNull, reason: 'and its focus');
        expect(memory.bucketFor(home), same(homeBucket), reason: "Home's root");
        expect(focus.lastStop(home, 'row'), 'home-stop');
        expect(memory.bucketFor(pushed), same(pushedBucket));
        expect(focus.lastStop(pushed, 'row'), 'pushed-stop');
        expect(memory.bucketFor(other), same(otherBucket));
        expect(focus.lastStop(other, 'row'), 'other-stop');

        // Home's drop forgets Home's root, and never Explore's.
        final freshBucket = memory.bucketFor(explore);
        focus.remember(explore, 'row', 'fresh-stop');
        (container.read(homeFeedProvider.notifier) as _HeldFeed).emit(
          const HomeFeedDropped(),
        );
        await tester.pump();
        expect(memory.bucketFor(home), isNot(same(homeBucket)));
        expect(focus.lastStop(home, 'row'), isNull);
        expect(
          memory.bucketFor(explore),
          same(freshBucket),
          reason: "Home's drop keeps Explore's root",
        );
        expect(focus.lastStop(explore, 'row'), 'fresh-stop');

        // What a person sees: the other tab where it was; Explore's tab on
        // its pushed page where it was, and its root at its top.
        expect(_offset(tester), otherOffset);
        await goBranch(tester, AppDestination.explore.branchIndex);
        expect(_rows('c-sub'), findsWidgets);
        expect(_offset(tester), pushedOffset);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_rows('c'), findsWidgets, reason: "Explore's root is back");
        expect(_offset(tester), 0, reason: 'at its top, a fresh Explore');
        expect([
          homeOffset,
          exploreOffset,
          pushedOffset,
          otherOffset,
        ], everyElement(isPositive));
        expect(
          exploreBuilds,
          hasLength(1),
          reason: "the case's own read built it",
        );
      },
    );

    testWidgets(
      "each of the three ways Explore's feed drops forgets it: at once while another tab shows, once Explore is left, and at once under a covering page",
      (tester) async {
        for (final way in _ExploreDrop.values) {
          final why = way.why;
          final preferences = await testPreferences();
          final container = ProviderContainer.test(
            overrides: [
              preferencesProvider.overrideWithValue(preferences),
              ...exploreClientOverrides(ExploreScript()),
            ],
          );
          final heard = <ExploreFeedState>[];
          container.listen<ExploreFeedState>(
            exploreFeedProvider,
            (_, next) => heard.add(next),
            weak: true,
          );
          final pages = <String, BuildContext>{};
          final router = _exploreRouter(pages, watch: true);
          addTearDown(router.dispose);
          await pumpNfRouter(
            tester,
            (_) => router,
            above: (app) =>
                UncontrolledProviderScope(container: container, child: app),
          );

          // Home's root and Explore's, each scrolled, with a stop
          // remembered; Explore's root watches the real feed.
          await _scroll(tester, 300);
          final home = _keyOf(pages['a']!);
          final memory = TabMemory.maybeOf(pages['a']!)!;
          final focus = FocusMemory.of(pages['a']!);
          focus.remember(home, 'row', 'home-stop');
          await goBranch(tester, AppDestination.explore.branchIndex);
          await _scroll(tester, 250);
          final explore = _keyOf(pages['c']!);
          focus.remember(explore, 'row', 'explore-stop');
          final homeBucket = memory.bucketFor(home);
          final exploreBucket = memory.bucketFor(explore);
          void expectKept(String when) {
            expect(heard.whereType<ExploreFeedDropped>(), isEmpty);
            expect(
              memory.bucketFor(explore),
              same(exploreBucket),
              reason: '$why: $when',
            );
            expect(focus.lastStop(explore, 'row'), 'explore-stop');
          }

          switch (way) {
            case _ExploreDrop.away:
              await goBranch(tester, 0);
              expectKept('left, not dropped');
              _warn(container);
              await tester.pump();
            case _ExploreDrop.left:
              _warn(container);
              await tester.pumpAndSettle();
              expectKept('shown, the drop due');
              await goBranch(tester, 0);
            case _ExploreDrop.covered:
              unawaited(router.push('/cover'));
              await tester.pumpAndSettle();
              expectKept('covered, not dropped');
              _warn(container);
              await tester.pump();
            case _ExploreDrop.leftByCover:
              _warn(container);
              await tester.pumpAndSettle();
              expectKept('shown, the drop due');
              unawaited(router.push('/cover'));
              await tester.pumpAndSettle();
          }

          expect(heard.whereType<ExploreFeedDropped>(), hasLength(1));
          expect(
            memory.bucketFor(explore),
            isNot(same(exploreBucket)),
            reason: "$why: Explore's root's offsets went",
          );
          expect(focus.lastStop(explore, 'row'), isNull, reason: why);
          expect(memory.bucketFor(home), same(homeBucket), reason: why);
          expect(focus.lastStop(home, 'row'), 'home-stop', reason: why);
        }
      },
    );

    testWidgets(
      "the listen to Explore's feed is weak: it builds no feed and keeps none active",
      (tester) async {
        final builds = <ExploreFeedState>[];
        final container = ProviderContainer.test(
          overrides: [
            exploreFeedProvider.overrideWith(() => _HeldExplore(builds)),
          ],
        );
        final pages = <String, BuildContext>{};
        final router = _exploreRouter(pages);
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          above: (app) =>
              UncontrolledProviderScope(container: container, child: app),
        );
        await goBranch(tester, AppDestination.explore.branchIndex);
        await goBranch(tester, 0);
        expect(builds, isEmpty, reason: 'the shell built no feed');

        // A listen of the case's own builds the feed; as it closes, the
        // feed has no active listener left: the shell's keeps it not.
        final listen = container.listen<ExploreFeedState>(
          exploreFeedProvider,
          (_, _) {},
        );
        expect(builds, hasLength(1));
        final feed =
            container.read(exploreFeedProvider.notifier) as _HeldExplore;
        expect(feed.calls, isEmpty);
        listen.close();
        await tester.pump();
        expect(feed.calls, [
          'onCancel',
        ], reason: "the shell's listener keeps no feed active");
        expect(builds, hasLength(1));
      },
    );

    // Ruling 3F-82 (I2, I3): only the current tab's root is mounted, so a
    // drop of the other tab's feed must leave it as it is, covered or not.
    testWidgets(
      "a drop rebuilds its own tab's root afresh under a page over the shell, on its new bucket, and no other root: Explore's drop never rebuilds Home's root, nor Home's Explore's",
      (tester) async {
        final container = ProviderContainer.test(
          overrides: [
            homeFeedProvider.overrideWith(
              () => _HeldFeed(_home(HomeFeedPhase.loaded), []),
            ),
            exploreFeedProvider.overrideWith(() => _HeldExplore([])),
          ],
        );
        final pages = <String, BuildContext>{};
        final router = _exploreRouter(pages);
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          above: (app) =>
              UncontrolledProviderScope(container: container, child: app),
        );
        final homeFeed = container.read(homeFeedProvider.notifier) as _HeldFeed;
        final exploreFeed =
            container.read(exploreFeedProvider.notifier) as _HeldExplore;
        const dropped = ExploreFeedDropped(
          tmdbFilters: ExploreFilters(),
          animeFilters: ExploreFilters(),
        );

        // Explore's root built once, so the shell knows it; then Home's
        // root scrolled, and a page over the shell.
        await goBranch(tester, AppDestination.explore.branchIndex);
        await goBranch(tester, 0);
        await _scroll(tester, 300);
        final homeOffset = _offset(tester);
        unawaited(router.push('/cover'));
        await tester.pumpAndSettle();

        // Explore's drop leaves Home's root as it is, where it was.
        final home = pages['a']!;
        exploreFeed.emit(dropped);
        await tester.pumpAndSettle();
        expect(pages['a'], same(home), reason: "Explore's drop: Home's root");
        expect(home.mounted, isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_offset(tester), homeOffset, reason: 'Home where it was');

        // Home's own drop, under the page: Home's root built afresh there,
        // on its new bucket, and at its top once the page goes.
        unawaited(router.push('/cover'));
        await tester.pumpAndSettle();
        final memory = TabMemory.maybeOf(home)!;
        final homePage = memory.rootKeyOf(0)!;
        final homeBucket = memory.bucketFor(homePage);
        homeFeed.emit(const HomeFeedDropped());
        await tester.pumpAndSettle();
        final fresh = pages['a']!;
        expect(fresh, isNot(same(home)), reason: "Home's drop: a fresh root");
        expect(home.mounted, isFalse);
        expect(memory.bucketFor(homePage), isNot(same(homeBucket)));
        expect(PageStorage.maybeOf(fresh), same(memory.bucketFor(homePage)));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(pages['a'], same(fresh));
        expect(_offset(tester), 0, reason: 'a fresh Home, at its top');

        // Explore's tab, scrolled, under the page: Home's drop leaves
        // Explore's root as it is; Explore's own builds it afresh.
        homeFeed.emit(_home(HomeFeedPhase.loaded));
        exploreFeed.emit(_explore(generation: 5));
        await goBranch(tester, AppDestination.explore.branchIndex);
        await _scroll(tester, 250);
        final exploreOffset = _offset(tester);
        unawaited(router.push('/cover'));
        await tester.pumpAndSettle();
        final explore = pages['c']!;
        homeFeed.emit(const HomeFeedDropped());
        await tester.pumpAndSettle();
        expect(
          pages['c'],
          same(explore),
          reason: "Home's drop: Explore's root",
        );
        expect(explore.mounted, isTrue);
        exploreFeed.emit(dropped);
        await tester.pumpAndSettle();
        expect(
          pages['c'],
          isNot(same(explore)),
          reason: "Explore's drop: a fresh root",
        );
        expect(explore.mounted, isFalse);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(_offset(tester), 0, reason: 'a fresh Explore, at its top');
        expect([homeOffset, exploreOffset], everyElement(isPositive));
      },
    );
  });
}
