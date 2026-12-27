// A page goes back to its top (page_top.dart): at a tap on iOS's status bar, and
// at a second press of the open tab off a TV. Which page and which lists of it
// go, which stay where they are, and how they go. It is the real shell on a
// router of the test's own, whose pages are lists long enough to scroll; the tap
// comes as the engine sends it, through SystemChannels.statusBar. What it does
// in the app's own pages is in app_shell_chrome_test.dart (the phone's pill) and
// settings_panes_route_test.dart (Settings with two panes).
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouter, StatefulShellBranch, StatefulShellRoute;
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfBottomPill,
        NfInteractive,
        NfTheme,
        NfTvRail,
        showNfDialog,
        showNfSheet;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        focusedStopId,
        pumpNfRouter,
        recordOffsets,
        tabTo;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/page_top.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedPhase, HomeFeedShown, homeFeedProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/home/support/home_screen_fakes.dart' show FixedHomeFeed;
import '../../support/no_debrid.dart';
import '../../support/no_remote.dart';

/// A list of [count] rows of 100 dp, by the name it is found by. [onBuild] hears
/// of each row that is built.
Widget _list(String name, {int count = 60, VoidCallback? onBuild}) =>
    ListView.builder(
      key: PageStorageKey<String>(name),
      itemExtent: 100,
      itemCount: count,
      itemBuilder: (context, index) {
        onBuild?.call();
        return Text('$name $index');
      },
    );

/// The real shell with Home and Search on a router of the test's own, under the
/// app's link for the status bar. Home shows [home]. A page is pushed on it at
/// `/home/sub`, one lies over the shell at `/cover`, as a title page does, and
/// the player's is at its own path.
final class _App {
  _App(this.home);

  final ValueNotifier<Widget> home;

  late final container = ProviderContainer.test(
    overrides: [
      noDebrid,
      noRemote,
      appRouterProvider.overrideWithValue(router),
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
                  child: _follow(home),
                ),
                routes: [
                  GoRoute(
                    path: 'sub',
                    builder: (context, state) =>
                        TabPage(pageKey: state.pageKey, child: _list('sub')),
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
                  child: _list('search'),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/cover', builder: (context, state) => _list('cover')),
      GoRoute(path: kPlayerPath, builder: (context, state) => _list('player')),
    ],
  );

  static Widget _follow(ValueListenable<Widget> page) => ValueListenableBuilder(
    valueListenable: page,
    builder: (context, page, _) => page,
  );

  /// The page on show.
  String get location => '${router.state.uri}';
}

/// Pumps an [_App] whose Home shows [home], or a list of that name.
Future<_App> _pump(
  WidgetTester tester, {
  Widget? home,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  bool reduceMotion = false,
}) async {
  final app = _App(ValueNotifier(home ?? _list('home')));
  addTearDown(() {
    app.router.dispose();
    app.home.dispose();
  });
  await pumpNfRouter(
    tester,
    (context) => app.router,
    preset: preset,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app_) =>
        UncontrolledProviderScope(container: app.container, child: app_),
    around: (navigator) => StatusBarPageTop(child: navigator),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Where the list [name] stands, on show or under another page.
ScrollPosition _position(WidgetTester tester, String name) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(PageStorageKey<String>(name), skipOffstage: false),
        matching: find.byType(Scrollable, skipOffstage: false),
        skipOffstage: false,
      ),
    )
    .position;

double _at(WidgetTester tester, String name) => _position(tester, name).pixels;

/// Puts the list [name] at [to], as a person who scrolled there leaves it.
Future<void> _leaveAt(WidgetTester tester, String name, double to) async {
  _position(tester, name).jumpTo(to);
  await tester.pumpAndSettle();
  expect(_at(tester, name), to);
}

/// Pushes [path] and lets it come.
Future<void> _push(WidgetTester tester, _App app, String path) async {
  unawaited(app.router.push<void>(path));
  await tester.pumpAndSettle();
  expect(app.location, path);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// The tab [name] in whatever holds the tabs.
Finder _tab(String name) => find.byWidgetPredicate(
  (widget) => widget is NfInteractive && widget.stopId == 'nav.$name',
);

Future<void> _tapTab(WidgetTester tester, String name) async {
  await tester.tap(_tab(name));
  await tester.pumpAndSettle();
}

/// Chooses a tab by its name, as the phone's pill does at a press, with nothing
/// of what the pill shows for the press itself.
ValueChanged<String> _pillPress(WidgetTester tester) =>
    tester.widget<NfBottomPill>(find.byType(NfBottomPill)).onSelect;

/// iOS alone sends the tap.
const _ios = TargetPlatformVariant({TargetPlatform.iOS});

void main() {
  group('a tap on the status bar', () {
    testWidgets("takes a tab's first page to its top", (tester) async {
      await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      tester.simulateStatusBarTap();
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), 0);
    }, variant: _ios);

    for (final (what, path, name) in [
      ('pushed on the tab', '/home/sub', 'sub'),
      ('over the shell', '/cover', 'cover'),
    ]) {
      testWidgets('takes a page $what to its top, and the one under it keeps '
          'its place', (tester) async {
        final app = await _pump(tester);
        await _leaveAt(tester, 'home', 700);
        await _push(tester, app, path);
        await _leaveAt(tester, name, 900);
        tester.simulateStatusBarTap();
        await tester.pumpAndSettle();
        expect((_at(tester, name), _at(tester, 'home')), (0, 700));
        await _back(tester);
        expect(app.location, '/home');
        expect(_at(tester, 'home'), 700);
      }, variant: _ios);
    }

    testWidgets('moves nothing behind a dialog', (tester) async {
      await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      unawaited(
        showNfDialog<void>(
          tester.element(find.text('home 8')),
          builder: (context) => const Text('A dialog'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A dialog'), findsOneWidget);
      tester.simulateStatusBarTap();
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), 700);
    }, variant: _ios);

    testWidgets("takes a sheet's own list to its top, and nothing behind the "
        'sheet', (tester) async {
      await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      unawaited(
        showNfSheet<void>(
          tester.element(find.text('home 8')),
          scrollable: false,
          builder: (context) => SizedBox(height: 300, child: _list('sheet')),
        ),
      );
      await tester.pumpAndSettle();
      await _leaveAt(tester, 'sheet', 500);
      tester.simulateStatusBarTap();
      await tester.pumpAndSettle();
      expect((_at(tester, 'sheet'), _at(tester, 'home')), (0, 700));
    }, variant: _ios);

    testWidgets('moves nothing on the player, nor behind it', (tester) async {
      final app = await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      await _push(tester, app, kPlayerPath);
      await _leaveAt(tester, 'player', 500);
      tester.simulateStatusBarTap();
      await tester.pumpAndSettle();
      expect((_at(tester, 'player'), _at(tester, 'home')), (500, 700));
    }, variant: _ios);

    // The tap comes as a message and not as a pointer. The rows leave with their
    // focus on the way, which would hold the page there while focus showed.
    for (final reduceMotion in [false, true]) {
      testWidgets('goes all the way from a row that a keyboard went to'
          '${reduceMotion ? ', with less motion' : ''}', (tester) async {
        await _pump(
          tester,
          preset: FormFactorPreset.tabletPortrait,
          reduceMotion: reduceMotion,
          home: ListView.builder(
            key: const PageStorageKey<String>('home'),
            itemExtent: 100,
            itemCount: 100,
            itemBuilder: (context, index) => TestStop('row $index'),
          ),
        );
        for (var n = 0; n < 60 && focusedStopId() != 'row 40'; n++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pumpAndSettle();
        }
        expect(focusedStopId(), 'row 40');
        expect(_at(tester, 'home'), greaterThan(2000));
        tester.simulateStatusBarTap();
        await tester.pumpAndSettle();
        expect(_at(tester, 'home'), 0);
      }, variant: _ios);
    }

    // The shell has the app's one Scaffold, and that answers the tap too, with
    // the controller of its own route and a glide of a second, where the view has
    // a status bar. No page hangs on that controller today.
    testWidgets("is not for the shell's Scaffold to answer", (tester) async {
      final bar = FakeViewPadding(top: 47 * tester.view.devicePixelRatio);
      tester.view
        ..padding = bar
        ..viewPadding = bar;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await _pump(
        tester,
        home: Builder(
          builder: (context) => ListView(
            key: const PageStorageKey<String>('home'),
            controller: PrimaryScrollController.of(
              context.findAncestorStateOfType<ScaffoldState>()!.context,
            ),
            children: const [SizedBox(height: 6000)],
          ),
        ),
      );
      await _leaveAt(tester, 'home', 700);
      tester.simulateStatusBarTap();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 420));
      expect(_at(tester, 'home'), 0);
    }, variant: _ios);
  });

  group('a press of the open tab', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('${preset.name}: takes its first page to the top', (
        tester,
      ) async {
        final app = await _pump(tester, preset: preset);
        await _leaveAt(tester, 'home', 700);
        await _tapTab(tester, 'home');
        expect((app.location, _at(tester, 'home')), ('/home', 0));
      });
    }

    testWidgets('works by Return on the tab', (tester) async {
      await _pump(
        tester,
        preset: FormFactorPreset.desktop,
        home: Column(
          children: [
            const SizedBox(height: 100),
            const TestStop('page'),
            Expanded(child: _list('home')),
          ],
        ),
      );
      await _leaveAt(tester, 'home', 700);
      await tabTo(tester, 'nav.home');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), 0);
      expect(focusedStopId(), 'nav.home');
    });

    testWidgets('moves nothing on a TV: OK leads into the page', (
      tester,
    ) async {
      await _pump(tester, preset: FormFactorPreset.tv);
      await _leaveAt(tester, 'home', 700);
      final rail = tester.widget<NfTvRail>(find.byType(NfTvRail));
      rail.onSelect('home');
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), 700);
    });

    testWidgets('is a second one: a tab that one comes back to stands where it '
        'was left', (tester) async {
      final app = await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      await _tapTab(tester, 'search');
      expect(app.location, '/search');
      await _tapTab(tester, 'home');
      expect((app.location, _at(tester, 'home')), ('/home', 700));
      await _tapTab(tester, 'home');
      expect(_at(tester, 'home'), 0);
    });

    // The pill is there while a pushed page comes and goes, and it is the one
    // that was built before the push.
    testWidgets(
      'on a pushed page goes back to the first, which stands where it '
      'was left',
      (tester) async {
        final app = await _pump(tester);
        final press = _pillPress(tester);
        await _leaveAt(tester, 'home', 700);
        app.router.go('/home/sub');
        await tester.pumpAndSettle();
        expect(app.location, '/home/sub');
        press('home');
        await tester.pumpAndSettle();
        expect((app.location, _at(tester, 'home')), ('/home', 700));
        press('home');
        await tester.pumpAndSettle();
        expect(_at(tester, 'home'), 0);
      },
    );

    testWidgets(
      'does nothing at the top: no frame, no new location and nothing '
      'told of a scroll',
      (tester) async {
        var told = 0;
        final app = await _pump(
          tester,
          home: NotificationListener<ScrollNotification>(
            onNotification: (_) {
              told++;
              return false;
            },
            child: _list('home'),
          ),
        );
        await tester.pumpAndSettle();
        told = 0;
        var went = 0;
        void go() => went++;
        app.router.routerDelegate.addListener(go);
        addTearDown(() => app.router.routerDelegate.removeListener(go));
        expect(tester.binding.hasScheduledFrame, isFalse);
        _pillPress(tester)('home');
        tester.simulateStatusBarTap();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect((went, told), (0, 0));
      },
    );
  });

  group('the way up', () {
    testWidgets('is a glide of 400 ms', (tester) async {
      await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      _pillPress(tester)('home');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_at(tester, 'home'), inExclusiveRange(0, 700));
      await tester.pump(const Duration(milliseconds: 280));
      expect(_at(tester, 'home'), inExclusiveRange(0, 20));
      await tester.pump(const Duration(milliseconds: 40));
      expect(_at(tester, 'home'), 0);
    });

    testWidgets('ends under a finger', (tester) async {
      await _pump(tester);
      await _leaveAt(tester, 'home', 700);
      _pillPress(tester)('home');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final finger = await tester.startGesture(const Offset(200, 300));
      final held = _at(tester, 'home');
      expect(held, inExclusiveRange(0, 700));
      await tester.pump(const Duration(seconds: 1));
      expect(_at(tester, 'home'), held);
      await finger.up();
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), held);
    });

    testWidgets('is one step with less motion', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _leaveAt(tester, 'home', 700);
      final offsets = recordOffsets(_position(tester, 'home'));
      _pillPress(tester)('home');
      await tester.pumpAndSettle();
      expect(offsets, [0]);
    });

    testWidgets('from far down a long list builds a few dozen rows', (
      tester,
    ) async {
      var built = 0;
      await _pump(
        tester,
        home: _list('home', count: 5000, onBuild: () => built++),
      );
      await _leaveAt(tester, 'home', 400000);
      built = 0;
      _pillPress(tester)('home');
      final view = _position(tester, 'home').viewportDimension;
      expect(_at(tester, 'home'), inInclusiveRange(view, 2 * view));
      await tester.pumpAndSettle();
      expect(_at(tester, 'home'), 0);
      expect(find.text('home 0'), findsOneWidget);
      expect(built, inExclusiveRange(0, 60));
    });
  });

  group('the lists that go', () {
    testWidgets('are both of two side by side, and not a row of cards', (
      tester,
    ) async {
      await _pump(
        tester,
        home: Column(
          children: [
            SizedBox(
              height: 100,
              child: ListView(
                key: const PageStorageKey<String>('cards'),
                scrollDirection: Axis.horizontal,
                children: const [SizedBox(width: 3000)],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  for (final side in ['left', 'right'])
                    Expanded(child: _list(side)),
                ],
              ),
            ),
          ],
        ),
      );
      await _leaveAt(tester, 'cards', 300);
      await _leaveAt(tester, 'left', 700);
      await _leaveAt(tester, 'right', 500);
      _pillPress(tester)('home');
      await tester.pumpAndSettle();
      expect((_at(tester, 'left'), _at(tester, 'right')), (0, 0));
      expect(_at(tester, 'cards'), 300);
    });

    // A page may lay a dialog over a part of itself, which takes no touch then.
    testWidgets('are those that show and take a touch', (tester) async {
      await _pump(
        tester,
        home: Stack(
          children: [
            Offstage(child: _list('unseen')),
            IgnorePointer(child: _list('covered')),
            IgnorePointer(ignoring: false, child: _list('home')),
          ],
        ),
      );
      await _leaveAt(tester, 'unseen', 500);
      await _leaveAt(tester, 'covered', 600);
      await _leaveAt(tester, 'home', 700);
      _pillPress(tester)('home');
      await tester.pumpAndSettle();
      expect((_at(tester, 'unseen'), _at(tester, 'covered')), (500, 600));
      expect(_at(tester, 'home'), 0);
    });
  });
}
