// What the shell draws over the pages in each form factor, over the real router
// (pumpRouterApp): the bottom pill, the three top pills and the TV rail, each in
// its order, where it lies, and how much of the page it covers; none at rest on
// a page that was pushed, and the same under a route pushed over the shell. How
// the chrome follows the page's scroll, the keyboard and a resize is here too,
// and how it follows a push, a pop and a back gesture (plan 3B, e14: Rulings
// 3B-15 to 3B-17): a pill fades with the root route's secondary animation, the
// TV rail goes and comes back whole, and the root page's insets never change.
// So is which lists the phone's pills hear, and that a list at its top puts them
// back with no scroll (plan 3S, Task 3S-14), and when the wordmark beside a top
// pill shows (plan 3I, Task 3I-2); where it stands is shell_wordmark_test's.
// The goldens skip off Linux (skipGoldens); the kit-goldens workflow draws
// their masters.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodCall, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show
        GoRoute,
        GoRouter,
        GoRouterState,
        StatefulNavigationShell,
        StatefulNavigationShellState,
        StatefulShellBranch,
        StatefulShellRoute;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        FormFactor,
        NavChrome,
        NfBottomPill,
        NfContext,
        NfEmptyState,
        NfIcons,
        NfInteractive,
        NfMotion,
        NfTheme,
        NfToastClearance,
        NfTopPill,
        NfTopPillStyle,
        NfTvRail,
        RevealInsets;
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        expectFocus,
        focusedStopId,
        press,
        pumpNfRouter,
        skipGoldens,
        stopNode;
import 'package:skystream/app/router/routes.dart' show kGridPath, kPlayerPath;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/destination_ui.dart';
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedDropped, HomeFeedPhase, HomeFeedShown, homeFeedProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/landscape_pill.dart'
    show topPillShift;
import 'package:skystream/common/navigation/pill_line_start.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/home/support/home_screen_fakes.dart' show FixedHomeFeed;
import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart';
import '../../support/library_page.dart';
import '../../support/no_debrid.dart';
import '../../support/no_remote.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';
import '../../support/shell_wordmark.dart';

const _chromeType = {
  NavChrome.bottomPill: NfBottomPill,
  NavChrome.landscapeTopPill: NfTopPill,
  NavChrome.iconTopPill: NfTopPill,
  NavChrome.labelledTopPill: NfTopPill,
  NavChrome.tvRail: NfTvRail,
};

/// A preset that has each chrome. The seven presets show five chromes, so a
/// test of a chrome loops over these, and not over the presets.
const _presetOf = {
  NavChrome.bottomPill: FormFactorPreset.phonePortrait,
  NavChrome.landscapeTopPill: FormFactorPreset.phoneLandscape,
  NavChrome.iconTopPill: FormFactorPreset.tabletPortrait,
  NavChrome.labelledTopPill: FormFactorPreset.desktop,
  NavChrome.tvRail: FormFactorPreset.tv,
};

/// What the player is opened with.
final _launch = PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// The toast clearance a top pill registers: the one round the pill.
NfToastClearance _clearance(WidgetTester tester) => tester.widget(
  find.ancestor(
    of: find.byType(NfTopPill),
    matching: find.byType(NfToastClearance),
  ),
);

/// What the shell tells the Home page about the room the chrome takes.
EdgeInsetsDirectional _insets(WidgetTester tester) =>
    ShellInsets.of(tester.element(find.byType(HomeScreen)));

/// The footprint of each chrome, at the presets' view, which has no padding.
const _footprints = {
  NavChrome.bottomPill: EdgeInsetsDirectional.only(bottom: 68),
  NavChrome.landscapeTopPill: EdgeInsetsDirectional.only(top: 78),
  NavChrome.iconTopPill: EdgeInsetsDirectional.only(top: 78),
  NavChrome.labelledTopPill: EdgeInsetsDirectional.only(top: 80),
  NavChrome.tvRail: EdgeInsetsDirectional.only(start: 40),
};

/// The grid the tests of a push open: a section's View all.
const _grid = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending',
);

/// Opens [_grid] on the tab showing, as a View all does, and draws the push's
/// first frame.
Future<void> _openGrid(WidgetTester tester, RouterHarness app) async {
  unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
  await tester.pump();
}

/// The route of the grid page, on show or leaving.
ModalRoute<Object?> _gridRoute(WidgetTester tester) =>
    ModalRoute.of(tester.element(find.byType(GridPage, skipOffstage: false)))!;

/// What the shell tells the Home page, the root page, under whatever covers it.
EdgeInsetsDirectional _rootInsets(WidgetTester tester) => ShellInsets.of(
  tester.element(find.byType(HomeScreen, skipOffstage: false)),
);

/// What the grid page is told, on show or leaving.
EdgeInsetsDirectional _gridInsets(WidgetTester tester) =>
    ShellInsets.of(tester.element(find.byType(GridPage, skipOffstage: false)));

/// What the focus engine is told of the room the chrome takes at the top and
/// the bottom of the page [type], and the box that room is measured in.
(double top, double bottom, Rect box) _revealRoom(
  WidgetTester tester,
  Type type,
) {
  final element = tester
      .element(find.byType(type, skipOffstage: false))
      .getElementForInheritedWidgetOfExactType<RevealInsets>()!;
  final RevealInsets(:top, :bottom) = element.widget as RevealInsets;
  final box = element.findRenderObject()! as RenderBox;
  return (top, bottom, box.localToGlobal(Offset.zero) & box.size);
}

/// The fades between the shell and its chrome [type].
List<FadeTransition> _fadesOver(WidgetTester tester, Type type) => tester
    .widgetList<FadeTransition>(
      find.descendant(
        of: find.byType(AppShell, skipOffstage: false),
        matching: find.ancestor(
          of: find.byType(type, skipOffstage: false),
          matching: find.byType(FadeTransition, skipOffstage: false),
        ),
      ),
    )
    .toList();

/// The opacity the shell draws its chrome [type] at, or null when none is
/// built.
double? _chromeOpacity(WidgetTester tester, Type type) {
  if (find.byType(type, skipOffstage: false).evaluate().isEmpty) return null;
  return _fadesOver(
    tester,
    type,
  ).fold<double>(1, (opacity, fade) => opacity * fade.opacity.value);
}

/// The two layers of the shell's `Stack`: the content, then the chrome.
List<Widget> _layers(WidgetTester tester) =>
    (tester
                .widget<Scaffold>(
                  find.descendant(
                    of: find.byType(AppShell),
                    matching: find.byType(Scaffold),
                  ),
                )
                .body!
            as Stack)
        .children;

/// How many elements the shell's chrome layer holds below it: 0 with no
/// layer, and what the layer builds otherwise.
int _layerElements(WidgetTester tester) {
  final layers = _layers(tester);
  if (layers.length < 2) return 0;
  var count = 0;
  void visit(Element element) {
    count++;
    element.visitChildren(visit);
  }

  tester.element(find.byWidget(layers[1])).visitChildren(visit);
  return count;
}

/// The tab the shell shows.
AppDestination _shellTab(WidgetTester tester) => AppDestination.fromBranchIndex(
  tester
      .widget<StatefulNavigationShell>(
        find.byType(StatefulNavigationShell, skipOffstage: false),
      )
      .currentIndex,
);

/// The opacity the page transition draws the grid page at: every fade and
/// opacity between the page and the shell, multiplied.
double _pageOpacity(WidgetTester tester) {
  var opacity = 1.0;
  tester
      .element(find.byType(GridPage, skipOffstage: false))
      .visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is AppShell) return false;
        if (widget is FadeTransition) opacity *= widget.opacity.value;
        if (widget is Opacity) opacity *= widget.opacity;
        return true;
      });
  return opacity;
}

/// How far out the page transition slides the grid page, from 0 in place to 1
/// off the start edge: the x of the nearest slide above the page, Cupertino's
/// primary one.
double _pageSlide(WidgetTester tester) {
  double? dx;
  tester
      .element(find.byType(GridPage, skipOffstage: false))
      .visitAncestorElements((element) {
        final widget = element.widget;
        if (widget is SlideTransition) dx = widget.position.value.dx;
        return dx == null && widget is! AppShell;
      });
  return dx!;
}

/// Whether the pill's Library item takes a tap at its centre, and whether its
/// stop can take focus.
(bool, bool) _takesTapOrFocus(WidgetTester tester) {
  final item = find.byKey(const ValueKey('nf.item.library'));
  final target = tester.renderObject(item);
  final hits = tester.hitTestOnBinding(tester.getCenter(item));
  return (
    hits.path.any((entry) => identical(entry.target, target)),
    stopNode('nav.library')!.canRequestFocus,
  );
}

/// Whether [opacity] is made from [animation], through reverses, curves and
/// tweens round it.
bool _follows(Animation<double> opacity, Animation<double> animation) {
  Animation<double>? link = opacity;
  while (link != null) {
    if (identical(link, animation)) return true;
    link = switch (link) {
      ReverseAnimation(:final parent) => parent,
      AnimationWithParentMixin<double>(:final parent) => parent,
      _ => null,
    };
  }
  return false;
}

/// The steepest [curve] gets, with a margin: how far a value on it moves at
/// most for each step of the route's value. Sampled coarsely, since a cubic
/// is solved to within a thousandth.
double _steepest(Curve curve) {
  const steps = 200;
  var steepest = 0.0;
  for (var i = 0; i < steps; i++) {
    final rise = (curve.transform((i + 1) / steps) - curve.transform(i / steps))
        .abs();
    if (rise * steps > steepest) steepest = rise * steps;
  }
  return steepest * 1.25;
}

/// Sends a back-gesture event from the engine, as Android 14 and later do: the
/// kit's own helper (`packages/nightfall/test/theme/nf_theme_test.dart`), as
/// Ruling 3B-33 (M1) asks.
Future<void> _backGesture(
  WidgetTester tester,
  String method, [
  double progress = 0,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  SystemChannels.backGesture.name,
  SystemChannels.backGesture.codec.encodeMethodCall(
    MethodCall(
      method,
      const {'startBackGesture', 'updateBackGestureProgress'}.contains(method)
          ? {
              'touchOffset': [5.0, 300.0],
              'progress': progress,
              'swipeEdge': 0,
            }
          : null,
    ),
  ),
  (_) {},
);

/// The TV's two tests of a push and a pop, in [direction]: the rail goes on
/// the push's first frame and comes back, never faded, on the pop's, and the
/// root page's start inset holds throughout.
Future<void> _tvRailThroughPushAndPop(
  WidgetTester tester,
  TextDirection direction,
) async {
  final rtl = direction == TextDirection.rtl;
  final source = FakeGridSource();
  final app = await pumpGridRouterApp(
    tester,
    source,
    preset: FormFactorPreset.tv,
    textDirection: direction,
  );
  final footprint = _footprints[NavChrome.tvRail]!;
  final rail = find.byType(NfTvRail, skipOffstage: false);
  expect(rail, findsOneWidget);
  expect(_rootInsets(tester), footprint);
  // The rail lies at the start: the right in right to left.
  final width = FormFactorPreset.tv.logicalSize.width;
  final home = tester.getCenter(find.byKey(const ValueKey('nf.item.home')));
  expect(rtl ? home.dx > width / 2 : home.dx < width / 2, isTrue);
  await _openGrid(tester, app);
  expect(app.location, '/home/$kGridPath');
  expect(rail, findsNothing, reason: 'gone on the push\'s first frame');
  expect(_rootInsets(tester), footprint);
  expect(_gridInsets(tester), EdgeInsetsDirectional.zero);
  await tester.pump(const Duration(milliseconds: 100));
  expect(rail, findsNothing);
  expect(_rootInsets(tester), footprint);
  await tester.pumpAndSettle();
  expect(rail, findsNothing);
  expect(_rootInsets(tester), footprint);
  await tester.binding.handlePopRoute();
  await tester.pump();
  expect(app.location, '/home');
  expect(rail, findsOneWidget, reason: 'back on the pop\'s first frame');
  expect(_fadesOver(tester, NfTvRail), isEmpty, reason: 'and whole');
  expect(_rootInsets(tester), footprint);
  await tester.pump(const Duration(milliseconds: 100));
  expect(rail, findsOneWidget);
  expect(_fadesOver(tester, NfTvRail), isEmpty);
  expect(_rootInsets(tester), footprint);
  await tester.pumpAndSettle();
  expect(find.byType(GridPage, skipOffstage: false), findsNothing);
  expect(rail, findsOneWidget);
  expect(_rootInsets(tester), footprint);
}

/// Tells the shell that a page scrolled to [to] by [by], as its list would: a
/// notification from inside [page], the Home page unless another is named.
void _scrolled(
  WidgetTester tester, {
  required double to,
  required double by,
  Finder? page,
}) {
  final context = tester.element(page ?? find.byType(HomeScreen));
  ScrollUpdateNotification(
    metrics: FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 900,
      pixels: to,
      viewportDimension: 844,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 3,
    ),
    context: context,
    scrollDelta: by,
  ).dispatch(context);
}

// The pills over real lists, which a test changes as a page changes its own
// (plan 3S, Task 3S-14).

/// A phone held upright, whose pill shrinks, and held sideways, whose pill
/// hides.
const _phones = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
];

/// A list [length] dp long along [axis]. One of another [name] in its place is
/// a new list, at its start.
Widget _listOf(
  String name, {
  double length = 3000,
  Axis axis = Axis.vertical,
}) => SingleChildScrollView(
  key: PageStorageKey<String>(name),
  scrollDirection: axis,
  child: SizedBox.fromSize(
    size: axis == Axis.vertical
        ? Size.fromHeight(length)
        : Size.fromWidth(length),
  ),
);

/// A page of twelve stops of 200 dp, `s0` to `s11`, that keeps the room the
/// shell tells it of at its ends, as the app's own pages do.
class _StopsPage extends StatelessWidget {
  const _StopsPage();

  @override
  Widget build(BuildContext context) {
    final room = ShellInsets.of(context);
    return FocusGroup(
      id: 'stops',
      kind: FocusGroupKind.list,
      child: ListView(
        padding: EdgeInsets.only(top: room.top, bottom: room.bottom),
        children: [
          for (var i = 0; i < 12; i++)
            TestStop(
              's$i',
              order: i,
              autofocus: i == 0,
              size: const Size(300, 200),
            ),
        ],
      ),
    );
  }
}

/// The list [name], covered or not.
Finder _list(String name) =>
    find.byKey(PageStorageKey<String>(name), skipOffstage: false);

/// Where the list [name] stands.
ScrollPosition _positionOf(WidgetTester tester, String name) => tester
    .state<ScrollableState>(
      find.descendant(
        of: _list(name),
        matching: find.byType(Scrollable, skipOffstage: false),
        skipOffstage: false,
      ),
    )
    .position;

/// The shell on a router of its own. Home's root page shows [home]; what may
/// cover it, a page pushed on the tab (`/home/sub`) and one over the shell
/// (`/cover`), as a title page is, shows [over]. Search's root page is a list
/// of its own. Home's feed is held, for [forgetHome].
final class _ListShell {
  final home = ValueNotifier<Widget>(_listOf('home'));
  final over = ValueNotifier<Widget>(_listOf('over'));

  final container = ProviderContainer.test(
    overrides: [
      noDebrid,
      noRemote,
      homeFeedProvider.overrideWith(
        () => FixedHomeFeed(
          const HomeFeedShown(
            providerId: 'made-up',
            name: 'Made up',
            phase: HomeFeedPhase.loaded,
          ),
        ),
      ),
    ],
  );

  late final router = GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            CurrentTabContainer(navigationShell: shell, children: children),
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => TabPage(
                  pageKey: state.pageKey,
                  root: true,
                  child: _shown(home),
                ),
                routes: [
                  GoRoute(
                    path: 'sub',
                    builder: (context, state) =>
                        TabPage(pageKey: state.pageKey, child: _shown(over)),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => TabPage(
                  pageKey: state.pageKey,
                  root: true,
                  child: _listOf('search'),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/cover', builder: (context, state) => _shown(over)),
    ],
  );

  static Widget _shown(ValueNotifier<Widget> page) => ValueListenableBuilder(
    valueListenable: page,
    builder: (context, page, _) => page,
  );

  /// Drops Home's feed, as a memory warning does: the shell forgets Home's
  /// root page, which builds its list anew.
  void forgetHome() =>
      (container.read(homeFeedProvider.notifier) as FixedHomeFeed).emit(
        const HomeFeedDropped(),
      );
}

/// Pumps a [_ListShell] on a phone laid out like [preset].
Future<_ListShell> _pumpListShell(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool reduceMotion = false,
}) async {
  final shell = _ListShell();
  addTearDown(() {
    shell.router.dispose();
    shell.home.dispose();
    shell.over.dispose();
  });
  await pumpNfRouter(
    tester,
    (context) => shell.router,
    preset: preset,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: DeviceClass.phone),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) =>
        UncontrolledProviderScope(container: shell.container, child: app),
  );
  await tester.pumpAndSettle();
  expect(_gaveWay(tester), isFalse, reason: 'the pill at rest');
  return shell;
}

/// Whether the phone's pill has given way to the page: shrunk upright, hidden
/// sideways, where the toasts have its room for as long.
bool _gaveWay(WidgetTester tester) {
  final small = find.byType(NfBottomPill);
  if (small.evaluate().isNotEmpty) {
    return tester.widget<NfBottomPill>(small).compact;
  }
  final hidden = tester.widget<NfTopPill>(find.byType(NfTopPill)).hidden;
  expect(
    _clearance(tester).top,
    hidden ? 0 : _footprints[NavChrome.landscapeTopPill]!.top,
    reason: 'the room the toasts keep clear',
  );
  return hidden;
}

/// Drags the list [name] some way down, which has the pill give way, and
/// returns the offset it rests at.
Future<double> _dragDown(WidgetTester tester, String name) async {
  await tester.drag(_list(name), const Offset(0, -300));
  await tester.pumpAndSettle();
  final offset = _positionOf(tester, name).pixels;
  expect(offset, greaterThan(100));
  expect(_gaveWay(tester), isTrue, reason: 'the pill gave way');
  return offset;
}

/// Goes back from the page over Home, by a Back or by the platform's own
/// [gesture]: iOS's swipe, or Android's predictive back. The page is still
/// there, on its way out.
Future<void> _goBack(WidgetTester tester, {required bool gesture}) async {
  if (!gesture) {
    await tester.binding.handlePopRoute();
  } else if (defaultTargetPlatform == TargetPlatform.iOS) {
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final swipe = await tester.startGesture(const Offset(5, 200));
    for (var step = 0; step < 4; step++) {
      await swipe.moveBy(Offset(width / 5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await swipe.up();
  } else {
    await _backGesture(tester, 'startBackGesture');
    await tester.pump();
    await _backGesture(tester, 'updateBackGestureProgress', .5);
    await tester.pump();
    await _backGesture(tester, 'commitBackGesture');
  }
  await tester.pump();
  expect(_list('over'), findsOneWidget, reason: 'on its way out');
}

/// How many times [body] builds the shell or the phone's pill.
Future<int> _chromeBuilds(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  var built = 0;
  debugOnRebuildDirtyWidget = (element, _) {
    if (element.widget is AppShell ||
        element.widget is NfBottomPill ||
        element.widget is NfTopPill) {
      built++;
    }
  };
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// The phones' systems, whose page transitions and gestures differ.
const _phoneSystems = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in FormFactorPreset.values) {
    testWidgets(
      '${preset.name}: the right chrome, in its order, with its inset; none on a pushed page',
      (tester) async {
        final semantics = tester.ensureSemantics();
        // The handle is disposed in a finally block, not by addTearDown: the
        // end-of-test check for open handles runs before the tear-downs, so a
        // handle disposed there is reported as leaked (1E Ruling 26).
        try {
          final app = await pumpRouterApp(
            tester,
            preset: preset,
            overrides: [settingsInOnePane],
          );
          final chrome = FormFactor.of(tester.element(find.byType(AppShell)))
              .navChrome;
          final bar = find.byType(_chromeType[chrome]!);
          expect(bar, findsOneWidget);
          Finder item(String label) =>
              find.descendant(of: bar, matching: find.bySemanticsLabel(label));
          final labels = [
            for (final d in navOrder(chrome))
              d.label(lookupAppLocalizations(const Locale('en'))),
          ];
          final along = [
            for (final l in labels)
              chrome == NavChrome.tvRail
                  ? tester.getCenter(item(l)).dy
                  : tester.getCenter(item(l)).dx,
          ];
          expect(along, orderedEquals([...along]..sort()), reason: '$labels');
          expect(
            tester.getSemantics(item('Home')),
            isSemantics(isSelected: true, hasTapAction: true),
          );
          final insets = ShellInsets.of(
            tester.element(find.byType(HomeScreen)),
          );
          expect(insets, switch (chrome) {
            NavChrome.bottomPill => const EdgeInsetsDirectional.only(
              bottom: 68,
            ),
            NavChrome.landscapeTopPill ||
            NavChrome.iconTopPill => const EdgeInsetsDirectional.only(top: 78),
            NavChrome.labelledTopPill => const EdgeInsetsDirectional.only(
              top: 80,
            ),
            NavChrome.tvRail => const EdgeInsetsDirectional.only(start: 40),
          });
          if (chrome == NavChrome.landscapeTopPill ||
              chrome == NavChrome.iconTopPill ||
              chrome == NavChrome.labelledTopPill) {
            final clearance = find.ancestor(
              of: find.byType(NfTopPill),
              matching: find.byType(NfToastClearance),
            );
            expect(
              tester.widget<NfToastClearance>(clearance).top,
              chrome == NavChrome.labelledTopPill ? 80 : 78,
              reason: 'a top pill registers its footprint with the toast host',
            );
          }
          app.router.go(settingsPage);
          await tester.pumpAndSettle();
          expect(find.byType(_chromeType[chrome]!), findsNothing);
          expect(
            ShellInsets.of(tester.element(find.byType(SettingsPlacePage))),
            EdgeInsetsDirectional.zero,
          );
          // Back from the pushed page brings the chrome back.
          await press(tester, 'B');
          await tester.pumpAndSettle();
          expect(
            (app.location, find.byType(_chromeType[chrome]!).evaluate().length),
            ('/settings', 1),
          );
        } finally {
          semantics.dispose();
        }
      },
    );
    for (final dir in TextDirection.values) {
      testWidgets('golden: shell at Home, ${preset.name}, ${dir.name}', (
        tester,
      ) async {
        await pumpRouterApp(tester, preset: preset, textDirection: dir);
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(AppShell),
          matchesGoldenFile('goldens/shell_${preset.name}_${dir.name}.png'),
        );
      }, skip: skipGoldens);
    }
  }

  // A route pushed over the shell, the player here, is no page of the tab: the
  // tab is still at its root under it. So its chrome, the TV rail among them,
  // and the insets stay as they are under the route, the same elements, with
  // nothing torn down as it opens and nothing mounted again as it closes (1E
  // Ruling 57). The chrome's widget is only updated in place, as the router
  // rebuilds the shell.
  for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
    testWidgets(
      '${chrome.name}: the player over a tab root leaves the chrome mounted and the insets as they are, under it and after it',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: preset);
        final type = _chromeType[chrome]!;
        final bar = tester.element(find.byType(type));
        final home = find.byType(HomeScreen, skipOffstage: false);
        final insets = ShellInsets.of(tester.element(home));
        expect(insets, isNot(EdgeInsetsDirectional.zero));
        unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
        await tester.pumpAndSettle();
        expect(app.location, kPlayerPath);
        expect(
          tester.element(find.byType(type, skipOffstage: false)),
          same(bar),
          reason: 'under the player',
        );
        expect(ShellInsets.of(tester.element(home)), insets);
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(app.location, '/home');
        expect(tester.element(find.byType(type)), same(bar));
        expect(ShellInsets.of(tester.element(home)), insets);
      },
    );
  }

  // The router makes a new shell widget for every change of location, a route
  // over the shell included, and the shell keeps the chrome it built while what
  // it is built from stays the same: the tab, the chrome of the form factor, the
  // scroll state, and whether the tab shows its root. So a player that opens
  // over a tab, and closes, rebuilds no chrome (e26 of the final wave; before
  // it, the chrome was updated in place once for each, some 250 elements). A
  // change of tab still does.
  for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
    testWidgets(
      '${chrome.name}: the player opening and closing over a tab root rebuilds no chrome, and a change of tab does',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: preset);
        final type = _chromeType[chrome]!;
        var rebuilt = 0;
        debugOnRebuildDirtyWidget = (element, _) {
          if (element.widget.runtimeType == type) rebuilt++;
        };
        try {
          unawaited(
            app.container.read(appNavigatorProvider).openPlayer(_launch),
          );
          await tester.pumpAndSettle();
          expect(app.location, kPlayerPath);
          await press(tester, 'B');
          await tester.pumpAndSettle();
          expect(app.location, '/home');
          expect(rebuilt, 0, reason: 'the player opened and closed');
          app.container
              .read(appNavigatorProvider)
              .goTab(AppDestination.library);
          await tester.pumpAndSettle();
          expect(app.location, '/library');
          expect(rebuilt, greaterThan(0), reason: 'a change of tab');
        } finally {
          debugOnRebuildDirtyWidget = null;
        }
      },
    );
  }

  // What the shell keeps of the chrome is not what the chrome reads from its
  // surroundings: the language changes while the app runs, and the labels the
  // kept chrome draws change with it. The harness fixes the app's language, so
  // this runs the real shell on a router of its own, in the language the
  // platform has.
  testWidgets('a change of language reaches the chrome the shell keeps', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute(
          navigatorContainerBuilder: (context, shell, children) =>
              CurrentTabContainer(navigationShell: shell, children: children),
          builder: (context, state, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  builder: (context, state) => const SizedBox.expand(),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await pumpNfRouter(
      tester,
      (context) => router,
      theme: NfTheme.build(device: DeviceClass.phone),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      above: (app) =>
          ProviderScope(overrides: [noDebrid, noRemote], child: app),
    );
    await tester.pumpAndSettle();
    List<String> labels() => [
      for (final item
          in tester.widget<NfBottomPill>(find.byType(NfBottomPill)).items)
        item.label,
    ];
    List<String> inLanguage(String code) {
      final l10n = lookupAppLocalizations(Locale(code));
      return [
        for (final d in navOrder(NavChrome.bottomPill))
          if (d != AppDestination.search) d.label(l10n),
      ];
    }

    expect(labels(), inLanguage('en'));
    final pill = tester.element(find.byType(NfBottomPill));
    tester.platformDispatcher.localesTestValue = const [Locale('hi')];
    await tester.pumpAndSettle();
    expect(labels(), inLanguage('hi'));
    expect(labels(), isNot(inLanguage('en')));
    expect(
      tester.element(find.byType(NfBottomPill)),
      same(pill),
      reason: 'the pill was updated in place',
    );
  });

  testWidgets(
    'the phone pill switches tabs, Search is its own button, and a tab comes back with its stack',
    (tester) async {
      final semantics = tester.ensureSemantics();
      // The handle is disposed in a finally block (1E Ruling 26).
      try {
        final app = await pumpRouterApp(tester, location: settingsPage);
        app.router.go('/home');
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('nf.pill')),
            matching: find.bySemanticsLabel('Search'),
          ),
          findsNothing,
        );
        await tester.tap(find.bySemanticsLabel('Search'));
        await tester.pumpAndSettle();
        expect(app.location, '/search');
        await tester.tap(
          find.descendant(
            of: find.byType(NfBottomPill),
            matching: find.bySemanticsLabel('Settings'),
          ),
        );
        await tester.pumpAndSettle();
        expect(app.location, settingsPage);
      } finally {
        semantics.dispose();
      }
    },
  );

  // A desktop window dragged across 1200 and 600 dp, and a phone turned on its
  // side and back: the chrome swaps while the page, the group above its
  // navigator and its focus stay (1E Ruling 48).
  for (final (name, preset, first, sizes) in [
    (
      'a desktop window dragged across 1200 and 600 dp',
      FormFactorPreset.desktop,
      settingsFirstStop,
      [
        (const Size(1000, 900), NfTopPill),
        (const Size(500, 900), NfBottomPill),
      ],
    ),
    (
      'a phone turned on its side and back',
      FormFactorPreset.phonePortrait,
      // In one pane the search is the first.
      settingsSearchStop,
      [
        (const Size(844 * 3, 390 * 3), NfTopPill),
        (const Size(390 * 3, 844 * 3), NfBottomPill),
      ],
    ),
  ]) {
    testWidgets('a resize swaps the chrome and keeps the page: $name', (
      tester,
    ) async {
      await pumpRouterApp(tester, preset: preset, location: '/settings');
      final page = tester.element(find.byType(SettingsScreen));
      final content = find.byWidgetPredicate(
        (w) => w is FocusGroup && w.id == 'shell-content',
      );
      final contentElement = tester.element(content);
      // A key gives focus to the list's first stop.
      await press(tester, 'D');
      for (final (size, type) in sizes) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.byType(type), findsOneWidget);
        expect(
          identical(tester.element(find.byType(SettingsScreen)), page),
          isTrue,
        );
        expect(
          identical(tester.element(content), contentElement),
          isTrue,
          reason: 'the content subtree above the navigator is kept too (1E Ruling 48)',
        );
        expectFocus(first);
      }
    });
  }

  testWidgets('under Reduce Motion the phone pill shrinks in one frame', (
    tester,
  ) async {
    await pumpRouterApp(tester, reduceMotion: true);
    final ctx = tester.element(find.byType(HomeScreen));
    ScrollUpdateNotification(
      metrics: FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 900,
        pixels: 30,
        viewportDimension: 844,
        axisDirection: AxisDirection.down,
        devicePixelRatio: 3,
      ),
      context: ctx,
      scrollDelta: 30,
    ).dispatch(ctx);
    await tester.pump();
    expect(
      tester.widget<NfBottomPill>(find.byType(NfBottomPill)).compact,
      isTrue,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  group('the chromes', () {
    for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
      testWidgets('${chrome.name}: choosing a destination goes to that tab', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        try {
          final app = await pumpRouterApp(tester, preset: preset);
          Finder item(String label) => find.descendant(
            of: find.byType(_chromeType[chrome]!),
            matching: find.bySemanticsLabel(label),
          );
          for (final label in ['Library', 'Explore', 'Home']) {
            await tester.tap(item(label));
            await tester.pumpAndSettle();
            expect(app.location, '/${label.toLowerCase()}');
            expect(
              tester.getSemantics(item(label)),
              isSemantics(isSelected: true, hasTapAction: true),
              reason: '$label is the current destination',
            );
          }
        } finally {
          semantics.dispose();
        }
      });

      testWidgets(
        '${chrome.name}, right to left: the pills run from the start, and the '
        'rail from the top',
        (tester) async {
          final semantics = tester.ensureSemantics();
          try {
            await pumpRouterApp(
              tester,
              preset: preset,
              textDirection: TextDirection.rtl,
            );
            final l10n = lookupAppLocalizations(const Locale('ar'));
            final bar = find.byType(_chromeType[chrome]!);
            Offset center(AppDestination d) => tester.getCenter(
              find.descendant(
                of: bar,
                matching: find.bySemanticsLabel(d.label(l10n)),
              ),
            );
            final along = [
              for (final d in navOrder(chrome))
                chrome == NavChrome.tvRail ? center(d).dy : center(d).dx,
            ];
            final sorted = [...along]..sort();
            expect(
              along,
              orderedEquals(
                chrome == NavChrome.tvRail ? sorted : sorted.reversed,
              ),
            );
          } finally {
            semantics.dispose();
          }
        },
      );
    }

    // What the system keeps at the bottom of the window, how far above the
    // window's edge the pill stands over it, and the room the page is told of:
    // that and the pill's 60 dp.
    for (final (platform, what, safe, stands, room) in [
      (TargetPlatform.android, 'no bar', 0.0, 8.0, 68.0),
      (TargetPlatform.android, 'the gesture line', 24.0, 24.0, 84.0),
      (TargetPlatform.android, 'three buttons', 48.0, 48.0, 108.0),
      (TargetPlatform.iOS, 'a home indicator', 34.0, 21.0, 81.0),
      (TargetPlatform.iOS, 'a Home button', 0.0, 21.0, 81.0),
    ]) {
      testWidgets(
        '${platform.name}, $what: the bottom pill lies at the bottom centre, '
        '$stands dp above the window\'s edge, and the page clears it',
        (tester) async {
          final semantics = tester.ensureSemantics();
          try {
            // Density 3.
            tester.view.padding = FakeViewPadding(bottom: safe * 3);
            addTearDown(tester.view.resetPadding);
            await pumpRouterApp(tester);
            final window = FormFactorPreset.phonePortrait.logicalSize;
            final pill = tester.getRect(find.byKey(const ValueKey('nf.pill')));
            final search = tester.getRect(find.bySemanticsLabel('Search'));
            expect(pill.bottom, window.height - stands);
            // The pair, the pill and the Search button beside it, is centred.
            expect(pill.left, window.width - search.right);
            expect(_insets(tester), EdgeInsetsDirectional.only(bottom: room));
          } finally {
            semantics.dispose();
          }
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    // While the keyboard is up the pill stays where it is, and the keyboard
    // covers it, as it covers Material's navigation bar. The page still lies
    // above the keyboard, and keeps room for only the part of the pill that the
    // keyboard leaves uncovered: the pill's footprint less the keyboard's
    // height, and never less than 0, so the page's room shrinks as the keyboard
    // rises and does not drop in a step (1E Ruling 47). Each row is a platform, a
    // safe inset and a keyboard, in dp: a keyboard that covers the pill whole,
    // one that covers only part of the pill, and one that covers only part of
    // the safe inset. On iOS the pill does not go by the inset, so what the
    // keyboard takes from it must not move the pill there.
    for (final (platform, safe, keyboard) in [
      (TargetPlatform.android, 0.0, 300.0),
      (TargetPlatform.android, 24.0, 300.0),
      (TargetPlatform.android, 0.0, 30.0),
      (TargetPlatform.android, 24.0, 10.0),
      (TargetPlatform.iOS, 34.0, 300.0),
      (TargetPlatform.iOS, 0.0, 300.0),
      (TargetPlatform.iOS, 34.0, 50.0),
      (TargetPlatform.iOS, 34.0, 10.0),
    ]) {
      testWidgets(
        '${platform.name}: the keyboard covers the bottom pill: a keyboard of '
        '$keyboard dp over a safe inset of $safe dp',
        (tester) async {
          // On a page in Library's place that centres its empty state in all
          // the room it is given: Home (plan 3E) and Library (plan 5A) lay
          // their states out under their headers.
          await pumpRouterApp(
            tester,
            location: '/library',
            overrides: [libraryPage(const _MadeUpPage())],
          );
          final window = FormFactorPreset.phonePortrait.logicalSize;
          EdgeInsetsDirectional insets() =>
              ShellInsets.of(tester.element(find.byType(_MadeUpPage)));
          // Density 3. The engine takes the safe inset that the keyboard covers
          // out of `padding`, and leaves `viewPadding` as it is.
          tester.view.viewPadding = FakeViewPadding(bottom: safe * 3);
          tester.view.padding = FakeViewPadding(bottom: safe * 3);
          addTearDown(tester.view.resetViewPadding);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          final pill = find.byKey(const ValueKey('nf.pill'));
          final resting = tester.getRect(pill);
          final footprint = insets().bottom;
          expect(footprint, greaterThan(0));

          tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
          tester.view.padding = FakeViewPadding(
            bottom: math.max(0.0, safe - keyboard) * 3,
          );
          await tester.pumpAndSettle();
          expect(tester.getRect(pill), resting);
          final room = math.max(0.0, footprint - keyboard);
          expect(insets().bottom, room);
          expect(_revealRoom(tester, _MadeUpPage), (
            0,
            room,
            Offset.zero & Size(window.width, window.height - keyboard),
          ), reason: 'for the focus engine, in the body the keyboard leaves');
          expect(
            tester.getCenter(find.byType(NfEmptyState)).dy,
            closeTo((window.height - keyboard - room) / 2, 0.5),
            reason:
                'the page is centred in the room above the keyboard that '
                'the pill leaves',
          );

          tester.view.resetViewInsets();
          tester.view.padding = FakeViewPadding(bottom: safe * 3);
          await tester.pumpAndSettle();
          expect(tester.getRect(pill), resting);
          expect(insets().bottom, footprint);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets('the keyboard leaves a top pill, and what it takes from the '
        'page, alone', (tester) async {
      await pumpRouterApp(tester, preset: FormFactorPreset.tabletPortrait);
      final pill = find.byType(NfTopPill);
      final resting = (tester.getRect(pill), _insets(tester));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect((tester.getRect(pill), _insets(tester)), resting);
    });

    // Text entry on a TV is an overlay on the root navigator, over the shell, so
    // the shell is not shortened for the keyboard: the rail and the page keep
    // their places, and are not laid out again at each frame of it (1E Ruling
    // 60; the rail used to re-centre in the body the keyboard shortened).
    testWidgets(
      'TV: the keyboard leaves the rail and the page where they are',
      (tester) async {
        await pumpRouterApp(tester, preset: FormFactorPreset.tv);
        Rect rail() => tester.getRect(find.byType(NfTvRail));
        Rect page() => tester.getRect(find.byType(HomeScreen));
        Offset item() =>
            tester.getCenter(find.byKey(const ValueKey('nf.item.home')));
        final resting = (rail(), page(), item());
        tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        expect((rail(), page(), item()), resting);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect((rail(), page(), item()), resting);
      },
    );

    // A keyboard rises and falls over about fifteen frames, and each of them
    // changes the view's insets. What reads them is rebuilt for every frame, so
    // the shell reads them in one small widget that is handed the chrome it
    // built, and not in its own build, which would build the whole pill (about
    // 220 elements) again for each frame. The page still gets its room, frame by
    // frame (A1 of the final wave).
    for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
      testWidgets(
        '${chrome.name}: a frame of the keyboard rebuilds neither the shell '
        'nor the chrome',
        (tester) async {
          await pumpRouterApp(tester, preset: preset);
          final density = preset.devicePixelRatio;
          final rebuilt = <Type, int>{};
          debugOnRebuildDirtyWidget = (element, _) => rebuilt.update(
            element.widget.runtimeType,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
          addTearDown(tester.view.resetViewInsets);
          final room = <double>[];
          try {
            // Up, and down again, a frame for each step.
            for (final keyboard in [60.0, 120.0, 180.0, 240.0, 300.0, 0.0]) {
              tester.view.viewInsets = FakeViewPadding(
                bottom: keyboard * density,
              );
              await tester.pump();
              room.add(_insets(tester).bottom);
            }
          } finally {
            debugOnRebuildDirtyWidget = null;
          }
          expect(rebuilt[AppShell], isNull, reason: 'the shell');
          expect(rebuilt[_chromeType[chrome]!], isNull, reason: chrome.name);
          expect(rebuilt[ShellWordmark], isNull, reason: 'the wordmark');
          expect(
            room,
            chrome == NavChrome.bottomPill
                ? [8, 0, 0, 0, 0, 68]
                : everyElement(0),
            reason:
                'the page is told the room as the keyboard rises: the '
                'bottom pill leaves what the keyboard does not cover, and '
                'the other chromes have none at the bottom',
          );
        },
      );
    }

    for (final preset in [
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.desktop,
    ]) {
      testWidgets(
        '${preset.name}: the pill\'s middle is 52 dp below the view\'s top padding, '
        'which the footprint and the toast clearance include; the media\'s own '
        'padding is not read (1E Ruling 31)',
        (tester) async {
          await pumpRouterApp(tester, preset: preset);
          const topPadding = 20.0;
          final density = preset.devicePixelRatio;
          final pill = find.byType(NfTopPill);
          Rect rect() => tester.getRect(pill);
          expect(rect().center.dy, 52);
          expect(_insets(tester).top, rect().bottom);
          // A status bar of 20 dp, the view's own padding, and another number in
          // the media's.
          tester.view.viewPadding = FakeViewPadding(top: topPadding * density);
          tester.view.padding = FakeViewPadding(top: 48 * density);
          addTearDown(tester.view.resetViewPadding);
          addTearDown(tester.view.resetPadding);
          await tester.pumpAndSettle();
          expect(rect().center.dy, topPadding + 52);
          expect(_insets(tester).top, rect().bottom);
          expect(_clearance(tester).top, rect().bottom);
          // In the middle of the row, but for what an upright tablet gives to the
          // page's own pill (page_pills_test.dart).
          expect(
            tester.getCenter(pill).dx,
            closeTo(
              preset.logicalSize.width / 2 - topPillShift(tester.element(pill)),
              0.01,
            ),
          );
        },
      );
    }

    testWidgets('a top pill\'s footprint includes the top safe inset', (
      tester,
    ) async {
      // The presets have no safe insets, so the test gives the view one: 24 dp
      // at density 2, a status bar.
      await pumpRouterApp(tester, preset: FormFactorPreset.tabletPortrait);
      tester.view.viewPadding = const FakeViewPadding(top: 48);
      tester.view.padding = const FakeViewPadding(top: 48);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await tester.pumpAndSettle();
      expect(_insets(tester), const EdgeInsetsDirectional.only(top: 24 + 78));
    });

    // `landscape` is the icon pill in every other way, and only `labelled` is
    // drawn differently, so a swap of the three is told apart by the property.
    testWidgets('each top pill is drawn in the style of its chrome', (
      tester,
    ) async {
      for (final (chrome, style) in [
        (NavChrome.landscapeTopPill, NfTopPillStyle.landscape),
        (NavChrome.iconTopPill, NfTopPillStyle.icon),
        (NavChrome.labelledTopPill, NfTopPillStyle.labelled),
      ]) {
        await pumpRouterApp(tester, preset: _presetOf[chrome]!);
        expect(
          tester.widget<NfTopPill>(find.byType(NfTopPill)).style,
          style,
          reason: chrome.name,
        );
      }
    });

    testWidgets('the landscape pill hides as the page scrolls down and comes '
        'back as it scrolls up; its footprint holds still and its toast '
        'clearance goes with it', (tester) async {
      await pumpRouterApp(tester, preset: FormFactorPreset.phoneLandscape);
      NfTopPill pill() => tester.widget(find.byType(NfTopPill));
      final footprint = _insets(tester).top;
      expect((pill().hidden, _clearance(tester).top), (false, footprint));
      _scrolled(tester, to: 20, by: 20);
      await tester.pump();
      expect(pill().hidden, isFalse, reason: '20 dp is not enough');
      _scrolled(tester, to: 40, by: 20);
      await tester.pump();
      expect((pill().hidden, _clearance(tester).top), (true, 0));
      expect(_insets(tester).top, footprint, reason: 'it never changes');
      await tester.pumpAndSettle();
      _scrolled(tester, to: 39, by: -1);
      await tester.pump();
      expect((pill().hidden, _clearance(tester).top), (true, 0));
      _scrolled(tester, to: 15, by: -24);
      await tester.pump();
      expect((pill().hidden, _clearance(tester).top), (false, footprint));
      expect(_insets(tester).top, footprint);
    });

    testWidgets('only the landscape pill hides: a tablet\'s pill stays through '
        'the same scroll', (tester) async {
      await pumpRouterApp(tester, preset: FormFactorPreset.tabletPortrait);
      _scrolled(tester, to: 40, by: 40);
      await tester.pump();
      expect(tester.widget<NfTopPill>(find.byType(NfTopPill)).hidden, isFalse);
      expect(_clearance(tester).top, _insets(tester).top);
    });

    testWidgets('a scroll of the page shrinks the phone pill, and a tab '
        'change starts it again at full size', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final app = await pumpRouterApp(tester);
        NfBottomPill pill() => tester.widget(find.byType(NfBottomPill));
        _scrolled(tester, to: 40, by: 40);
        await tester.pump();
        expect(pill().compact, isTrue);
        await tester.tap(
          find.descendant(
            of: find.byType(NfBottomPill),
            matching: find.bySemanticsLabel('Explore'),
          ),
        );
        await tester.pumpAndSettle();
        expect(app.location, '/explore');
        expect(pill().compact, isFalse);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('a press of the open tab takes the page to its top, and the '
        "phone's pill is back at full size", (tester) async {
      await _pumpListShell(tester, FormFactorPreset.phonePortrait);
      await _dragDown(tester, 'home');
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is NfInteractive && widget.stopId == 'nav.home',
        ),
      );
      await tester.pumpAndSettle();
      expect(_positionOf(tester, 'home').pixels, 0);
      expect(_gaveWay(tester), isFalse);
    });

    // The owner, 27 December 2026: "if the scroll is little it grows again
    // automatically without needing scroll up instead of staying small".
    for (final preset in _phones) {
      final name = preset == FormFactorPreset.phonePortrait
          ? 'upright'
          : 'sideways';
      testWidgets(
        '$name: after a short drag whose finger goes back a little as '
        'it lifts, the pill has still given way; a real drag up brings it '
        'back',
        (tester) async {
          await _pumpListShell(tester, preset);
          final list = _positionOf(tester, 'home');
          final finger = await tester.startGesture(
            tester.getCenter(_list('home')),
          );
          // By a finger, and slowly, so that no fling follows.
          Future<void> move(double by, {int steps = 1}) async {
            for (var i = 0; i < steps; i++) {
              await finger.moveBy(Offset(0, by));
              await tester.pump(const Duration(milliseconds: 40));
            }
          }

          await move(-6, steps: 12);
          final low = list.pixels;
          expect(low, greaterThan(24));
          await move(1, steps: 3);
          await tester.pump(const Duration(milliseconds: 200));
          await finger.up();
          await tester.pumpAndSettle();
          expect(list.pixels, low - 3, reason: 'the finger went back 3 dp');
          expect(_gaveWay(tester), isTrue);

          list.jumpTo(400);
          await tester.pumpAndSettle();
          await tester.drag(_list('home'), const Offset(0, 80));
          await tester.pumpAndSettle();
          expect(list.pixels, greaterThan(300), reason: 'far from the top');
          expect(_gaveWay(tester), isFalse);
        },
      );

      testWidgets(
        '$name: a fling down leaves it so, and one up brings it back',
        (tester) async {
          await _pumpListShell(tester, preset);
          final list = _positionOf(tester, 'home');
          await tester.fling(_list('home'), const Offset(0, -120), 1200);
          await tester.pumpAndSettle();
          final low = list.pixels;
          expect(low, greaterThan(150));
          expect(_gaveWay(tester), isTrue);
          list.jumpTo(low + 1000);
          await tester.pumpAndSettle();
          await tester.fling(_list('home'), const Offset(0, 120), 1200);
          await tester.pumpAndSettle();
          expect(list.pixels, greaterThan(100), reason: 'not at the top');
          expect(_gaveWay(tester), isFalse);
        },
      );
    }

    testWidgets('the rebound at the end of a list leaves the pill small', (
      tester,
    ) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phonePortrait,
      );
      final view = _positionOf(tester, 'home').viewportDimension;
      shell.home.value = _listOf('short', length: view + 60);
      await tester.pumpAndSettle();
      final list = _positionOf(tester, 'short');
      expect(list.maxScrollExtent, 60);
      final finger = await tester.startGesture(
        tester.getCenter(_list('short')),
      );
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(list.pixels, greaterThan(60 + 48), reason: 'past its end');
      await tester.pump(const Duration(milliseconds: 200));
      await finger.up();
      await tester.pumpAndSettle();
      expect(list.pixels, 60);
      expect(_gaveWay(tester), isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('a pushed page\'s scroll leaves the pill alone: the state is '
        'the root page\'s, which is still there under it', (tester) async {
      final app = await pumpRouterApp(tester, location: '/settings');
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      _scrolled(tester, to: 300, by: 300, page: find.byType(SettingsPlacePage));
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expect(
        tester.widget<NfBottomPill>(find.byType(NfBottomPill)).compact,
        isFalse,
      );
    });

    testWidgets('a page pushed on the tab and popped leaves the pill as the '
        'root page left it: only a change of tab starts it again', (
      tester,
    ) async {
      final app = await pumpRouterApp(tester, location: '/settings');
      _scrolled(tester, to: 40, by: 40, page: find.byType(SettingsScreen));
      await tester.pump();
      NfBottomPill pill() => tester.widget(find.byType(NfBottomPill));
      expect(pill().compact, isTrue);
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expect(pill().compact, isTrue);
    });

    testWidgets('the page\'s own list moves the chrome, through the real '
        'scroll and the real tree', (tester) async {
      // A window 330 dp high is a phone on its side, and at 200 % text the
      // Settings block is taller than the room the top pill leaves.
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.phoneLandscape,
        location: '/settings',
      );
      tester.view.physicalSize = const Size(844 * 3, 330 * 3);
      await tester.pumpAndSettle();
      NfTopPill pill() => tester.widget(find.byType(NfTopPill));
      final scrollable = find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.maxScrollExtent, greaterThanOrEqualTo(30));
      expect(pill().hidden, isFalse);
      await tester.drag(scrollable, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThanOrEqualTo(30));
      expect(pill().hidden, isTrue);
      await tester.drag(scrollable, const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(pill().hidden, isFalse);
    });

    for (final dir in TextDirection.values) {
      testWidgets('TV, ${dir.name}: the rail is at the start, and the page '
          'centres itself in the room it leaves', (tester) async {
        await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          textDirection: dir,
        );
        final sizes = tester.element(find.byType(NfTvRail)).nf.sizes;
        final width = FormFactorPreset.tv.logicalSize.width;
        final rtl = dir == TextDirection.rtl;
        // The rail's items are centred in its body, which lies in from the
        // start edge by the kit's inset.
        final first = tester.getCenter(
          find
              .descendant(
                of: find.byType(NfTvRail),
                matching: find.byType(NfInteractive),
              )
              .first,
        );
        expect(
          rtl ? width - first.dx : first.dx,
          sizes.tvRailInset + sizes.tvRailWidth / 2,
        );
        // The footprint takes its room from the start edge, and the page is
        // centred in the rest of the window.
        final start = _insets(tester).start;
        expect(
          tester.getCenter(find.byType(NfEmptyState)).dx,
          closeTo(rtl ? (width - start) / 2 : (start + width) / 2, 0.5),
        );
      });
    }

    // The layer that holds the chrome takes no tap that is not the chrome's:
    // one test for a pill and one for the rail, which are laid out apart.
    for (final chrome in [NavChrome.bottomPill, NavChrome.tvRail]) {
      testWidgets('${chrome.name}: a tap on the page beside the chrome reaches '
          'the page', (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: _presetOf[chrome]!,
          location: '/settings',
        );
        // The row, and not its text: the ink lies over that. On a TV the page of
        // that name stands beside the list, and its name with it.
        await tester.tap(
          find.ancestor(
            of: find.text('General').first,
            matching: find.byType(NfInteractive),
          ),
        );
        await tester.pumpAndSettle();
        expect('${app.router.state.uri}', switch (chrome) {
          NavChrome.tvRail => besideTheList(settingsPage),
          _ => settingsPage,
        });
      });
    }

    // At rest on a pushed page the layer after the content builds nothing: off
    // a TV it is the fade that follows the root page, empty until a pop or a
    // back gesture brings the pill back (Ruling 3B-16), and on a TV there is
    // no layer (Ruling 3B-17).
    testWidgets('the content is the first child of the Stack, whatever the '
        'chrome, and a pushed page builds nothing after it', (tester) async {
      await pumpRouterApp(tester);
      List<Widget> children() => _layers(tester);
      expect(children().first, isA<ShellInsets>());
      expect(children(), hasLength(2));
      for (final preset in [
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
        FormFactorPreset.phoneLandscape,
      ]) {
        await pumpRouterApp(tester, preset: preset);
        expect(children().first, isA<ShellInsets>(), reason: preset.name);
        expect(children(), hasLength(2), reason: preset.name);
      }
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final app = await pumpGridRouterApp(
          tester,
          FakeGridSource(),
          preset: preset,
        );
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        expect(children().first, isA<ShellInsets>(), reason: preset.name);
        expect(
          _layerElements(tester),
          lessThanOrEqualTo(2),
          reason: '${preset.name}: at most the empty fade',
        );
        expect(app.location, '/home/$kGridPath', reason: preset.name);
      }
      expect(children(), hasLength(1), reason: 'no layer on a TV');
    });

    testWidgets('the page is in the shell-content group, a panel, and the TV '
        'rail alone is in a shell-rail group, a rail', (tester) async {
      Finder group(String id) => find.byWidgetPredicate(
        (w) => w is FocusGroup && w.id == id,
        description: 'FocusGroup $id',
      );
      await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      expect(
        tester.widget<FocusGroup>(group('shell-content')).kind,
        FocusGroupKind.panel,
      );
      expect(
        find.descendant(
          of: group('shell-content'),
          matching: find.byType(HomeScreen),
        ),
        findsOneWidget,
      );
      expect(group('shell-rail'), findsNothing, reason: 'no rail off a TV');
      await pumpRouterApp(tester, preset: FormFactorPreset.tv);
      expect(
        tester.widget<FocusGroup>(group('shell-rail')).kind,
        FocusGroupKind.rail,
      );
      expect(
        find.descendant(
          of: group('shell-rail'),
          matching: find.byType(NfTvRail),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: group('shell-content'),
          matching: find.byType(NfTvRail),
        ),
        findsNothing,
        reason: 'the rail is beside the page, not in it',
      );
    });

    testWidgets('a keyboard reaches the pill by Tab too, in one step after the '
        'page', (tester) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: '/settings',
      );
      await press(tester, 'D');
      expectFocus(settingsFirstStop);
      // Down goes along the list, and Up returns; Left stays, and so does Down
      // from the last. Right goes to the page beside the list, and Left comes back.
      // Up from the page's first goes to the pill (pill_focus_test.dart).
      await press(tester, 'U L R L');
      expectFocus(settingsFirstStop);
      for (final stop in settingsListStops.skip(1)) {
        await press(tester, 'D');
        expectFocus(stop);
      }
      await press(tester, 'L D');
      expectFocus(settingsListStops.last);
      for (final stop in settingsListStops.reversed.skip(1)) {
        await press(tester, 'U');
        expectFocus(stop);
      }
      // Tab passes the list in one step, takes the rows of the page beside it,
      // and then the pill.
      final passed = <String>[];
      while (passed.lastOrNull != 'nav.settings' && passed.length < 9) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        passed.add(focusedStopId()!);
      }
      expect(passed.removeLast(), 'nav.settings');
      expect(passed, isNotEmpty);
      expect(passed, everyElement(startsWith('settings-general.')));
    });
  });

  // e14 (Rulings 3B-15 to 3B-17): the shell publishes its footprint to every
  // page of the tab, and a pushed page puts zero over it, so the root page's
  // insets never change. A pill fades with the secondary animation of the
  // tab's root route, which the push, the pop and a back gesture drive: it
  // fades out as a page comes in, and in as one goes. While it fades over a
  // pushed page it takes no tap and no focus, and at rest on a pushed page
  // none is built. The TV rail does not fade: it goes on the push's first
  // frame and comes back on the pop's. A grid opened by openGrid is the page
  // pushed here, over Home.
  group('the chrome on a push and a pop', () {
    testWidgets(
      'phonePortrait: a push fades the bottom pill with the incoming page, part shown half way, and builds no chrome at its end',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        expect(_chromeOpacity(tester, NfBottomPill), 1, reason: 'at rest');
        await _openGrid(tester, app);
        // The push's first frame: the page comes in from nothing, and the
        // pill is still whole.
        expect(app.location, '/home/$kGridPath');
        final route = _gridRoute(tester);
        expect(route.animation!.value, 0);
        expect(_chromeOpacity(tester, NfBottomPill), 1);
        await tester.pump(const Duration(milliseconds: 100));
        final halfWay = route.animation!.value;
        expect(halfWay, inExclusiveRange(0, 1), reason: 'half way');
        expect(
          _chromeOpacity(tester, NfBottomPill),
          inExclusiveRange(0, 1),
          reason: 'part shown',
        );
        expect(
          _chromeOpacity(tester, NfBottomPill)! + _pageOpacity(tester),
          closeTo(1, 1e-9),
          reason: 'as clear as the incoming page is not',
        );
        await tester.pumpAndSettle();
        expect(route.animation!.isCompleted, isTrue);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        expect(_layerElements(tester), lessThanOrEqualTo(2));
      },
    );

    testWidgets(
      'a pop brings the pill back from the pop\'s first frame, fading in with the outgoing page',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pump();
        // The pop's first frame: the pill is built, as clear as the page is
        // whole.
        expect(app.location, '/home');
        expect(route.animation!.value, 1);
        expect(
          _chromeOpacity(tester, NfBottomPill),
          closeTo(0, 1e-9),
          reason: 'built, and fading in',
        );
        await tester.pump(const Duration(milliseconds: 100));
        final halfWay = route.animation!.value;
        expect(halfWay, inExclusiveRange(0, 1), reason: 'half way out');
        expect(
          _chromeOpacity(tester, NfBottomPill)! + _pageOpacity(tester),
          closeTo(1, 1e-9),
          reason: 'as clear as the outgoing page is not',
        );
        await tester.pumpAndSettle();
        expect(find.byType(GridPage, skipOffstage: false), findsNothing);
        expect(_chromeOpacity(tester, NfBottomPill), 1);
      },
    );

    testWidgets(
      'the root page\'s ShellInsets are the footprint before, during and after a push and a pop, and the pushed page\'s are zero from its first frame',
      (tester) async {
        for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
          final reason = chrome.name;
          final footprint = _footprints[chrome]!;
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(tester, source, preset: preset);
          expect(_rootInsets(tester), footprint, reason: '$reason: before');
          await _openGrid(tester, app);
          expect(app.location, '/home/$kGridPath', reason: reason);
          // The focus engine hears the same (3I-3), and measures it in the
          // whole of the shell's body, which is the window here.
          final body = Offset.zero & preset.logicalSize;
          expect(_revealRoom(tester, HomeScreen), (
            footprint.top,
            footprint.bottom,
            body,
          ), reason: '$reason: the root, for the focus engine');
          final (top, bottom, _) = _revealRoom(tester, GridPage);
          expect((top, bottom), (0, 0), reason: '$reason: the pushed page');
          // Every frame of the push, from its first.
          for (var frame = 0; frame < 5; frame++) {
            expect(
              (_rootInsets(tester), _gridInsets(tester)),
              (footprint, EdgeInsetsDirectional.zero),
              reason: '$reason: the push, frame $frame',
            );
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.pumpAndSettle();
          expect(
            (_rootInsets(tester), _gridInsets(tester)),
            (footprint, EdgeInsetsDirectional.zero),
            reason: '$reason: at rest on the pushed page',
          );
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(app.location, '/home', reason: reason);
          // Every frame of the pop, while the page is there to ask.
          for (var frame = 0; frame < 4; frame++) {
            expect(
              (_rootInsets(tester), _gridInsets(tester)),
              (footprint, EdgeInsetsDirectional.zero),
              reason: '$reason: the pop, frame $frame',
            );
            await tester.pump(const Duration(milliseconds: 50));
          }
          await tester.pumpAndSettle();
          expect(
            find.byType(GridPage, skipOffstage: false),
            findsNothing,
            reason: reason,
          );
          expect(_rootInsets(tester), footprint, reason: '$reason: after');
        }
      },
    );

    testWidgets(
      'iOS: half way through a swipe back the pill is part shown over the root, and a swipe let go early fades it out again',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        final footprint = _rootInsets(tester);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        final width = FormFactorPreset.phonePortrait.logicalSize.width;
        // From the start edge, past the drag's slop, and on to short of half
        // the width: the page follows the finger, the slop's 20 dp included.
        final swipe = await tester.startGesture(const Offset(5, 400));
        await swipe.moveBy(const Offset(20, 0));
        await tester.pump();
        await swipe.moveBy(Offset(width * .45 - 20, 0));
        await tester.pump();
        final halfWay = route.animation!.value;
        expect(halfWay, closeTo(.55, .01), reason: 'the page follows');
        expect(
          _chromeOpacity(tester, NfBottomPill),
          closeTo(1 - halfWay, 1e-9),
          reason: 'part shown',
        );
        expect(
          find.byType(HomeScreen),
          findsOneWidget,
          reason: 'over the root, on show beside the page',
        );
        expect(_rootInsets(tester), footprint);
        expect(_takesTapOrFocus(tester), (
          false,
          false,
        ), reason: 'no tap, no focus');
        // Let go short of half way: the page goes back, and the pill fades
        // out with it.
        await swipe.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          _chromeOpacity(tester, NfBottomPill),
          allOf(greaterThan(0), lessThan(1 - halfWay)),
          reason: 'fading out again',
        );
        await tester.pumpAndSettle();
        expect(app.location, '/home/$kGridPath');
        expect(route.animation!.isCompleted, isTrue);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        expect(_rootInsets(tester), footprint);
        // A swipe on to the far edge uncovers the root whole, and the pill is
        // whole with it, still held over the page; let go, it pops the page,
        // and the pill stays.
        final pop = await tester.startGesture(const Offset(5, 400));
        await pop.moveBy(const Offset(20, 0));
        await tester.pump();
        await pop.moveBy(Offset(width * .7 - 20, 0));
        await tester.pump();
        expect(route.animation!.value, closeTo(.3, .01));
        expect(
          _chromeOpacity(tester, NfBottomPill),
          closeTo(1 - route.animation!.value, 1e-9),
        );
        await pop.moveBy(Offset(width, 0));
        await tester.pump();
        expect(route.animation!.isDismissed, isTrue, reason: 'at the edge');
        expect(app.location, '/home/$kGridPath', reason: 'still held');
        expect(_chromeOpacity(tester, NfBottomPill), 1);
        await pop.up();
        await tester.pumpAndSettle();
        expect(app.location, '/home');
        expect(_chromeOpacity(tester, NfBottomPill), 1);
        expect(_rootInsets(tester), footprint);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Android: half way through a predictive back gesture the pill is part shown, and a cancelled gesture fades it out again',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        final footprint = _rootInsets(tester);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        await _backGesture(tester, 'startBackGesture');
        // A device draws frames between the start and the first progress.
        await tester.pump();
        await _backGesture(tester, 'updateBackGestureProgress', .5);
        await tester.pump();
        expect(route.animation!.value, closeTo(.5, 1e-9));
        expect(
          _chromeOpacity(tester, NfBottomPill),
          closeTo(.5, 1e-9),
          reason: 'part shown',
        );
        expect(_rootInsets(tester), footprint);
        expect(_takesTapOrFocus(tester), (
          false,
          false,
        ), reason: 'no tap, no focus');
        // Cancelled: the page comes back, and the pill fades out with it.
        await _backGesture(tester, 'cancelBackGesture');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          _chromeOpacity(tester, NfBottomPill),
          allOf(greaterThan(0), lessThan(.5)),
          reason: 'fading out again',
        );
        await tester.pumpAndSettle();
        expect(app.location, '/home/$kGridPath');
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        expect(_rootInsets(tester), footprint);
        // Committed: the page pops, and the pill is whole once it has gone.
        await _backGesture(tester, 'startBackGesture');
        await tester.pump();
        await _backGesture(tester, 'updateBackGestureProgress', .5);
        await tester.pump();
        await _backGesture(tester, 'commitBackGesture');
        await tester.pumpAndSettle();
        expect(app.location, '/home');
        expect(_chromeOpacity(tester, NfBottomPill), 1);
        expect(_rootInsets(tester), footprint);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets(
      'the fading pill takes no tap and no focus: a tap on it during the push changes no tab',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        expect(_takesTapOrFocus(tester), (true, true), reason: 'at the root');
        await _openGrid(tester, app);
        await tester.pump(const Duration(milliseconds: 100));
        final library = find.byKey(const ValueKey('nf.item.library'));
        expect(library, findsOneWidget, reason: 'the pill is there');
        expect(
          _chromeOpacity(tester, NfBottomPill),
          inExclusiveRange(0, 1),
          reason: 'and fading',
        );
        expect(_takesTapOrFocus(tester), (false, false), reason: 'the push');
        // No focus: the stop cannot take it, and a request is refused.
        final node = stopNode('nav.library');
        expect(node, isNotNull);
        expect(node!.canRequestFocus, isFalse);
        node.requestFocus();
        await tester.pump();
        expect(node.hasFocus, isFalse);
        expect(focusedStopId(), isNot(startsWith('nav.')));
        // No tap: it goes to what lies under the pill.
        await tester.tap(library, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(app.location, '/home/$kGridPath');
        expect(_shellTab(tester), AppDestination.home);
      },
    );

    testWidgets(
      'tabletLandscape, desktop and phoneLandscape: the top pill fades the same way',
      (tester) async {
        for (final preset in [
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
          FormFactorPreset.phoneLandscape,
        ]) {
          final reason = preset.name;
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(tester, source, preset: preset);
          expect(_chromeOpacity(tester, NfTopPill), 1, reason: reason);
          await _openGrid(tester, app);
          final route = _gridRoute(tester);
          expect(
            _chromeOpacity(tester, NfTopPill),
            1,
            reason: '$reason: the push\'s first frame',
          );
          await tester.pump(const Duration(milliseconds: 100));
          var value = route.animation!.value;
          expect(value, inExclusiveRange(0, 1), reason: reason);
          expect(
            _chromeOpacity(tester, NfTopPill)! + _pageOpacity(tester),
            closeTo(1, 1e-9),
            reason: '$reason: half way in, with the page',
          );
          await tester.pumpAndSettle();
          expect(
            find.byType(NfTopPill, skipOffstage: false),
            findsNothing,
            reason: '$reason: at rest on the pushed page',
          );
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(
            _chromeOpacity(tester, NfTopPill)! + _pageOpacity(tester),
            closeTo(1, 1e-9),
            reason: '$reason: the pop\'s first frame, with the page',
          );
          await tester.pump(const Duration(milliseconds: 100));
          value = route.animation!.value;
          expect(value, inExclusiveRange(0, 1), reason: reason);
          expect(
            _chromeOpacity(tester, NfTopPill)! + _pageOpacity(tester),
            closeTo(1, 1e-9),
            reason: '$reason: half way out, with the page',
          );
          await tester.pumpAndSettle();
          expect(app.location, '/home', reason: reason);
          expect(_chromeOpacity(tester, NfTopPill), 1, reason: reason);
        }
      },
    );

    testWidgets(
      'TV: the rail goes on the push\'s first frame and comes back on the pop\'s, and the root page\'s start inset never changes',
      (tester) => _tvRailThroughPushAndPop(tester, TextDirection.ltr),
    );

    testWidgets(
      'TV, right to left: the rail goes on the push\'s first frame and comes back on the pop\'s, and the root page\'s start inset never changes',
      (tester) => _tvRailThroughPushAndPop(tester, TextDirection.rtl),
    );

    testWidgets(
      'at rest on a pushed page nothing of the chrome is built, and nothing asks for a frame',
      (tester) async {
        for (final MapEntry(key: chrome, value: preset) in _presetOf.entries) {
          final reason = chrome.name;
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(tester, source, preset: preset);
          await _openGrid(tester, app);
          await tester.pumpAndSettle();
          source.fetches.single.answer(gridItems(4));
          await tester.pumpAndSettle();
          expect(app.location, '/home/$kGridPath', reason: reason);
          expect(
            find.byType(_chromeType[chrome]!, skipOffstage: false),
            findsNothing,
            reason: reason,
          );
          expect(
            _layerElements(tester),
            lessThanOrEqualTo(2),
            reason: '$reason: at most the empty fade',
          );
          expect(tester.hasRunningAnimations, isFalse, reason: reason);
          expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
          await tester.binding.delayed(const Duration(seconds: 5));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
        }
      },
    );

    // A pop the router makes, as the app navigator's goTab to the tab showing
    // makes it, happens while the shell is built: the navigator updates its
    // pages there. The pill is back from that frame, as for a Back.
    testWidgets(
      'a go back to the tab\'s root from a pushed page brings the pill back in its first frame, as a pop does',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        app.container.read(appNavigatorProvider).goTab(AppDestination.home);
        await tester.pump();
        expect(app.location, '/home');
        expect(
          _chromeOpacity(tester, NfBottomPill),
          isNotNull,
          reason: 'back in the first frame',
        );
        await tester.pumpAndSettle();
        expect(find.byType(GridPage, skipOffstage: false), findsNothing);
        expect(_chromeOpacity(tester, NfBottomPill), 1);
      },
    );

    // The tabs may be built after the chrome in a frame: as they are laid out,
    // under a LayoutBuilder say. A root that takes the cover then, as a tab
    // comes back with a page pushed on it, is seen once that frame is done,
    // and the pill over the pushed page goes.
    testWidgets(
      'a root that takes the cover after the chrome was built, as under a LayoutBuilder, leaves no pill over a pushed page once that frame is done',
      (tester) async {
        Widget page(GoRouterState state, {bool root = false}) => TabPage(
          pageKey: state.pageKey,
          root: root,
          child: const SizedBox.expand(),
        );
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            StatefulShellRoute(
              navigatorContainerBuilder: (context, shell, children) =>
                  LayoutBuilder(
                    builder: (context, constraints) => CurrentTabContainer(
                      navigationShell: shell,
                      children: children,
                    ),
                  ),
              builder: (context, state, shell) =>
                  AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (context, state) => page(state, root: true),
                      routes: [
                        GoRoute(
                          path: 'sub',
                          builder: (context, state) => page(state),
                        ),
                      ],
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/search',
                      builder: (context, state) => page(state, root: true),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (context) => router,
          theme: NfTheme.build(device: DeviceClass.phone),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          above: (app) =>
              ProviderScope(overrides: [noDebrid, noRemote], child: app),
        );
        await tester.pumpAndSettle();
        final pill = find.byType(NfBottomPill, skipOffstage: false);
        expect(pill, findsOneWidget);
        unawaited(router.push('/home/sub'));
        await tester.pumpAndSettle();
        expect(pill, findsNothing, reason: 'a page pushed on Home');
        final shell = tester.state<StatefulNavigationShellState>(
          find.byType(StatefulNavigationShell),
        );
        shell.goBranch(1);
        await tester.pumpAndSettle();
        expect(pill, findsOneWidget, reason: 'Search, at its root');
        // It fades with the root on show, Search's, and not with Home's,
        // which went with its tab.
        final fade = _fadesOver(tester, NfBottomPill).single;
        expect(
          _follows(
            fade.opacity,
            ModalRoute.of(tester.element(find.byType(TabPage)))!
                .secondaryAnimation!,
          ),
          isTrue,
        );
        shell.goBranch(0);
        await tester.pumpAndSettle();
        expect(router.state.matchedLocation, '/home/sub');
        expect(pill, findsNothing, reason: 'Home, with its pushed page');
      },
    );

    // Ruling 3B-52: the pill moves as one with the page. Where the page
    // transition fades the page, the kit's NfPageTransitionsBuilder off a
    // gesture, the pill fades with it on the kit's curve: on an Android phone,
    // and on Windows, the same builder without predictive back.
    testWidgets(
      'Android and desktop: the pill is as clear as the incoming page is not, on the kit\'s curve, in every frame of a push and of a pop',
      (tester) async {
        final android = defaultTargetPlatform == TargetPlatform.android;
        final pill = android ? NfBottomPill : NfTopPill;
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(
          tester,
          source,
          preset: android
              ? FormFactorPreset.phonePortrait
              : FormFactorPreset.desktop,
        );
        await _openGrid(tester, app);
        final route = _gridRoute(tester);
        var frame = 0;
        while (!route.animation!.isCompleted) {
          expect(
            _chromeOpacity(tester, pill)! + _pageOpacity(tester),
            closeTo(1, 1e-9),
            reason: 'the push, frame $frame',
          );
          await tester.pump(const Duration(milliseconds: 16));
          frame++;
        }
        expect(frame, greaterThan(10), reason: 'a push of 200 ms');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pump();
        frame = 0;
        while (!route.animation!.isDismissed) {
          expect(
            _chromeOpacity(tester, pill)! + _pageOpacity(tester),
            closeTo(1, 1e-9),
            reason: 'the pop, frame $frame',
          );
          await tester.pump(const Duration(milliseconds: 16));
          frame++;
        }
        expect(frame, greaterThan(10), reason: 'a pop of 200 ms');
        await tester.pumpAndSettle();
        expect(app.location, '/home');
        expect(_chromeOpacity(tester, pill), 1);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.windows,
      }),
    );

    // On Cupertino the page slides in and out and never fades: the pill
    // follows the slide on its curve. Under a swipe, and the settle after it,
    // the slide follows the finger in a line, and so does the pill. Each swipe
    // is let go one way: short of half way it settles back, past it it pops.
    testWidgets(
      'iOS and macOS: the pill follows the page\'s slide on its curve through a push and a pop, and the finger under a swipe and its settle',
      (tester) async {
        final ios = defaultTargetPlatform == TargetPlatform.iOS;
        final pill = ios ? NfBottomPill : NfTopPill;
        final preset = ios
            ? FormFactorPreset.phonePortrait
            : FormFactorPreset.desktop;
        final width = preset.logicalSize.width;
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source, preset: preset);
        void expectSlide(String reason) => expect(
          _chromeOpacity(tester, pill),
          closeTo(_pageSlide(tester), 1e-9),
          reason: reason,
        );
        await _openGrid(tester, app);
        final route = _gridRoute(tester);
        var frame = 0;
        while (!route.animation!.isCompleted) {
          expectSlide('the push, frame $frame');
          await tester.pump(const Duration(milliseconds: 16));
          frame++;
        }
        expect(frame, greaterThan(25), reason: 'a push of 500 ms');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pump();
        frame = 0;
        while (!route.animation!.isDismissed) {
          expectSlide('the pop, frame $frame');
          await tester.pump(const Duration(milliseconds: 16));
          frame++;
        }
        expect(frame, greaterThan(25), reason: 'a pop of 500 ms');
        await tester.pumpAndSettle();
        expect(_chromeOpacity(tester, pill), 1);
        for (final (reach, pops) in [(.4, false), (.7, true)]) {
          final reason = 'a swipe to ${reach * 100} %';
          unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
          await tester.pumpAndSettle();
          final swiped = _gridRoute(tester);
          final swipe = await tester.startGesture(const Offset(5, 400));
          await swipe.moveBy(const Offset(20, 0));
          await tester.pump();
          for (var step = 1; step <= 4; step++) {
            await swipe.moveBy(Offset((width * reach - 20) / 4, 0));
            await tester.pump(const Duration(milliseconds: 16));
            expectSlide('$reason, step $step');
          }
          await swipe.up();
          await tester.pump();
          frame = 0;
          while (swiped.animation!.isAnimating) {
            expectSlide('$reason, its settle, frame $frame');
            await tester.pump(const Duration(milliseconds: 16));
            frame++;
          }
          expect(frame, greaterThan(3), reason: '$reason: a settle');
          await tester.pumpAndSettle();
          expect(app.location, pops ? '/home' : '/home/$kGridPath');
          if (!pops) {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          }
          expect(_chromeOpacity(tester, pill), 1, reason: reason);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      }),
    );

    // Review I1: at a commit Flutter restarts the route from its end as it
    // pops (FL/widgets/routes.dart:603-606), and the page fades out on the
    // commit's own curve. The pill comes in from where the drag left it, as
    // much of the way from there to whole as the page has faded.
    testWidgets(
      'Android: a committed predictive back gesture brings the pill in from where the drag left it, with no drop in its first frame',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        await _backGesture(tester, 'startBackGesture');
        await tester.pump();
        await _backGesture(tester, 'updateBackGestureProgress', .5);
        await tester.pump();
        final dragged = _chromeOpacity(tester, NfBottomPill)!;
        expect(dragged, closeTo(.5, 1e-9), reason: 'where the drag left it');
        await _backGesture(tester, 'commitBackGesture');
        await tester.pump();
        // The commit's first frame: the route starts again from its end, the
        // page is whole, and the pill stays where the drag left it.
        expect(app.location, '/home');
        expect(route.animation!.value, 1);
        expect(_pageOpacity(tester), 1);
        expect(
          _chromeOpacity(tester, NfBottomPill),
          closeTo(dragged, 1e-9),
          reason: 'no drop',
        );
        var frame = 0;
        var last = dragged;
        while (true) {
          await tester.pump(const Duration(milliseconds: 16));
          if (route.animation!.isDismissed) break;
          frame++;
          final opacity = _chromeOpacity(tester, NfBottomPill)!;
          expect(
            opacity,
            closeTo(dragged + (1 - dragged) * (1 - _pageOpacity(tester)), 1e-9),
            reason: 'frame $frame: as the page fades',
          );
          expect(opacity, greaterThanOrEqualTo(last), reason: 'frame $frame');
          last = opacity;
        }
        expect(frame, greaterThan(5), reason: 'a commit of 200 ms');
        await tester.pumpAndSettle();
        expect(find.byType(GridPage, skipOffstage: false), findsNothing);
        expect(_chromeOpacity(tester, NfBottomPill), 1);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    // The 3B-7 re-review's N1 (Ruling 3B-55): a commit sent with no progress,
    // as a fast flick may send it, leaves the route's value where it was, at
    // its end, so no jump tells it. Its statuses do: reverse as the route pops,
    // completed as Flutter starts it again from its end, then reverse. The
    // pill rides the commit's curve with the page, from nothing.
    testWidgets(
      "Android: a predictive back gesture committed with no progress brings the pill in on the commit's curve, as the page fades",
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        await _backGesture(tester, 'startBackGesture');
        await tester.pump();
        await _backGesture(tester, 'commitBackGesture');
        await tester.pump();
        expect(app.location, '/home');
        expect(route.animation!.value, 1);
        expect(_chromeOpacity(tester, NfBottomPill), 0, reason: 'from nothing');
        var frame = 0;
        while (true) {
          await tester.pump(const Duration(milliseconds: 16));
          if (route.animation!.isDismissed) break;
          frame++;
          expect(
            _chromeOpacity(tester, NfBottomPill),
            closeTo(1 - _pageOpacity(tester), 1e-9),
            reason: 'frame $frame: as the page fades',
          );
        }
        expect(frame, greaterThan(5), reason: 'a commit of 200 ms');
        await tester.pumpAndSettle();
        expect(find.byType(GridPage, skipOffstage: false), findsNothing);
        expect(_chromeOpacity(tester, NfBottomPill), 1);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    // The pill is a function of the root route's value on the kit's fade,
    // and on Cupertino of the value and the run's direction, which is latched
    // as the run starts. So a transition turned back part way, or a pop that
    // a push takes over (the root's animation hops from one route's to the
    // other's), moves it on with no jump: never more in a frame than its curve
    // allows for how far the route's value moved.
    testWidgets(
      'a push interrupted by a pop, and a pop interrupted by a push, move the pill with no jump',
      (tester) async {
        final slides = defaultTargetPlatform == TargetPlatform.iOS;
        final curve = slides
            ? Curves.fastEaseInToSlowEaseOut
            : const NfMotion().standardCurve;
        final steepest = _steepest(curve);
        for (final popFirst in [false, true]) {
          final reason = popFirst
              ? 'a pop interrupted by a push'
              : 'a push interrupted by a pop';
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(tester, source);
          final root = ModalRoute.of(
            tester.element(find.byType(HomeScreen, skipOffstage: false)),
          )!.secondaryAnimation!;
          await _openGrid(tester, app);
          if (popFirst) {
            await tester.pumpAndSettle();
            await tester.binding.handlePopRoute();
            await tester.pump();
          }
          await tester.pump(const Duration(milliseconds: 64));
          expect(
            root.value,
            inExclusiveRange(0, 1),
            reason: '$reason: part way',
          );
          if (popFirst) {
            unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
          } else {
            await tester.binding.handlePopRoute();
          }
          var lastValue = root.value;
          var lastOpacity = _chromeOpacity(tester, NfBottomPill)!;
          for (var frame = 0; frame < 40; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            final opacity = _chromeOpacity(tester, NfBottomPill);
            if (opacity == null) break;
            final value = root.value;
            if (!slides) {
              expect(
                opacity,
                closeTo(1 - curve.transform(value), 1e-9),
                reason: '$reason, frame $frame',
              );
            }
            expect(
              (opacity - lastOpacity).abs(),
              lessThanOrEqualTo(steepest * (value - lastValue).abs() + 1e-3),
              reason: '$reason, frame $frame: no jump',
            );
            (lastValue, lastOpacity) = (value, opacity);
          }
          await tester.pumpAndSettle();
          if (popFirst) {
            expect(app.location, '/home/$kGridPath', reason: reason);
            expect(
              find.byType(NfBottomPill, skipOffstage: false),
              findsNothing,
              reason: reason,
            );
          } else {
            expect(app.location, '/home', reason: reason);
            expect(_chromeOpacity(tester, NfBottomPill), 1, reason: reason);
          }
          expect(tester.hasRunningAnimations, isFalse, reason: reason);
          expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    // Review M4, case 1: a page whose route the root's does not transition
    // to, a full-screen dialog's, leaves the root's secondary animation
    // dismissed, and nothing drives it. Away from a root the pill shows only
    // while that animation runs or a gesture is in progress, so no pill shows
    // over such a page, from its first frame.
    testWidgets(
      'a page the root does not transition to, a full-screen dialog, has no pill over it',
      (tester) async {
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            StatefulShellRoute(
              navigatorContainerBuilder: (context, shell, children) =>
                  CurrentTabContainer(
                    navigationShell: shell,
                    children: children,
                  ),
              builder: (context, state, shell) =>
                  AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (context, state) => TabPage(
                        pageKey: state.pageKey,
                        root: true,
                        child: const SizedBox.expand(),
                      ),
                      routes: [
                        GoRoute(
                          path: 'sheet',
                          pageBuilder: (context, state) => MaterialPage<void>(
                            key: state.pageKey,
                            fullscreenDialog: true,
                            child: TabPage(
                              pageKey: state.pageKey,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (context) => router,
          theme: NfTheme.build(device: DeviceClass.phone),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          above: (app) =>
              ProviderScope(overrides: [noDebrid, noRemote], child: app),
        );
        await tester.pumpAndSettle();
        final pill = find.byType(NfBottomPill, skipOffstage: false);
        expect(pill, findsOneWidget);
        unawaited(router.push('/home/sheet'));
        await tester.pump();
        expect(router.state.matchedLocation, '/home/sheet');
        expect(pill, findsNothing, reason: 'from the push\'s first frame');
        await tester.pumpAndSettle();
        expect(pill, findsNothing, reason: 'at rest over the page');
        expect(_layerElements(tester), lessThanOrEqualTo(2));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(pill, findsOneWidget, reason: 'back at the root');
        await tester.pumpAndSettle();
        expect(_chromeOpacity(tester, NfBottomPill), 1);
      },
    );

    // The final re-review's concern 5 (Ruling 3B-71, R2): a gesture holds the
    // root's animation short of its end when that animation had left its
    // start, not dismissed, as the gesture began. A predictive back whose
    // start event carries progress sets the route part way before the flag is
    // raised (FL/widgets/routes.dart:566-569). Dragged to the far edge and
    // held there, the root is wholly shown, and so is the pill.
    testWidgets(
      'Android: a predictive back begun part way, then held at the far edge, keeps the pill built and whole',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        source.fetches.single.answer(gridItems(4));
        await tester.pumpAndSettle();
        final route = _gridRoute(tester);
        await _backGesture(tester, 'startBackGesture', .3);
        await tester.pump();
        expect(route.animation!.value, closeTo(.7, 1e-9), reason: 'part way');
        await _backGesture(tester, 'updateBackGestureProgress', 1);
        await tester.pump();
        expect(route.animation!.isDismissed, isTrue, reason: 'the far edge');
        // Held there.
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          _chromeOpacity(tester, NfBottomPill),
          1,
          reason: 'the root wholly shown, and the pill whole over it',
        );
        await _backGesture(tester, 'cancelBackGesture');
        await tester.pumpAndSettle();
        expect(route.animation!.isCompleted, isTrue, reason: 'let go');
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    // The 3B-7 re-review's N2 (Ruling 3B-55): a page pushed over a full-screen
    // dialog's page leaves the root's animation dismissed and still. A back
    // gesture there turns the navigator's flag on, but the root's animation
    // was not at its end as the gesture began, so the gesture is not on the
    // page over the root, and no pill is built. Before, a whole one was, over
    // the page.
    testWidgets(
      'a back gesture on a page over a full-screen dialog builds no pill: a dismissed, still animation is not short of its end',
      (tester) async {
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            StatefulShellRoute(
              navigatorContainerBuilder: (context, shell, children) =>
                  CurrentTabContainer(
                    navigationShell: shell,
                    children: children,
                  ),
              builder: (context, state, shell) =>
                  AppShell(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/home',
                      builder: (context, state) => TabPage(
                        pageKey: state.pageKey,
                        root: true,
                        child: const SizedBox.expand(),
                      ),
                      routes: [
                        GoRoute(
                          path: 'sheet',
                          pageBuilder: (context, state) => MaterialPage<void>(
                            key: state.pageKey,
                            fullscreenDialog: true,
                            child: TabPage(
                              pageKey: state.pageKey,
                              child: const SizedBox.expand(),
                            ),
                          ),
                          routes: [
                            GoRoute(
                              path: 'page',
                              builder: (context, state) => TabPage(
                                pageKey: state.pageKey,
                                child: const SizedBox.expand(
                                  key: ValueKey('over the sheet'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (context) => router,
          theme: NfTheme.build(device: DeviceClass.phone),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          above: (app) =>
              ProviderScope(overrides: [noDebrid, noRemote], child: app),
        );
        await tester.pumpAndSettle();
        final pill = find.byType(NfBottomPill, skipOffstage: false);
        unawaited(router.push('/home/sheet'));
        await tester.pumpAndSettle();
        unawaited(router.push('/home/sheet/page'));
        await tester.pumpAndSettle();
        expect(pill, findsNothing, reason: 'at rest over the page');
        final top = ModalRoute.of(
          tester.element(find.byKey(const ValueKey('over the sheet'))),
        )!;
        await _backGesture(tester, 'startBackGesture');
        await tester.pump();
        await _backGesture(tester, 'updateBackGestureProgress', .5);
        await tester.pump();
        expect(top.animation!.value, closeTo(.5, 1e-9), reason: 'held');
        expect(pill, findsNothing, reason: 'half way through the gesture');
        await _backGesture(tester, 'cancelBackGesture');
        await tester.pump();
        expect(pill, findsNothing, reason: 'as the page settles back');
        await tester.pumpAndSettle();
        expect(pill, findsNothing);
        expect(_layerElements(tester), lessThanOrEqualTo(2));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    // The gesture flag is the branch navigator's. A back gesture on a grid
    // opened from a grid drives the upper grid alone, and the root's animation
    // stays at its end: the tab is not going back to its root, and no pill is
    // built for it.
    testWidgets(
      'a back gesture on a page pushed over a pushed page builds no chrome',
      (tester) async {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(tester, source);
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        await _openGrid(tester, app);
        await tester.pumpAndSettle();
        final grids = find.byType(GridPage, skipOffstage: false);
        expect(grids, findsNWidgets(2));
        final upper = ModalRoute.of(tester.element(grids.last))!;
        await _backGesture(tester, 'startBackGesture');
        await tester.pump();
        await _backGesture(tester, 'updateBackGestureProgress', .5);
        await tester.pump();
        expect(upper.animation!.value, closeTo(.5, 1e-9), reason: 'held');
        expect(
          find.byType(NfBottomPill, skipOffstage: false),
          findsNothing,
          reason: 'half way through the gesture',
        );
        await _backGesture(tester, 'cancelBackGesture');
        await tester.pumpAndSettle();
        expect(find.byType(NfBottomPill, skipOffstage: false), findsNothing);
        expect(_layerElements(tester), lessThanOrEqualTo(2));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    // Reduce Motion leaves the page transition as it is, and the pill has no
    // motion of its own to cut: it is as clear as the page is whole in every
    // frame, gone in the frame the push ends and whole in the frame the pop
    // ends. Left to right, then right to left.
    testWidgets(
      'under Reduce Motion the chrome follows the route as fast as the route goes',
      (tester) async {
        for (final direction in TextDirection.values) {
          final reason = direction.name;
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(
            tester,
            source,
            reduceMotion: true,
            textDirection: direction,
          );
          await _openGrid(tester, app);
          final route = _gridRoute(tester);
          var frame = 0;
          while (!route.animation!.isCompleted) {
            expect(
              _chromeOpacity(tester, NfBottomPill)! + _pageOpacity(tester),
              closeTo(1, 1e-9),
              reason: '$reason: the push, frame $frame',
            );
            await tester.pump(const Duration(milliseconds: 16));
            frame++;
          }
          expect(
            find.byType(NfBottomPill, skipOffstage: false),
            findsNothing,
            reason: '$reason: the frame the push ends in',
          );
          expect(tester.hasRunningAnimations, isFalse, reason: reason);
          await tester.binding.handlePopRoute();
          await tester.pump();
          frame = 0;
          while (!route.animation!.isDismissed) {
            expect(
              _chromeOpacity(tester, NfBottomPill)! + _pageOpacity(tester),
              closeTo(1, 1e-9),
              reason: '$reason: the pop, frame $frame',
            );
            await tester.pump(const Duration(milliseconds: 16));
            frame++;
          }
          expect(
            _chromeOpacity(tester, NfBottomPill),
            1,
            reason: '$reason: the frame the pop ends in',
          );
          await tester.pumpAndSettle();
          expect(app.location, '/home', reason: reason);
          expect(_chromeOpacity(tester, NfBottomPill), 1, reason: reason);
        }
      },
    );
  });

  // A page may stand at its top with no scroll to say so: it shows a new list,
  // or its list got too short to scroll. The list tells its new measures alone,
  // and the pill comes back at them, as at a scroll that ends there (plan 3S,
  // Task 3S-14). Only the root page's lists are heard.
  group('the lists of the root page', () {
    for (final preset in _phones) {
      final name = preset.name;

      testWidgets('$name: a new list in the place of a scrolled one puts the '
          'pill back, and starts the travel again', (tester) async {
        final shell = await _pumpListShell(tester, preset);
        await _dragDown(tester, 'home');
        shell.home.value = _listOf('second');
        await tester.pumpAndSettle();
        expect(_positionOf(tester, 'second').pixels, 0);
        expect(_gaveWay(tester), isFalse);
        _positionOf(tester, 'second').jumpTo(20);
        shell.home.value = _listOf('third');
        await tester.pumpAndSettle();
        _positionOf(tester, 'third').jumpTo(20);
        await tester.pump();
        expect(_gaveWay(tester), isFalse, reason: '20 dp down each, not 40');
      });

      testWidgets('$name: a scrolled list that gets so short that it stands at '
          'its top puts the pill back', (tester) async {
        final shell = await _pumpListShell(tester, preset);
        await _dragDown(tester, 'home');
        shell.home.value = _listOf('home', length: 300);
        await tester.pumpAndSettle();
        expect(_positionOf(tester, 'home').pixels, 0);
        expect(_gaveWay(tester), isFalse);
      });

      testWidgets('$name: a scrolled list that gets longer, a row beside it '
          'that does, and a window of another size leave the pill as it is', (
        tester,
      ) async {
        final shell = await _pumpListShell(tester, preset);
        Widget page({double length = 3000, double chips = 3000}) => Column(
          children: [
            SizedBox(
              height: 40,
              child: _listOf('chips', length: chips, axis: Axis.horizontal),
            ),
            Expanded(child: _listOf('home', length: length)),
          ],
        );
        shell.home.value = page();
        await tester.pumpAndSettle();
        final offset = await _dragDown(tester, 'home');
        final (home, chips) = (
          _positionOf(tester, 'home').maxScrollExtent,
          _positionOf(tester, 'chips').maxScrollExtent,
        );
        final built = await _chromeBuilds(tester, () async {
          shell.home.value = page(length: 4000);
          await tester.pumpAndSettle();
          shell.home.value = page(length: 4000, chips: 4000);
          await tester.pumpAndSettle();
        });
        expect(_positionOf(tester, 'home').maxScrollExtent, home + 1000);
        expect(_positionOf(tester, 'chips').maxScrollExtent, chips + 1000);
        expect(_positionOf(tester, 'home').pixels, offset);
        expect(_gaveWay(tester), isTrue);
        expect(built, 0, reason: 'neither the shell nor its pill');
        final window = preset.logicalSize;
        tester.view.physicalSize =
            Size(window.width, window.height - 40) * preset.devicePixelRatio;
        await tester.pumpAndSettle();
        expect(_positionOf(tester, 'home').maxScrollExtent, home + 1040);
        expect(_positionOf(tester, 'home').pixels, offset);
        expect(_gaveWay(tester), isTrue, reason: 'a window 40 dp shorter');
      });

      testWidgets(
        '$name: a list that gets longer at its top, as its rows land, '
        'builds neither the shell nor its pill',
        (tester) async {
          final shell = await _pumpListShell(tester, preset);
          final end = _positionOf(tester, 'home').maxScrollExtent;
          final built = await _chromeBuilds(tester, () async {
            shell.home.value = _listOf('home', length: 4000);
            await tester.pumpAndSettle();
          });
          expect(_positionOf(tester, 'home').maxScrollExtent, end + 1000);
          expect(_gaveWay(tester), isFalse);
          expect(built, 0);
        },
      );

      testWidgets(
        '$name: a root page forgotten at the root puts the pill back, '
        'and one of another tab leaves it',
        (tester) async {
          var shell = await _pumpListShell(tester, preset);
          await _dragDown(tester, 'home');
          shell.forgetHome();
          await tester.pumpAndSettle();
          expect(_positionOf(tester, 'home').pixels, 0, reason: 'forgotten');
          expect(_gaveWay(tester), isFalse);

          shell = await _pumpListShell(tester, preset);
          await _dragDown(tester, 'home');
          shell.router.go('/search');
          await tester.pumpAndSettle();
          final offset = await _dragDown(tester, 'search');
          shell.forgetHome();
          await tester.pumpAndSettle();
          expect(_positionOf(tester, 'search').pixels, offset);
          expect(_gaveWay(tester), isTrue, reason: 'Search is on show');
          shell.router.go('/home');
          await tester.pumpAndSettle();
          expect(_positionOf(tester, 'home').pixels, 0, reason: 'forgotten');
          expect(_gaveWay(tester), isFalse);
        },
      );

      // Its list stands further down, so its measures say nothing to the pill.
      testWidgets(
        '$name: a tab that comes back where it stood has the pill at rest, '
        'and not as the last tab left it',
        (tester) async {
          final shell = await _pumpListShell(tester, preset);
          final offset = await _dragDown(tester, 'home');
          shell.router.go('/search');
          await tester.pumpAndSettle();
          await _dragDown(tester, 'search');
          shell.router.go('/home');
          await tester.pumpAndSettle();
          expect(_positionOf(tester, 'home').pixels, offset);
          expect(_gaveWay(tester), isFalse);
        },
      );

      // A page over the shell, as a title page is, and one pushed on the tab,
      // each left by a Back and by the platform's gesture.
      for (final (path, gesture) in const [
        ('/cover', false),
        ('/cover', true),
        ('/home/sub', false),
        ('/home/sub', true),
      ]) {
        final left = '$path, left by ${gesture ? 'a gesture' : 'a Back'}';

        testWidgets(
          '$name: a root page forgotten under $left, has the pill back',
          (tester) async {
            final shell = await _pumpListShell(tester, preset);
            await _dragDown(tester, 'home');
            unawaited(shell.router.push(path));
            await tester.pumpAndSettle();
            shell.forgetHome();
            await tester.pumpAndSettle();
            await _goBack(tester, gesture: gesture);
            await tester.pumpAndSettle();
            expect(_list('over'), findsNothing);
            expect(_positionOf(tester, 'home').pixels, 0, reason: 'forgotten');
            expect(_gaveWay(tester), isFalse);
          },
          variant: _phoneSystems,
        );

        // The list of the page over it is new as the page comes, and longer at
        // rest and as the page goes, at its top throughout.
        testWidgets(
          '$name: a root page that stands where it stood under $left, has the pill as it was throughout',
          (tester) async {
            final shell = await _pumpListShell(tester, preset);
            final offset = await _dragDown(tester, 'home');
            unawaited(shell.router.push(path));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 16));
            final end = _positionOf(tester, 'over').maxScrollExtent;
            expect(_gaveWay(tester), isTrue, reason: 'as it comes');
            await tester.pumpAndSettle();
            shell.over.value = _listOf('over', length: 4000);
            await tester.pumpAndSettle();
            expect(_positionOf(tester, 'over').maxScrollExtent, end + 1000);
            await _goBack(tester, gesture: gesture);
            shell.over.value = _listOf('over', length: 5000);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 16));
            expect(_positionOf(tester, 'over').maxScrollExtent, end + 2000);
            expect(_positionOf(tester, 'over').pixels, 0);
            expect(_gaveWay(tester), isTrue, reason: 'as it goes');
            await tester.pumpAndSettle();
            expect(_list('over'), findsNothing);
            expect(_positionOf(tester, 'home').pixels, offset);
            expect(_gaveWay(tester), isTrue);
          },
          variant: _phoneSystems,
        );
      }

      testWidgets(
        '$name: a pushed page whose list still glides down as it goes leaves the pill at rest',
        (tester) async {
          final shell = await _pumpListShell(tester, preset);
          unawaited(shell.router.push('/home/sub'));
          await tester.pumpAndSettle();
          await tester.fling(_list('over'), const Offset(0, -200), 3000);
          await tester.pump();
          await _goBack(tester, gesture: false);
          final over = _positionOf(tester, 'over');
          final from = over.pixels;
          await tester.pump(const Duration(milliseconds: 64));
          expect(over.pixels, greaterThan(from + 24), reason: 'it glides');
          await tester.pumpAndSettle();
          expect(_positionOf(tester, 'home').pixels, 0);
          expect(_gaveWay(tester), isFalse);
        },
        variant: _phoneSystems,
      );
    }
  });

  // A page runs under the pill and keeps its room at its own ends alone, so
  // midway down it a stop could rest under the pill. The shell tells the focus
  // engine of that room, so a stop the keys bring into view is clear of it (plan
  // 3I, 3I-3; WCAG 2.2, 2.4.11).
  group('a stop the keys move to', () {
    Rect stop(WidgetTester tester, int i) =>
        tester.getRect(find.byKey(TestStop.boxKey('s$i')));

    testWidgets('upright, is clear of the pill at the bottom', (tester) async {
      const preset = FormFactorPreset.phonePortrait;
      final shell = await _pumpListShell(tester, preset);
      shell.home.value = const _StopsPage();
      await tester.pumpAndSettle();
      expectFocus('s0');
      final clear =
          preset.logicalSize.height - _footprints[NavChrome.bottomPill]!.bottom;
      for (var i = 1; i < 12; i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('s$i');
        expect(stop(tester, i).bottom, lessThanOrEqualTo(clear), reason: 's$i');
      }
    });

    testWidgets('sideways, is clear of the pill at the top', (tester) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
      );
      shell.home.value = const _StopsPage();
      await tester.pumpAndSettle();
      await press(tester, 'DDDDDD');
      await tester.pumpAndSettle();
      expectFocus('s6');
      final room = _footprints[NavChrome.landscapeTopPill]!.top;
      // s5 comes to 30 dp from the window's top, half under the pill's room.
      Scrollable.of(tester.element(find.byKey(TestStop.boxKey('s6')))).position
          .jumpTo(room + 5 * 200 - 30);
      await tester.pumpAndSettle();
      expect(stop(tester, 5).top, 30);
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('s5');
      expect(stop(tester, 5).top, greaterThanOrEqualTo(room));
    });

    testWidgets('on a page over the root, has all of the page', (tester) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phonePortrait,
      );
      shell.over.value = const _StopsPage();
      unawaited(shell.router.push('/home/sub'));
      await tester.pumpAndSettle();
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      expectFocus('s3');
      expect(stop(tester, 3).bottom, 800, reason: 'whole, so nothing scrolled');
    });
  });
  // It shows while the page is at its top, as the headers beside it do, which
  // scroll away with the page, and gives way to a page's own part in its place
  // (plan 3I, decision 25).
  group("the wordmark of a top pill's line", () {
    double shown(WidgetTester tester) => shellWordmarkOf(tester)!.opacity;

    testWidgets(
      'goes once the list is 24 dp from its top, and comes back at the '
      'top alone, and not on the way up as the pill does',
      (tester) async {
        await _pumpListShell(tester, FormFactorPreset.phoneLandscape);
        final list = _positionOf(tester, 'home');
        expect(shown(tester), 1);
        list.jumpTo(23);
        await tester.pumpAndSettle();
        expect(shown(tester), 1, reason: '23 dp');
        list.jumpTo(25);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(shown(tester), inExclusiveRange(0, 1), reason: 'it fades');
        await tester.pumpAndSettle();
        expect(shown(tester), 0, reason: '25 dp');
        list.jumpTo(600);
        await tester.pumpAndSettle();
        expect(_gaveWay(tester), isTrue);
        list.jumpTo(500);
        await tester.pumpAndSettle();
        expect(_gaveWay(tester), isFalse, reason: 'the pill is back');
        expect(shown(tester), 0, reason: 'the page is far down');
        list.jumpTo(10);
        await tester.pumpAndSettle();
        expect(shown(tester), 0, reason: 'nearly at the top');
        list.jumpTo(0);
        await tester.pumpAndSettle();
        expect(shown(tester), 1, reason: 'at the top');
      },
    );

    testWidgets('stays over a page shorter than its view, and comes back as a '
        'new list takes the place of a scrolled one', (tester) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
      );
      await _dragDown(tester, 'home');
      expect(shown(tester), 0);
      shell.home.value = _listOf('second', length: 200);
      await tester.pumpAndSettle();
      expect(shown(tester), 1);
      await tester.drag(_list('second'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(shown(tester), 1, reason: 'it has nowhere to scroll');
    });

    testWidgets('under Reduce Motion goes and comes with no fade', (
      tester,
    ) async {
      await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
        reduceMotion: true,
      );
      final list = _positionOf(tester, 'home');
      list.jumpTo(30);
      await tester.pump();
      await tester.pump();
      expect(shown(tester), 0);
      list.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(shown(tester), 1);
    });

    testWidgets('a tab shows it from its first frame as the tab left it: gone '
        'over a page that comes back far down, there over one at its top', (
      tester,
    ) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
      );
      final offset = await _dragDown(tester, 'home');
      for (var turn = 0; turn < 2; turn++) {
        shell.router.go('/search');
        await tester.pump();
        expect(_shellTab(tester), AppDestination.search);
        expect(shown(tester), 1, reason: "Search's first frame");
        await tester.pumpAndSettle();
        expect(shown(tester), 1);
        shell.router.go('/home');
        await tester.pump();
        for (var frame = 0; frame < 20; frame++) {
          expect(shown(tester), 0, reason: "Home's frame $frame");
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(_positionOf(tester, 'home').pixels, offset);
      }
      // Forgotten meanwhile, Home comes back at its top.
      shell.router.go('/search');
      await tester.pumpAndSettle();
      shell.forgetHome();
      await tester.pumpAndSettle();
      shell.router.go('/home');
      await tester.pumpAndSettle();
      expect(_positionOf(tester, 'home').pixels, 0);
      expect(shown(tester), 1);
    });

    testWidgets("gives way to a page's own part with no frame that has both, "
        'comes back as the part goes, and is there on another tab', (
      tester,
    ) async {
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
      );
      Widget page({required bool part, bool takes = true}) => Column(
        children: [
          if (part)
            TakesPillLineStart(
              takes: takes,
              child: const SizedBox(key: ValueKey('part'), height: 20),
            ),
          Expanded(child: _listOf('home')),
        ],
      );
      shell.home.value = page(part: false);
      await tester.pumpAndSettle();
      expect(shown(tester), 1);

      shell.home.value = page(part: true);
      await tester.pump();
      expect(find.byKey(const ValueKey('part')), findsOneWidget);
      expect(shown(tester), 0, reason: "the part's first frame");
      await tester.pumpAndSettle();
      expect(shown(tester), 0);
      // The page scrolls away and back under it.
      _positionOf(tester, 'home').jumpTo(100);
      await tester.pumpAndSettle();
      _positionOf(tester, 'home').jumpTo(0);
      await tester.pumpAndSettle();
      expect(shown(tester), 0, reason: 'the part is still there');

      shell.home.value = page(part: true, takes: false);
      await tester.pumpAndSettle();
      expect(shown(tester), 1, reason: 'the part stands elsewhere');
      shell.home.value = page(part: true);
      await tester.pumpAndSettle();
      expect(shown(tester), 0);

      shell.router.go('/search');
      await tester.pumpAndSettle();
      expect(shown(tester), 1, reason: 'Search has no part there');
      shell.router.go('/home');
      await tester.pump();
      expect(shown(tester), 0, reason: "Home's first frame has the part");
      await tester.pumpAndSettle();
      expect(shown(tester), 0);

      shell.home.value = page(part: false);
      await tester.pumpAndSettle();
      expect(shown(tester), 1, reason: 'the part has gone');
    });

    testWidgets('is built once over a scroll of 500 dp and back', (
      tester,
    ) async {
      await _pumpListShell(tester, FormFactorPreset.phoneLandscape);
      final list = _positionOf(tester, 'home');
      var built = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is AppShell || element.widget is ShellWordmark) {
          built++;
        }
      };
      try {
        for (var to = 0.0; to <= 500; to += 25) {
          list.jumpTo(to);
          await tester.pump(const Duration(milliseconds: 16));
        }
        for (var to = 500.0; to >= 0; to -= 25) {
          list.jumpTo(to);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      expect(shown(tester), 1);
      expect(built, 0);
    });

    testWidgets('fades with the pill as a page comes over the root and goes, '
        'and is not built at rest there', (tester) async {
      for (final preset in [
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        final app = await pumpGridRouterApp(
          tester,
          FakeGridSource(),
          preset: preset,
        );
        void expectWithPill(String when) => expect(
          shown(tester),
          _chromeOpacity(tester, NfTopPill),
          reason: '${preset.name}: $when',
        );
        expectWithPill('at the root');
        await _openGrid(tester, app);
        await tester.pump(const Duration(milliseconds: 100));
        expect(shown(tester), inExclusiveRange(0, 1), reason: preset.name);
        expectWithPill('half way in');
        await tester.pumpAndSettle();
        expect(shellWordmarkOf(tester), isNull, reason: preset.name);
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(shown(tester), inExclusiveRange(0, 1), reason: preset.name);
        expectWithPill('half way out');
        await tester.pumpAndSettle();
        expect(shown(tester), 1, reason: preset.name);
      }
    });

    testWidgets('is silent, is no stop, and lets a tap through to the page', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final shell = await _pumpListShell(
        tester,
        FormFactorPreset.phoneLandscape,
      );
      var taps = 0;
      shell.home.value = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps++,
        child: const SizedBox.expand(),
      );
      await tester.pumpAndSettle();
      final mark = shellWordmarkOf(tester)!;
      expect(mark.opacity, 1);
      expect(find.semantics.byLabel(RegExp('SkyStream')), findsNothing);
      await tester.tapAt(mark.box.center);
      expect(taps, 1);
      expect(
        find.descendant(
          of: find.byType(ShellWordmark),
          matching: find.byType(Focus),
        ),
        findsNothing,
      );
      semantics.dispose();
    });
  });
}

/// A page of a tab that centres an empty state in the room the chrome leaves,
/// and scrolls it where that is shorter.
class _MadeUpPage extends StatelessWidget {
  const _MadeUpPage();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final insets = ShellInsets.of(context);
      return SingleChildScrollView(
        padding: insets,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - insets.vertical),
          ),
          child: const Center(
            child: NfEmptyState(icon: NfIcons.library, title: 'Made up'),
          ),
        ),
      );
    },
  );
}
