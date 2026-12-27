import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/focus_group.dart' show BandReveal;
import 'package:sky_test/sky_test.dart';

// 20 cards of 150 + 16 in a 960 dp row with a 48 dp start gutter: card i leads at 48 + 166 i.
Widget _row() => FocusGroup(
  id: 'row',
  kind: FocusGroupKind.row,
  reveal: const RevealPolicy.focusLine(0.30),
  child: ListView.separated(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsetsDirectional.only(start: 48, end: 48),
    itemCount: 20,
    separatorBuilder: (_, _) => const SizedBox(width: 16),
    itemBuilder: (_, i) => TestStop(
      'c$i',
      order: i,
      autofocus: i == 0,
      size: const Size(150, 220),
    ),
  ),
);

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

void main() {
  testWidgets('TV: a single press glides over 240 ms to the 30 % line', (
    tester,
  ) async {
    await pumpNf(tester, _row(), preset: FormFactorPreset.tv);
    await press(tester, 'R', between: const Duration(milliseconds: 400));
    expect(_position(tester).pixels, 0, reason: 'card 1 sits before the line');
    await tester.sendKeyEvent(
      LogicalKeyboardKey.arrowRight,
      platform: 'android',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_position(tester).pixels, inExclusiveRange(0, 92));
    await tester.pump(const Duration(milliseconds: 130));
    expect(_position(tester).pixels, 92); // 48 + 166·2 − 0.30·960
  });
  testWidgets(
    'a held key jumps on every repeat and never leaves an animation running',
    (tester) async {
      await pumpNf(tester, _row(), preset: FormFactorPreset.tv);
      await hold(tester, 'R', repeats: 5);
      await tester.pump();
      expectFocus('c6');
      expect(_position(tester).pixels, 756); // 166·6 − 240
      expect(_position(tester).activity, isA<IdleScrollActivity>());
      expect(
        FocusEngine.of(tester.element(find.byType(ListView)))
            .debugLastPress
            .jumped,
        isTrue,
      );
    },
  );
  testWidgets('Reduce Motion jumps', (tester) async {
    await pumpNf(
      tester,
      _row(),
      preset: FormFactorPreset.tv,
      reduceMotion: true,
    );
    await press(tester, 'RR', between: const Duration(milliseconds: 400));
    await tester.sendKeyEvent(
      LogicalKeyboardKey.arrowRight,
      platform: 'android',
    ); // 400 ms after the last: not a repeat
    await tester.pump();
    expect(
      _position(tester).pixels,
      258,
      reason: 'no glide: the offset is final on the first frame (1D Ruling 38)',
    );
  });
  testWidgets(
    'right-to-left focus line: the same offset, measured from the right',
    (tester) async {
      await pumpNf(
        tester,
        _row(),
        preset: FormFactorPreset.tv,
        textDirection: TextDirection.rtl,
        reduceMotion: true,
      );
      await press(tester, 'LL');
      expect(_position(tester).pixels, 92);
      expect(
        tester.getTopRight(find.byKey(TestStop.boxKey('c2'))).dx,
        960 - 288,
      );
    },
  );
  testWidgets('phone, tablet and desktop keyboards centre the card instead', (
    tester,
  ) async {
    await pumpNf(
      tester,
      _row(),
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    await press(tester, 'RRRR');
    expect(
      _position(tester).pixels,
      48 + 166 * 4 + 75 - 720,
    ); // the desktop viewport is 1440 wide
  });
  testWidgets(
    'a browse page pins the band at 48 dp, except bands marked pageStart',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.list,
          reveal: const RevealPolicy.browseKeyline(48),
          child: ListView(
            controller: controller,
            scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
            children: [
              const FocusGroup(
                id: 'hero',
                kind: FocusGroupKind.band,
                order: 0,
                bandReveal: RevealPolicy.pageStart(),
                child: TestStop(
                  'hero',
                  order: 0,
                  autofocus: true,
                  size: Size(400, 300),
                ),
              ),
              for (var b = 1; b < 8; b++)
                FocusGroup(
                  id: 'band$b',
                  kind: FocusGroupKind.row,
                  order: b,
                  child: TestStop('s$b', order: 0, size: const Size(150, 260)),
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'DD');
      expect(controller.offset, 300 + 260 - 48);
      await press(tester, 'UU');
      expect(controller.offset, 0);
    },
  );
  testWidgets('a list scrolls only when the row is clipped, then centres it', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpNf(
      tester,
      FocusGroup(
        id: 'list',
        kind: FocusGroupKind.list,
        reveal: const RevealPolicy.centreIfClipped(),
        child: ListView(
          controller: controller,
          scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
          children: [
            for (var i = 0; i < 40; i++)
              TestStop(
                'row$i',
                order: i,
                autofocus: i == 0,
                size: const Size(400, 60),
              ),
          ],
        ),
      ),
      preset: FormFactorPreset.tv,
      reduceMotion: true,
    );
    await press(tester, 'DDD'); // row 3 is fully visible
    expect(controller.offset, 0);
    await press(tester, 'DDDDDD'); // row 9 (540–600) is the first clipped one: centred in the 540 dp viewport
    expect(controller.offset, 9 * 60 + 30 - 270);
  });
  testWidgets('a route with no stops keeps Flutter\'s own reveal', (
    tester,
  ) async {
    // 1D Ruling 30
    Future<double> offsetAfterNineDowns({required bool plainFlutter}) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Widget list = ListView(
        controller: controller,
        children: [
          for (var i = 0; i < 20; i++)
            SizedBox(
              height: 60,
              child: TextButton(
                autofocus: i == 0,
                onPressed: () {},
                child: Text('b$i'),
              ),
            ),
        ],
      );
      if (plainFlutter) {
        list = FocusTraversalGroup(
          policy: ReadingOrderTraversalPolicy(),
          child: list,
        );
      }
      await pumpNf(tester, list, preset: FormFactorPreset.tv);
      await press(tester, 'DDDDDDDDD');
      return controller.offset;
    }

    final flutter = await offsetAfterNineDowns(plainFlutter: true);
    expect(
      flutter,
      greaterThan(0),
      reason: 'the ninth Down reaches a clipped button',
    );
    expect(await offsetAfterNineDowns(plainFlutter: false), flutter);
  });

  // The tests below pin what the brief states in prose and the eight above
  // leave open: a reveal in each of nested scrollables, entry and Tab, the
  // off-TV keyline and page start, the route bound, the band of a long child,
  // a pinned header, the engine's own duration and a TV learnt late, and
  // ScrollReveal.reveal itself.

  group('the engine\'s reveal', () {
    testWidgets(
      'a request to enter a stop reveals it in its row and its row in the page, one scroll each',
      (tester) async {
        await pumpNf(
          tester,
          _page(),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        final context = tester.element(find.byKey(TestStop.boxKey('r0-c0')));
        final engine = FocusEngine.of(context);
        expect(
          engine.focusStop(FocusMemory.routeKeyOf(context), 'r3-c5'),
          isTrue,
        );
        await tester.pump();
        expectFocus('r3-c5');
        expect(
          _pixels(tester, 'r3-c5'),
          48 + 166 * 5 - 288,
          reason: 'the card on its row\'s 30 % line',
        );
        expect(
          _pixels(tester, 'r3-c5', levels: 1),
          3 * 260 - 48,
          reason: 'the row on the page\'s keyline',
        );
        expect(
          engine.debugLastPress,
          const FocusPressStats(visited: 0, reveals: 2, jumped: true),
        );
        // Down enters row 4 on its first card, which needs no scroll in its
        // row: only the page moves.
        await press(tester, 'D');
        expectFocus('r4-c0');
        expect(_pixels(tester, 'r4-c0', levels: 1), 4 * 260 - 48);
        expect(engine.debugLastPress.reveals, 1);
        await press(tester, 'R');
        expectFocus('r4-c1');
        expect(
          engine.debugLastPress,
          const FocusPressStats(visited: 0, reveals: 0, jumped: false),
          reason: 'nothing scrolls when nothing has to, so nothing jumps',
        );
      },
    );

    testWidgets(
      'Tab reveals by the same rules: a single Tab glides, one that comes quickly jumps',
      (tester) async {
        await pumpNf(tester, _row(), preset: FormFactorPreset.tv);
        final engine = FocusEngine.of(tester.element(find.byType(ListView)));
        Future<void> tab(Duration then) async {
          await tester.sendKeyEvent(
            LogicalKeyboardKey.tab,
            platform: 'android',
          );
          await tester.pump();
          await tester.pump(then);
        }

        await tab(const Duration(milliseconds: 400)); // c1, before the line
        await tab(const Duration(milliseconds: 400)); // c2, onto the line
        expectFocus('c2');
        expect(_position(tester).pixels, 92);
        expect(
          engine.debugLastPress,
          const FocusPressStats(visited: 0, reveals: 1, jumped: false),
        );
        await tab(const Duration(milliseconds: 50)); // c3 glides
        await tab(Duration.zero); // c4, 50 ms later, jumps
        expectFocus('c4');
        expect(_position(tester).pixels, 48 + 166 * 4 - 288);
        expect(_position(tester).activity, isA<IdleScrollActivity>());
        expect(engine.debugLastPress.jumped, isTrue);
      },
    );

    testWidgets(
      'a Tab off the end of the route, which Flutter hands to the scope around it, is one press',
      (tester) async {
        await pumpNf(
          tester,
          const Column(
            children: [
              TestStop('a', autofocus: true, size: Size(100, 40)),
              TestStop('b', size: Size(100, 40)),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final engine = FocusEngine.of(tester.element(find.byType(Column)));
        for (final expected in ['b', 'a']) {
          await tester.sendKeyEvent(
            LogicalKeyboardKey.tab,
            platform: 'android',
          );
          await tester.pump();
          expectFocus(expected);
          expect(engine.isRepeating, isFalse, reason: expected);
          await tester.pump(const Duration(milliseconds: 400));
        }
      },
    );

    testWidgets('Tab to a node in no stop reveals it as Flutter does', (
      tester,
    ) async {
      // 1D Ruling 30
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        ListView(
          controller: controller,
          children: [
            const TestStop('top', autofocus: true, size: Size(400, 100)),
            for (var i = 1; i < 10; i++)
              SizedBox(
                height: 100,
                child: TextButton(onPressed: () {}, child: Text('b$i')),
              ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'android');
        await tester.pump();
      }
      // b6 (600 to 700) is kept in view at the view's end, where the engine
      // would have centred it.
      expect(controller.offset, 700 - 540);
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.shiftLeft,
        platform: 'android',
      );
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'android');
        await tester.pump();
      }
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.shiftLeft,
        platform: 'android',
      );
      // Back up, b1 (100 to 200) is kept in view at the view's start.
      expect(controller.offset, 100);
    });

    testWidgets(
      'off a TV a browse keyline, a page start, a place near it and a list with no reveal of its own centre only what is clipped',
      (tester) async {
        for (final policy in const <RevealPolicy?>[
          RevealPolicy.browseKeyline(48),
          RevealPolicy.pageStart(),
          RevealPolicy.nearPageStart(27),
          null,
        ]) {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          await pumpNf(
            tester,
            FocusGroup(
              id: 'list',
              kind: FocusGroupKind.list,
              reveal: policy,
              child: ListView(
                controller: controller,
                scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
                children: [
                  for (var i = 0; i < 30; i++)
                    TestStop(
                      'row$i',
                      order: i,
                      autofocus: i == 0,
                      size: const Size(400, 100),
                    ),
                ],
              ),
            ),
            preset: FormFactorPreset.desktop,
            reduceMotion: true,
          );
          await press(tester, 'D'); // row 1 is in view
          expect(controller.offset, 0, reason: '$policy');
          // Row 9 (900 to 1000) is the first clipped one in the 900 dp view.
          await press(tester, 'DDDDDDDD');
          expect(controller.offset, 950 - 450, reason: '$policy');
          await press(tester, 'U'); // row 8 is in view: it is not centred
          expect(controller.offset, 950 - 450, reason: '$policy');
        }
      },
    );

    testWidgets(
      'off a TV a centre policy centres a row even when it is in view',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'list',
            kind: FocusGroupKind.list,
            reveal: const RevealPolicy.centre(),
            child: ListView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              children: [
                for (var i = 0; i < 30; i++)
                  TestStop(
                    'row$i',
                    order: i,
                    autofocus: i == 0,
                    size: const Size(400, 100),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
          reduceMotion: true,
        );
        // Row 5 (500 to 600) is all in view in the 900 dp view.
        await press(tester, 'DDDDD');
        expect(controller.offset, 550 - 450);
      },
    );

    testWidgets(
      'Tab onto a node inside a stop reveals the stop by the engine\'s rules',
      (tester) async {
        // 1D Ruling 30: a node inside a stop is revealed as the stop.
        final outer = FocusNode(skipTraversal: true);
        addTearDown(outer.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'row',
            kind: FocusGroupKind.row,
            reveal: const RevealPolicy.focusLine(0.30),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.only(start: 48, end: 48),
              itemCount: 20,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (_, i) => i == 2
                  // Tab passes over the stop's own node, onto a plain
                  // focusable inside it.
                  ? FocusStop(
                      id: 'c2',
                      focusNode: outer,
                      order: 2,
                      child: Focus(
                        focusNode: outer,
                        child: const Focus(
                          child: SizedBox(width: 150, height: 220),
                        ),
                      ),
                    )
                  : TestStop(
                      'c$i',
                      order: i,
                      autofocus: i == 0,
                      size: const Size(150, 220),
                    ),
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        for (var i = 0; i < 2; i++) {
          await tester.sendKeyEvent(
            LogicalKeyboardKey.tab,
            platform: 'android',
          );
          await tester.pump();
        }
        expectFocus('c2');
        expect(
          FocusStop.idOf(FocusManager.instance.primaryFocus),
          isNull,
          reason: 'the focus is on a node inside the stop, not on its own',
        );
        expect(_position(tester).pixels, 92, reason: 'on the 30 % line');
      },
    );

    testWidgets(
      'a browse page of groups around slivers pins the band at 48 dp, except bands marked pageStart',
      (tester) async {
        // The review's probe PS: the page's groups wrap slivers, the normal
        // case for a page (1D Ruling 34).
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            reveal: const RevealPolicy.browseKeyline(48),
            child: CustomScrollView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              slivers: [
                const FocusGroup(
                  id: 'hero',
                  kind: FocusGroupKind.band,
                  order: 0,
                  bandReveal: RevealPolicy.pageStart(),
                  child: SliverToBoxAdapter(
                    child: TestStop(
                      'hero',
                      order: 0,
                      autofocus: true,
                      size: Size(400, 300),
                    ),
                  ),
                ),
                for (var b = 1; b < 8; b++)
                  FocusGroup(
                    id: 'band$b',
                    kind: FocusGroupKind.row,
                    order: b,
                    child: SliverToBoxAdapter(
                      child: TestStop(
                        's$b',
                        order: 0,
                        size: const Size(150, 260),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'DD');
        expectFocus('s2');
        expect(controller.offset, 300 + 260 - 48);
        await press(tester, 'UU');
        expectFocus('hero');
        expect(controller.offset, 0);
      },
    );

    testWidgets('a band\'s own reveal is that of the outermost group in it', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Widget band(int b) => FocusGroup(
        id: 'band$b',
        kind: FocusGroupKind.row,
        order: b,
        child: TestStop(
          's$b',
          order: 0,
          autofocus: b == 0,
          size: const Size(150, 260),
        ),
      );
      await pumpNf(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.list,
          reveal: const RevealPolicy.browseKeyline(48),
          child: ListView(
            controller: controller,
            scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
            children: [
              band(0),
              band(1),
              // Row 1 of the page (520 to 780) scrolls back to the start,
              // though its cards sit in a group of their own inside it.
              const FocusGroup(
                id: 'row1',
                kind: FocusGroupKind.band,
                order: 2,
                bandReveal: RevealPolicy.pageStart(),
                child: FocusGroup(
                  id: 'cards',
                  kind: FocusGroupKind.row,
                  child: Row(
                    children: [
                      TestStop('c0', order: 0, size: Size(150, 260)),
                      TestStop('c1', order: 1, size: Size(150, 260)),
                    ],
                  ),
                ),
              ),
              for (var b = 3; b < 8; b++) band(b),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'D');
      expect(controller.offset, 260 - 48);
      await press(tester, 'D');
      expectFocus('c0');
      expect(controller.offset, 0);
      await press(tester, 'D');
      expectFocus('s3');
      expect(controller.offset, 780 - 48);
    });

    testWidgets(
      'a band as long as the view is revealed whole: a page of a page view',
      (tester) async {
        final controller = PageController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'pages',
            kind: FocusGroupKind.list,
            child: PageView(
              controller: controller,
              allowImplicitScrolling: true,
              scrollDirection: Axis.vertical,
              children: [
                for (var i = 0; i < 4; i++)
                  Align(
                    alignment: Alignment.topLeft,
                    child: TestStop(
                      'p$i',
                      order: i,
                      autofocus: i == 0,
                      size: const Size(400, 100),
                    ),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('p1');
        expect(
          controller.offset,
          540,
          reason: 'the page is centred, not the stop at its top',
        );
      },
    );

    testWidgets(
      'a stop in a route hidden behind an opaque one is entered without a reveal',
      (tester) async {
        await pumpNf(
          tester,
          Navigator(
            pages: [
              MaterialPage<void>(
                key: const ValueKey('below'),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < 20; i++)
                        TestStop('a$i', size: const Size(400, 100)),
                    ],
                  ),
                ),
              ),
              const MaterialPage<void>(
                key: ValueKey('top'),
                child: TestStop('b', autofocus: true, size: Size(100, 40)),
              ),
            ],
            onDidRemovePage: (_) {},
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        final engine = FocusEngine.of(
          tester.element(find.byKey(TestStop.boxKey('b'))),
        );
        // Its scroll view was built, so its stops are known, but never laid
        // out: there is nothing to measure a reveal by.
        expect(engine.focusStop(const ValueKey('below'), 'a8'), isTrue);
        await tester.pump();
        expectFocus('a8');
        expect(engine.debugLastPress.reveals, 0);
      },
    );

    testWidgets('a scrollable outside the stop\'s route is left alone', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        ListView(
          controller: controller,
          children: [
            SizedBox(
              height: 900,
              child: Navigator(
                pages: const [
                  MaterialPage<void>(
                    key: ValueKey('nested'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TestStop('a', autofocus: true, size: Size(100, 100)),
                        SizedBox(height: 600),
                        TestStop('b', size: Size(100, 100)),
                      ],
                    ),
                  ),
                ],
                onDidRemovePage: (_) {},
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'D');
      expectFocus('b');
      expect(
        controller.offset,
        0,
        reason: 'the list holds the navigator, not b\'s route',
      );
    });

    testWidgets(
      'the band is the outermost box that fits the view: a long child reveals the row in it',
      (tester) async {
        for (final (name, scrollView)
            in <(String, Widget Function(ScrollController, Widget))>[
              (
                'a scroll view of one child',
                (controller, child) =>
                    SingleChildScrollView(controller: controller, child: child),
              ),
              (
                'a list child longer than the view',
                (controller, child) =>
                    ListView(controller: controller, children: [child]),
              ),
            ]) {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          await pumpNf(
            tester,
            FocusGroup(
              id: 'list',
              kind: FocusGroupKind.list,
              child: scrollView(
                controller,
                Column(
                  children: [
                    for (var i = 0; i < 20; i++)
                      TestStop(
                        'row$i',
                        order: i,
                        autofocus: i == 0,
                        size: const Size(400, 100),
                      ),
                  ],
                ),
              ),
            ),
            preset: FormFactorPreset.tv,
            reduceMotion: true,
          );
          await press(tester, 'D'); // row 1 is in view
          expect(controller.offset, 0, reason: name);
          // Row 5 (500 to 600) is the first clipped one: the row is centred,
          // not the column.
          await press(tester, 'DDDD');
          expect(controller.offset, 550 - 270, reason: name);
        }
      },
    );

    testWidgets(
      'a stop in a pinned header is always in view: nothing scrolls for it',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            reveal: const RevealPolicy.browseKeyline(48),
            child: CustomScrollView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              slivers: [
                const SliverAppBar(
                  pinned: true,
                  toolbarHeight: 60,
                  title: TestStop('search', size: Size(200, 40)),
                ),
                SliverList.list(
                  children: [
                    for (var i = 0; i < 20; i++)
                      TestStop(
                        'row$i',
                        order: i,
                        autofocus: i == 0,
                        size: const Size(400, 100),
                      ),
                  ],
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'DDD');
        expect(
          controller.offset,
          300 - 48,
          reason: 'row 3 on the keyline below the header',
        );
        final context = tester.element(find.byKey(TestStop.boxKey('row3')));
        expect(
          FocusEngine.of(context)
              .focusStop(FocusMemory.routeKeyOf(context), 'search'),
          isTrue,
        );
        await tester.pump();
        expectFocus('search');
        expect(controller.offset, 300 - 48);
      },
    );

    testWidgets(
      'a pinned header before a scroll view\'s center, which grows the other way, is in view too',
      (tester) async {
        // Every policy, and not only a centring one, must hear of such a
        // header. Flutter 3.47 gave it an infinite offset at its trailing edge
        // alone; since 3.50 (#191329) it gives none, and the engine asks the
        // header's sliver whichever way it grows.
        for (final reveal in const <RevealPolicy?>[
          null,
          RevealPolicy.browseKeyline(48),
          RevealPolicy.focusLine(0.30),
        ]) {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          await pumpNf(
            tester,
            FocusGroup(
              id: 'page',
              kind: FocusGroupKind.list,
              reveal: reveal,
              child: CustomScrollView(
                controller: controller,
                center: const ValueKey('list'),
                anchor: 0.5,
                scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
                slivers: [
                  const SliverAppBar(
                    pinned: true,
                    toolbarHeight: 60,
                    title: TestStop('search', size: Size(200, 40)),
                  ),
                  SliverList.list(
                    key: const ValueKey('list'),
                    children: [
                      for (var i = 0; i < 20; i++)
                        TestStop(
                          'row$i',
                          autofocus: i == 0,
                          size: const Size(400, 100),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.tv,
            reduceMotion: true,
          );
          controller.jumpTo(200);
          await tester.pump();
          final context = tester.element(find.byKey(TestStop.boxKey('row0')));
          expect(
            FocusEngine.of(context)
                .focusStop(FocusMemory.routeKeyOf(context), 'search'),
            isTrue,
            reason: '$reveal',
          );
          await tester.pump();
          expectFocus('search');
          expect(controller.offset, 200, reason: '$reveal');
        }
      },
    );

    testWidgets(
      'the engine glides for its own reveal duration, jumps when it is zero, and learns a TV late',
      (tester) async {
        applyPreset(tester, FormFactorPreset.tv);
        final engine = ValueNotifier<(bool, Duration)>((
          false,
          const Duration(milliseconds: 120),
        ));
        addTearDown(engine.dispose);
        await tester.pumpWidget(
          MaterialApp(
            shortcuts: nfAppShortcuts(),
            home: _row(),
            builder: (_, navigator) => ValueListenableBuilder<(bool, Duration)>(
              valueListenable: engine,
              builder: (_, value, _) => InputModalityScope(
                television: value.$1,
                child: FocusEngine(revealDuration: value.$2, child: navigator!),
              ),
            ),
          ),
        );
        await tester.pump();
        Future<void> right() async {
          await tester.sendKeyEvent(
            LogicalKeyboardKey.arrowRight,
            platform: 'android',
          );
          await tester.pump();
        }

        await press(tester, 'RR', between: const Duration(milliseconds: 400));
        // c3 (546 to 696) is centred in the 960 dp row, not being on a TV,
        // over the engine's 120 ms.
        await right();
        await tester.pump(const Duration(milliseconds: 60));
        expect(_position(tester).pixels, inExclusiveRange(0, 141));
        await tester.pump(const Duration(milliseconds: 60));
        expect(_position(tester).pixels, 546 + 75 - 480);
        engine.value = (true, const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        // c4 goes onto the 30 % line, now on a TV, over 400 ms.
        await right();
        await tester.pump(const Duration(milliseconds: 240));
        expect(_position(tester).pixels, inExclusiveRange(141, 424));
        await tester.pump(const Duration(milliseconds: 160));
        expect(_position(tester).pixels, 48 + 166 * 4 - 288);
        // No time to glide: c5 is jumped to.
        engine.value = (true, Duration.zero);
        await tester.pump(const Duration(milliseconds: 400));
        await right();
        expect(_position(tester).pixels, 48 + 166 * 5 - 288);
        expect(
          FocusEngine.of(tester.element(find.byType(ListView)))
              .debugLastPress
              .jumped,
          isTrue,
        );
      },
    );
  });

  group('ScrollReveal.reveal', () {
    Future<ScrollController> list(WidgetTester tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpNf(
        tester,
        ListView(
          controller: controller,
          scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
          children: [
            for (var i = 0; i < 20; i++)
              SizedBox(key: ValueKey(i), height: 100),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      return controller;
    }

    testWidgets('places its target by the policy, clamped to the extents', (
      tester,
    ) async {
      final controller = await list(tester);
      Future<double> reveal(int row, RevealPolicy policy) async {
        ScrollReveal.reveal(
          tester.element(find.byKey(ValueKey(row), skipOffstage: false)),
          policy,
          animate: false,
        );
        await tester.pump();
        return controller.offset;
      }

      // Row 6 is at 600 to 700, in a view 540 dp tall.
      expect(await reveal(6, const RevealPolicy.focusLine(0.5)), 600 - 270);
      expect(await reveal(6, const RevealPolicy.browseKeyline(48)), 600 - 48);
      expect(await reveal(6, const RevealPolicy.centre()), 650 - 270);
      expect(
        await reveal(5, const RevealPolicy.centreIfClipped()),
        650 - 270,
        reason: 'row 5 is in view',
      );
      expect(
        await reveal(1, const RevealPolicy.centreIfClipped()),
        0,
        reason: 'row 1 is clipped: centred, then clamped to the start',
      );
      expect(
        await reveal(19, const RevealPolicy.browseKeyline(48)),
        2000 - 540,
        reason: 'clamped to the end',
      );
      expect(await reveal(19, const RevealPolicy.pageStart()), 0);
    });

    // Row 6 is at 600 to 700, in a view 540 dp tall: it is whole between 27 dp
    // insets from 187, its end at 513, to 573, its start at 27.
    testWidgets(
      'near the page start, a target is whole between the insets at the least offset, and stays where it is while it is whole',
      (tester) async {
        final controller = await list(tester);
        Future<double> reveal(
          int row, {
          required double from,
          bool stays = true,
        }) async {
          controller.jumpTo(from);
          await tester.pump();
          ScrollReveal.reveal(
            tester.element(find.byKey(ValueKey(row), skipOffstage: false)),
            RevealPolicy.nearPageStart(27, stays: stays),
            animate: false,
          );
          await tester.pump();
          return controller.offset;
        }

        for (final (from, to) in <(double, double)>[
          (0, 187),
          (186, 187),
          (187, 187),
          (400, 400),
          (573, 573),
          // Past it the row's place is the one it has from above, not the
          // nearest: 573 would hide what is before it.
          (574, 187),
          (1400, 187),
        ]) {
          expect(await reveal(6, from: from), to, reason: 'from $from');
          // One that doesn't stay has the one place from everywhere.
          expect(
            await reveal(6, from: from, stays: false),
            187,
            reason: 'from $from, and it does not stay',
          );
        }
        // Row 1 would end at 513 at −313: the page has no place before its
        // start, and at its start the row is whole.
        expect(await reveal(1, from: 1400), 0);
        expect(await reveal(0, from: 0), 0);
        expect(
          await reveal(19, from: 0),
          2000 - 540,
          reason: 'clamped to the end',
        );
      },
    );

    testWidgets(
      'near the page start, a target too long for the room between the insets has its start at the first',
      (tester) async {
        for (final (length, to) in <(double, double)>[
          (486, 273), // It fits exactly: 300 − 27, and 786 − 513.
          (487, 273),
          (540, 273),
        ]) {
          final controller = ScrollController();
          addTearDown(controller.dispose);
          const target = ValueKey('target');
          await pumpNf(
            tester,
            ListView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              children: [
                const SizedBox(height: 300),
                SizedBox(key: target, height: length),
                const SizedBox(height: 1000),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          for (final from in <double>[0, 1000]) {
            controller.jumpTo(from);
            await tester.pump();
            ScrollReveal.reveal(
              tester.element(find.byKey(target, skipOffstage: false)),
              const RevealPolicy.nearPageStart(27),
              animate: false,
            );
            await tester.pump();
            expect(controller.offset, to, reason: '$length dp, from $from');
          }
        }
      },
    );

    // Flutter 3.50 reveals a pinned sliver at the least scroll that keeps it
    // pinned, where 3.47 gave an infinite offset (#191329): from that offset
    // a policy would place the header's content, and the page would scroll for
    // a target that is in view.
    testWidgets(
      'leaves a target in a pinned header where it is, by every policy that places it',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        const header = ValueKey('header');
        await pumpNf(
          tester,
          CustomScrollView(
            controller: controller,
            scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
            slivers: [
              const SliverAppBar(
                pinned: true,
                toolbarHeight: 60,
                title: SizedBox(key: header, width: 200, height: 40),
              ),
              SliverList.list(
                children: [
                  for (var i = 0; i < 20; i++) const SizedBox(height: 100),
                ],
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        for (final policy in const <RevealPolicy>[
          RevealPolicy.focusLine(0.5),
          RevealPolicy.browseKeyline(48),
          RevealPolicy.centre(),
          RevealPolicy.centreIfClipped(),
          RevealPolicy.nearPageStart(27),
        ]) {
          controller.jumpTo(300);
          await tester.pump();
          ScrollReveal.reveal(
            tester.element(find.byKey(header)),
            policy,
            animate: false,
          );
          await tester.pump();
          expect(controller.offset, 300, reason: '$policy');
        }
        ScrollReveal.reveal(
          tester.element(find.byKey(header)),
          const RevealPolicy.pageStart(),
          animate: false,
        );
        await tester.pump();
        expect(controller.offset, 0, reason: 'a page start places nothing');
      },
    );

    testWidgets('glides over the duration along the curve it is given', (
      tester,
    ) async {
      final controller = await list(tester);
      ScrollReveal.reveal(
        tester.element(find.byKey(const ValueKey(10), skipOffstage: false)),
        const RevealPolicy.browseKeyline(0),
        animate: true,
        duration: const Duration(milliseconds: 400),
        curve: Curves.linear,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.offset, 500, reason: 'half way at half time');
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.offset, 1000);
      ScrollReveal.reveal(
        tester.element(find.byKey(const ValueKey(2), skipOffstage: false)),
        const RevealPolicy.browseKeyline(0),
        animate: true,
        duration: Duration.zero,
      );
      expect(controller.offset, 200, reason: 'no time to glide: a jump');
    });

    testWidgets('does nothing for a target that is not laid out', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      const hidden = ValueKey('hidden');
      await pumpNf(
        tester,
        ListView(
          controller: controller,
          children: [
            for (var i = 0; i < 5; i++) const SizedBox(height: 100),
            // An entry kept under an opaque one is built but not laid out.
            SizedBox(
              height: 300,
              child: Overlay(
                initialEntries: [
                  OverlayEntry(
                    maintainState: true,
                    builder: (_) => const SizedBox(key: hidden, height: 50),
                  ),
                  OverlayEntry(opaque: true, builder: (_) => const SizedBox()),
                ],
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      ScrollReveal.reveal(
        tester.element(find.byKey(hidden, skipOffstage: false)),
        const RevealPolicy.centre(),
        animate: false,
      );
      expect(controller.offset, 0);
    });
  });

  // Plan 3C, Ruling 3C-49: a band policy declared for the stops below it, as
  // the cards of a TV grid's first row declare a page start.
  group('a BandReveal', () {
    testWidgets(
      "inside the outermost group, it wins over that group's bandReveal",
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpNf(
          tester,
          _declaredPage(
            controller,
            declare: (id, stop) => id == 'r0'
                ? BandReveal(
                    policy: const RevealPolicy.pageStart(),
                    child: stop,
                  )
                : stop,
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        // r0 leads at 300: the group would put it 48 dp down, at 252.
        await press(tester, 'D');
        expectFocus('r0');
        expect(controller.offset, 0, reason: 'r0 declares a page start');
        await press(tester, 'D');
        expectFocus('r1');
        expect(controller.offset, 560 - 48, reason: "r1 has the group's");
        await press(tester, 'U');
        expectFocus('r0');
        expect(controller.offset, 0, reason: 'back on r0');
      },
    );

    testWidgets(
      'above that group, or with no group between the scrollable and the stop, it counts for nothing',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        // Round the whole group, inside the scroll view.
        await pumpNf(
          tester,
          _declaredPage(
            controller,
            declareGroup: (group) => BandReveal(
              policy: const RevealPolicy.pageStart(),
              child: group,
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('r0');
        expect(controller.offset, 300 - 48, reason: 'above the group');
        // Round a stop that no group holds: the page's own reveal places it.
        await pumpNf(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            reveal: const RevealPolicy.browseKeyline(48),
            child: ListView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              children: const [
                TestStop('top', autofocus: true, size: Size(400, 300)),
                BandReveal(
                  policy: RevealPolicy.pageStart(),
                  child: TestStop('lone', size: Size(150, 260)),
                ),
                SizedBox(height: 1000),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('lone');
        expect(controller.offset, 300 - 48, reason: 'no group holds it');
      },
    );

    testWidgets('a stop without one reveals as before', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      // r1 and r2 declare nothing, beside an r0 that does; and a page where
      // no stop declares anything places every row as the group says.
      for (final declared in [true, false]) {
        await pumpNf(
          tester,
          _declaredPage(
            controller,
            declare: (id, stop) => declared && id == 'r0'
                ? BandReveal(
                    policy: const RevealPolicy.pageStart(),
                    child: stop,
                  )
                : stop,
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expect(
          controller.offset,
          declared ? 0 : 300 - 48,
          reason: 'r0, declared: $declared',
        );
        await press(tester, 'D');
        expectFocus('r1');
        expect(controller.offset, 560 - 48, reason: 'r1, declared: $declared');
        await press(tester, 'D');
        expectFocus('r2');
        expect(controller.offset, 820 - 48, reason: 'r2, declared: $declared');
      }
    });
  });

  // Plan 3C, Ruling 3C-51: a band policy acts only in the scrollable nearest
  // above its own group, a declaration's being the group that holds it. On
  // _nestedPage the outer page centres a band: its item of 400 dp at 300 goes
  // to 230 (300 + 200 − 270), and the group's 48 dp keyline would put it at
  // 252.
  group('a band policy, in a scrollable round its own', () {
    testWidgets(
      "a declaration is ignored in a scrollable that isn't the one nearest above its group",
      (tester) async {
        final outer = ScrollController();
        final inner = ScrollController();
        addTearDown(outer.dispose);
        addTearDown(inner.dispose);
        // A content group between the two, as a tab's page has in a pager.
        await pumpNf(
          tester,
          _nestedPage(outer, inner, contentGroup: true, declared: 'r0'),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('r0');
        expect(
          [inner.offset, outer.offset],
          [0, 230],
          reason: 'the page start is the inner scroll view alone',
        );
      },
    );

    testWidgets("a group's bandReveal is ignored in an outer scrollable", (
      tester,
    ) async {
      final outer = ScrollController();
      final inner = ScrollController();
      addTearDown(outer.dispose);
      addTearDown(inner.dispose);
      // No group between the two: the group is the outermost one for both.
      await pumpNf(
        tester,
        _nestedPage(outer, inner, contentGroup: false),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await press(tester, 'D');
      expectFocus('r0');
      expect(
        [inner.offset, outer.offset],
        [0, 230],
        reason: "the keyline is the inner scroll view's alone",
      );
      await press(tester, 'D');
      expectFocus('r1');
      expect(outer.offset, 230, reason: 'r1');
    });

    testWidgets('inside its own scrollable, each acts as before', (
      tester,
    ) async {
      final outer = ScrollController();
      final inner = ScrollController();
      addTearDown(outer.dispose);
      addTearDown(inner.dispose);
      for (final contentGroup in [true, false]) {
        final why = 'content group: $contentGroup';
        // r1 declares a page start: 0 where the keyline gives 212.
        await pumpNf(
          tester,
          _nestedPage(outer, inner, contentGroup: contentGroup, declared: 'r1'),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('r0');
        expect(inner.offset, 0, reason: '$why, r0');
        await press(tester, 'D');
        expectFocus('r1');
        expect(inner.offset, 0, reason: '$why, r1');
        // r2 has the group's keyline: 520 − 48, held at the inner end, 380.
        await press(tester, 'D');
        expectFocus('r2');
        expect(inner.offset, 380, reason: '$why, r2');
        // Undeclared, r1 has the group's keyline, 212, where centring a
        // clipped band would give 190.
        await pumpNf(
          tester,
          _nestedPage(outer, inner, contentGroup: contentGroup),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'DD');
        expectFocus('r1');
        expect(inner.offset, 260 - 48, reason: '$why, r1 undeclared');
      }
    });

    // Ruling 3C-67 (the parked 3C-54, n2; the 3C-6 re-review's probes HOME
    // and H): Home's planned shape puts a scrollable between a band's group
    // and the stop, a horizontal rail in a page-start row group. The
    // scrollable nearest above the group is the page, and the one nearest
    // above the stop is the rail. Read at the stop, the page start would act
    // in the rail alone, and the page would take its own 48 dp keyline,
    // 300 − 48 = 252, in place of 0.
    testWidgets(
      "a group's bandReveal acts in the scrollable nearest above the group, with a rail between the group and the stop",
      (tester) async {
        final page = ScrollController();
        final rail = ScrollController();
        addTearDown(page.dispose);
        addTearDown(rail.dispose);
        await pumpNf(
          tester,
          _homePage(page, rail),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('rail1.c0');
        expect([page.offset, rail.offset], [0, 0], reason: 'row 1');
        // Along the rail: the rail's focus line moves it, the page stays.
        await press(tester, 'RRRR');
        expectFocus('rail1.c4');
        expect([page.offset, rail.offset], [0, 312], reason: 'along row 1');
        // Row 2 takes the page's keyline, 300 + 260 − 48, and back on row 1
        // the page start brings the page back to its top.
        await press(tester, 'D');
        expect(focusedStopId(), startsWith('rail2.'));
        expect(page.offset, 512, reason: 'row 2');
        await press(tester, 'U');
        expectFocus('rail1.c4');
        expect([page.offset, rail.offset], [0, 312], reason: 'back on row 1');
      },
    );

    testWidgets(
      'a declaration on a rail card acts in the scrollable nearest above the group that holds it, not in the rail',
      (tester) async {
        final page = ScrollController();
        final rail = ScrollController();
        addTearDown(page.dispose);
        addTearDown(rail.dispose);
        // Card 5 declares a page start, in the rail's group, inside the rail.
        await pumpNf(
          tester,
          _railPage(page, rail, declared: 'c5'),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await press(tester, 'D');
        expectFocus('c0');
        expect(page.offset, 252, reason: "c0: the page's keyline");
        await press(tester, 'RRRRR');
        expectFocus('c5');
        expect([page.offset, rail.offset], [0, 462], reason: 'c5, declared');
        await press(tester, 'R');
        expectFocus('c6');
        expect(page.offset, 252, reason: 'c6');
      },
    );
  });

  // Plan 3S, decision 13: the first row of a TV page scrolls it by the least
  // that shows the row whole inside the safe area, 27 dp in from both edges,
  // so the hero stays in view. On _homePage row 1 is at 300 to 560 of a view
  // 540 dp tall, so its place is 560 − 513 = 47, and it is whole up to 273;
  // row 2's place is 512, on the 48 dp keyline, and row 3's 772.
  group('a first row near the page start', () {
    late ScrollController page;
    late ScrollController rail;

    Future<void> pumpPage(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      page = ScrollController();
      rail = ScrollController();
      addTearDown(page.dispose);
      addTearDown(rail.dispose);
      await pumpNf(
        tester,
        _homePage(page, rail, firstRow: const RevealPolicy.nearPageStart(27)),
        preset: FormFactorPreset.tv,
        reduceMotion: reduceMotion,
      );
    }

    FocusPressStats lastPress(WidgetTester tester) =>
        FocusEngine.of(tester.element(find.byType(ListView).first))
            .debugLastPress;

    testWidgets(
      'has one place, from the hero and from row 2, and the page stays there along the row',
      (tester) async {
        const glide = Duration(milliseconds: 400);
        await pumpPage(tester);
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowDown,
          platform: 'android',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(page.offset, inExclusiveRange(0, 47), reason: 'it glides');
        await tester.pump(const Duration(milliseconds: 180));
        expectFocus('rail1.c0');
        expect(page.offset, 47, reason: 'from the hero');
        expect(
          lastPress(tester),
          const FocusPressStats(visited: 0, reveals: 1, jumped: false),
        );
        await press(tester, 'R', between: glide);
        expectFocus('rail1.c1');
        expect(
          lastPress(tester).reveals,
          0,
          reason: 'card 1 is before the focus line, and the row is whole',
        );
        await press(tester, 'RRR', between: glide);
        expectFocus('rail1.c4');
        expect([page.offset, rail.offset], [47, 312], reason: 'along the row');
        await press(tester, 'D', between: glide);
        expect(page.offset, 512, reason: 'row 2, on the keyline');
        await press(tester, 'U', between: glide);
        expectFocus('rail1.c4');
        expect(page.offset, 47, reason: 'from row 2');
        await press(tester, 'U', between: glide);
        expectFocus('hero');
        expect(page.offset, 0, reason: 'the hero');
      },
    );

    testWidgets('moves nothing while it is whole', (tester) async {
      await pumpPage(tester, reduceMotion: true);
      await press(tester, 'D', between: const Duration(milliseconds: 400));
      expect(page.offset, 47);
      // As a wheel or a finger leaves the page: the row is at 100 to 360.
      page.jumpTo(200);
      await tester.pump();
      await press(tester, 'R', between: const Duration(milliseconds: 400));
      expectFocus('rail1.c1');
      expect(page.offset, 200);
      expect(lastPress(tester).reveals, 0);
    });

    testWidgets('jumps under Reduce Motion', (tester) async {
      await pumpPage(tester, reduceMotion: true);
      await tester.sendKeyEvent(
        LogicalKeyboardKey.arrowDown,
        platform: 'android',
      );
      await tester.pump();
      expect(page.offset, 47, reason: 'on the first frame');
    });

    testWidgets(
      'a held key jumps to every place, and leaves no glide running',
      (tester) async {
        await pumpPage(tester);
        await hold(tester, 'D', repeats: 2);
        expectFocus('rail3.c0');
        expect(page.offset, 820 - 48);
        expect(page.position.activity, isA<IdleScrollActivity>());
        await hold(tester, 'U', repeats: 1);
        expectFocus('rail1.c0');
        expect(page.offset, 47);
        expect(page.position.activity, isA<IdleScrollActivity>());
        expect(lastPress(tester).jumped, isTrue);
        await hold(tester, 'R', repeats: 4);
        expectFocus('rail1.c5');
        expect([page.offset, rail.offset], [47, 750 - 288]);
      },
    );

    // The key that comes next, while the page still glides to the place of
    // the one before. The glide to row 2 passes 273, where row 1 is no longer
    // whole, after about 47 ms.
    for (final (name, keys, stop, place)
        in <(String, List<_Press>, String, double)>[
          (
            'Up from row 2, its glide begun, while row 1 is still whole',
            [_down(400), _down(30), _up(0)],
            'rail1.c0',
            47,
          ),
          (
            'Up from row 2 before the first frame of its glide',
            [_down(400), _down(null), _up(0)],
            'rail1.c0',
            47,
          ),
          (
            'Right along row 1 on the way from the hero',
            [_down(30), _right(0)],
            'rail1.c1',
            47,
          ),
          (
            'Right along row 1 on the way back from row 2, while it is whole',
            [_down(400), _down(400), _up(60), _right(0)],
            'rail1.c1',
            47,
          ),
          (
            'Up to the hero on the way to row 1',
            [_down(30), _up(0)],
            'hero',
            0,
          ),
          (
            'Up to the hero before the first frame of the glide to row 1',
            [_down(null), _up(0)],
            'hero',
            0,
          ),
          (
            'Down to row 2 on the way to row 1',
            [_down(30), _down(0)],
            'rail2.c0',
            512,
          ),
          (
            'Up to row 2 before the first frame of the glide to row 3',
            [_down(400), _down(400), _down(null), _up(0)],
            'rail2.c0',
            512,
          ),
        ]) {
      testWidgets('the next key while the page still moves: $name', (
        tester,
      ) async {
        await pumpPage(tester);
        for (final (key, then) in keys) {
          await tester.sendKeyEvent(key, platform: 'android');
          if (then == null) continue;
          await tester.pump();
          await tester.pump(Duration(milliseconds: then));
        }
        expectFocus(stop);
        expect(page.offset, place, reason: 'a run of keys jumps');
        await tester.pump(const Duration(milliseconds: 240));
        await tester.pump(const Duration(milliseconds: 240));
        expect(page.offset, place, reason: 'no earlier glide went on');
        expect(page.position.activity, isA<IdleScrollActivity>());
      });
    }

    testWidgets(
      'a key that is no part of a run glides on from where the page is',
      (tester) async {
        await pumpPage(tester);
        await press(tester, 'D', between: const Duration(milliseconds: 400));
        await press(tester, 'D', between: const Duration(milliseconds: 160));
        final from = page.offset;
        expect(from, inExclusiveRange(47, 512), reason: 'still on its way');
        await tester.sendKeyEvent(
          LogicalKeyboardKey.arrowUp,
          platform: 'android',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(page.offset, inExclusiveRange(47, from));
        await tester.pump(const Duration(milliseconds: 180));
        expect(page.offset, 47);
        await tester.pump(const Duration(milliseconds: 240));
        expect(page.offset, 47);
        expect(page.position.activity, isA<IdleScrollActivity>());
      },
    );
  });

  // Plan 3I, 3I-3: off a TV a page runs under the navigation pill, and a card
  // brought into view by the page's own edges could rest under it, covered
  // (WCAG 2.2, 2.4.11). On _pillPage band n is at 200 n to 200 n + 200, past
  // the room at the page's start, in a phone's view of 844 dp.
  group('under a pill', () {
    late ScrollController page;

    Future<void> pumpPage(
      WidgetTester tester,
      Widget Function(Widget list) around, {
      double start = 0,
      double end = 0,
      bool reverse = false,
      RevealPolicy reveal = const RevealPolicy.centreIfClipped(),
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) async {
      page = ScrollController();
      addTearDown(page.dispose);
      await pumpNf(
        tester,
        around(
          _pillPage(
            page,
            start: start,
            end: end,
            reverse: reverse,
            reveal: reveal,
          ),
        ),
        preset: preset,
        reduceMotion: true,
      );
    }

    double topOf(WidgetTester tester, String id) =>
        tester.getTopLeft(find.byKey(TestStop.boxKey(id))).dy;

    testWidgets(
      'a band under it at the bottom moves to the middle of the part that shows',
      (tester) async {
        await pumpPage(
          tester,
          (list) => RevealInsets(bottom: 84, child: list),
          end: 84,
        );
        await press(tester, 'DD');
        expectFocus('b2');
        expect(page.offset, 0, reason: 'b2 ends at 600, clear of the pill');
        await press(tester, 'D');
        expectFocus('b3');
        // At 600 to 800, and the pill's room starts at 760.
        expect(page.offset, 320);
        expect(topOf(tester, 'b3'), 280, reason: '100 above 760 / 2');
        await press(tester, 'D');
        expect(page.offset, 320, reason: 'b4 ends at 680');
        await press(tester, 'DDDDDDD');
        expectFocus('b11');
        expect(page.offset, page.position.maxScrollExtent);
        expect(topOf(tester, 'b11'), 560, reason: 'it rests on the pill');
      },
    );

    testWidgets('without one, the page moves only for what its edges cut', (
      tester,
    ) async {
      await pumpPage(tester, (list) => list, end: 84);
      await press(tester, 'DDD');
      expectFocus('b3');
      expect(page.offset, 0);
      await press(tester, 'D');
      expect(page.offset, 478, reason: 'b4 is cut, and goes to 844 / 2');
    });

    testWidgets('a band under it at the top does so too', (tester) async {
      await pumpPage(
        tester,
        (list) => RevealInsets(top: 80, child: list),
        start: 80,
      );
      await press(tester, 'DDDDDD');
      expectFocus('b6');
      // b5 at 1080 is 40 dp in from the view's top, and the pill ends at 80.
      page.jumpTo(1040);
      await tester.pump();
      await press(tester, 'U');
      expectFocus('b5');
      expect(page.offset, 718);
      expect(topOf(tester, 'b5'), 362, reason: '100 above (80 + 844) / 2');
      await press(tester, 'UUUUU');
      expectFocus('b0');
      expect(page.offset, 0);
    });

    testWidgets('a reversed page starts at its bottom', (tester) async {
      await pumpPage(
        tester,
        (list) => RevealInsets(bottom: 84, child: list),
        start: 84,
        reverse: true,
      );
      await press(tester, 'UUUUUU');
      expectFocus('b6');
      // b5 at 1084 is 44 dp up from the view's bottom, under the pill.
      page.jumpTo(1040);
      await tester.pump();
      await press(tester, 'D');
      expectFocus('b5');
      expect(page.offset, 720);
      expect(topOf(tester, 'b5'), 280, reason: '100 above 760 / 2');
    });

    testWidgets('only what it covers of the list counts', (tester) async {
      // The list ends at 744, above the pill's room.
      await pumpPage(
        tester,
        (list) => RevealInsets(
          bottom: 84,
          child: Column(
            children: [
              Expanded(child: list),
              const SizedBox(height: 100),
            ],
          ),
        ),
      );
      await press(tester, 'DDD');
      expectFocus('b3');
      expect(page.offset, 328, reason: 'cut at 744, and goes to 744 / 2');
      // The list begins at 100, below a pill of 80 at the top.
      await pumpPage(
        tester,
        (list) => RevealInsets(
          top: 80,
          child: Column(
            children: [
              const SizedBox(height: 100),
              Expanded(child: list),
            ],
          ),
        ),
      );
      await press(tester, 'DDDDDD');
      page.jumpTo(1000);
      await tester.pump();
      await press(tester, 'U');
      expectFocus('b5');
      expect(page.offset, 1000, reason: 'b5 is whole, 100 dp down');
    });

    // A section of 800 dp in a view of 844 that shows 760 of it: kept whole
    // and centred, its first row would rest above the view and its last under
    // the pill.
    testWidgets('a section longer than what shows goes row by row', (
      tester,
    ) async {
      page = ScrollController();
      addTearDown(page.dispose);
      await pumpNf(
        tester,
        RevealInsets(
          bottom: 84,
          child: FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            reveal: const RevealPolicy.centreIfClipped(),
            child: ListView(
              controller: page,
              padding: const EdgeInsets.only(bottom: 84),
              scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
              children: [
                const TestStop(
                  'top',
                  order: 0,
                  autofocus: true,
                  size: Size(300, 100),
                ),
                Column(
                  children: [
                    for (var i = 0; i < 10; i++)
                      TestStop('r$i', order: 1 + i, size: const Size(300, 80)),
                  ],
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.phonePortrait,
        reduceMotion: true,
      );
      await press(tester, 'DDDDDDDD');
      expectFocus('r7');
      expect(page.offset, 0, reason: 'r7 ends at 740, clear of the pill');
      await press(tester, 'D');
      expectFocus('r8');
      expect(page.offset, 400, reason: 'r8 is at 740 to 820, to 760 / 2');
      await press(tester, 'D');
      expectFocus('r9');
      expect(page.offset, 400);
      expect(topOf(tester, 'r9'), 420);
    });

    testWidgets('the nearest one counts', (tester) async {
      await pumpPage(
        tester,
        (list) => RevealInsets(bottom: 84, child: RevealInsets(child: list)),
      );
      await press(tester, 'DDD');
      expectFocus('b3');
      expect(page.offset, 0, reason: 'a page that nothing covers');
    });

    testWidgets('a list that is all under it goes by its own edges', (
      tester,
    ) async {
      await pumpPage(tester, (list) => RevealInsets(bottom: 844, child: list));
      await press(tester, 'DDD');
      expect(page.offset, 0);
      await press(tester, 'D');
      expect(page.offset, 478);
    });

    testWidgets('a row and a TV page keep their own places', (tester) async {
      await pumpNf(
        tester,
        RevealInsets(top: 80, bottom: 84, child: _row()),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      await press(tester, 'RRRR');
      expect(_position(tester).pixels, 48 + 166 * 4 + 75 - 720);
      await pumpPage(
        tester,
        (list) => RevealInsets(top: 80, bottom: 84, child: list),
        reveal: const RevealPolicy.browseKeyline(48),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DDD');
      expect(page.offset, 600 - 48);
    });

    testWidgets("ScrollReveal.reveal keeps clear of it as the engine's does", (
      tester,
    ) async {
      await pumpPage(tester, (list) => RevealInsets(bottom: 84, child: list));
      void reveal(String id, RevealPolicy policy) => ScrollReveal.reveal(
        tester.element(find.byKey(TestStop.boxKey(id))),
        policy,
        animate: false,
      );
      reveal('b2', const RevealPolicy.centreIfClipped());
      expect(page.offset, 0);
      reveal('b3', const RevealPolicy.centreIfClipped());
      expect(page.offset, 320);
      reveal('b4', const RevealPolicy.centre());
      expect(page.offset, 520);
    });
  });

  // Plan 4A's finding: only a mouse wheel takes the focused row out of view.
  testWidgets('a move in a row that its list keeps alive out of view, and that '
      'has another place since, throws nothing and scrolls nothing', (
    tester,
  ) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    var rows = [for (var i = 0; i < 40; i++) i];
    late StateSetter update;
    await pumpNf(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            child: ListView.builder(
              controller: page,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
              addSemanticIndexes: false,
              // Rows of a known height: else the list lays every row out
              // again, the kept one too, which has a place then.
              itemExtent: 100,
              itemCount: rows.length,
              findChildIndexCallback: (key) {
                final at = rows.indexOf((key as ValueKey<int>).value);
                return at < 0 ? null : at;
              },
              itemBuilder: (context, index) {
                final row = rows[index];
                return KeepAlive(
                  key: ValueKey<int>(row),
                  keepAlive: row == 0,
                  child: FocusGroup(
                    id: 'row$row',
                    kind: FocusGroupKind.row,
                    order: row,
                    child: Row(
                      children: [
                        TestStop(
                          '$row.a',
                          order: 0,
                          autofocus: row == 0,
                          size: const Size(200, 100),
                        ),
                        TestStop(
                          '$row.b',
                          order: 1,
                          size: const Size(200, 100),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    expectFocus('0.a');
    page.jumpTo(3000);
    await tester.pump();
    update(() => rows = [99, ...rows]);
    await tester.pump();
    await press(tester, 'R');
    expect(tester.takeException(), isNull);
    expectFocus('0.b');
    expect(page.offset, 3000);
  });
}

/// A key, and how long to wait after it, a frame first; null for no frame at
/// all before the next one.
typedef _Press = (LogicalKeyboardKey, int?);

_Press _down(int? then) => (LogicalKeyboardKey.arrowDown, then);

_Press _up(int? then) => (LogicalKeyboardKey.arrowUp, then);

_Press _right(int? then) => (LogicalKeyboardKey.arrowRight, then);

/// A page of twelve bands of 200 dp, `b0` to `b11`, each a stop, in a list
/// that keeps [start] and [end] dp of room at its two ends, as a page that
/// runs under a pill does. [reverse] has it start at its bottom.
Widget _pillPage(
  ScrollController page, {
  required double start,
  required double end,
  required bool reverse,
  required RevealPolicy reveal,
}) => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  reveal: reveal,
  child: ListView(
    controller: page,
    reverse: reverse,
    padding: reverse
        ? EdgeInsets.only(bottom: start, top: end)
        : EdgeInsets.only(top: start, bottom: end),
    scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
    children: [
      for (var i = 0; i < 12; i++)
        TestStop(
          'b$i',
          // From the view's top down, as the keys go.
          order: reverse ? 11 - i : i,
          autofocus: i == 0,
          size: const Size(300, 200),
        ),
    ],
  ),
);

/// A TV page in a group `page` whose band policy is the 48 dp keyline, as
/// Home's is: a stop `hero` of 300 dp, then rails of twelve 150 × 260 dp
/// cards, `rail1`, `rail2` and `rail3`, each a row group that keeps its focus
/// line at 30 %, round a horizontal scroll view; `rail1` [rail] in a band
/// group `row1` that declares [firstRow], a page start as Home's first row
/// does; then 1,000 dp of room.
Widget _homePage(
  ScrollController page,
  ScrollController rail, {
  RevealPolicy firstRow = const RevealPolicy.pageStart(),
}) {
  Widget railOf(String id, int order, {ScrollController? controller}) =>
      FocusGroup(
        id: id,
        kind: FocusGroupKind.row,
        order: order,
        reveal: const RevealPolicy.focusLine(0.30),
        child: SizedBox(
          height: 260,
          child: ListView(
            controller: controller,
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 12; i++)
                TestStop('$id.c$i', order: i, size: const Size(150, 260)),
            ],
          ),
        ),
      );
  return FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    reveal: const RevealPolicy.browseKeyline(48),
    child: ListView(
      controller: page,
      scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
      children: [
        const TestStop('hero', order: 0, autofocus: true, size: Size(400, 300)),
        FocusGroup(
          id: 'row1',
          kind: FocusGroupKind.band,
          order: 1,
          bandReveal: firstRow,
          child: railOf('rail1', 0, controller: rail),
        ),
        railOf('rail2', 2),
        railOf('rail3', 3),
        const SizedBox(height: 1000),
      ],
    ),
  );
}

/// A TV page in a group `page` whose band policy is the 48 dp keyline: a stop
/// `top` of 300 dp, then a rail of twenty 150 × 260 dp cards `c0` to `c19`
/// in a row group `rail` that keeps its focus line at 30 %, round a
/// horizontal scroll view [rail], then 1,000 dp of room. The card [declared]
/// declares a page start.
Widget _railPage(
  ScrollController page,
  ScrollController rail, {
  required String declared,
}) => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  reveal: const RevealPolicy.browseKeyline(48),
  child: ListView(
    controller: page,
    scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
    children: [
      const TestStop('top', order: 0, autofocus: true, size: Size(400, 300)),
      FocusGroup(
        id: 'rail',
        kind: FocusGroupKind.row,
        order: 1,
        reveal: const RevealPolicy.focusLine(0.30),
        child: SizedBox(
          height: 260,
          child: ListView(
            controller: rail,
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 20; i++)
                if ('c$i' == declared)
                  BandReveal(
                    policy: const RevealPolicy.pageStart(),
                    child: TestStop(
                      'c$i',
                      order: i,
                      size: const Size(150, 260),
                    ),
                  )
                else
                  TestStop('c$i', order: i, size: const Size(150, 260)),
            ],
          ),
        ),
      ),
      const SizedBox(height: 1000),
    ],
  ),
);

/// A TV page in a group `page` that centres a band: a stop `top` of 300 dp,
/// then a scroll view of its own, 400 dp high, holding rows `r0` to `r2` of
/// 260 dp in one group `rows`, whose band policy is the 48 dp keyline, then
/// 1,000 dp of room. With [contentGroup] a group `content` holds the inner
/// scroll view, as a tab holds its page in a pager; the row [declared], when
/// given, declares a page start.
Widget _nestedPage(
  ScrollController outer,
  ScrollController inner, {
  required bool contentGroup,
  String? declared,
}) {
  Widget innerView = SizedBox(
    height: 400,
    child: ListView(
      controller: inner,
      children: [
        FocusGroup(
          id: 'rows',
          kind: FocusGroupKind.list,
          order: 1,
          bandReveal: const RevealPolicy.browseKeyline(48),
          child: Column(
            children: [
              for (var r = 0; r < 3; r++)
                if ('r$r' == declared)
                  BandReveal(
                    policy: const RevealPolicy.pageStart(),
                    child: TestStop(
                      'r$r',
                      order: r,
                      size: const Size(150, 260),
                    ),
                  )
                else
                  TestStop('r$r', order: r, size: const Size(150, 260)),
            ],
          ),
        ),
      ],
    ),
  );
  if (contentGroup) {
    innerView = FocusGroup(
      id: 'content',
      kind: FocusGroupKind.list,
      order: 1,
      child: innerView,
    );
  }
  return FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    reveal: const RevealPolicy.centre(),
    child: ListView(
      controller: outer,
      scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
      children: [
        const TestStop('top', order: 0, autofocus: true, size: Size(400, 300)),
        innerView,
        const SizedBox(height: 1000),
      ],
    ),
  );
}

/// A TV page in a group `page` that centres a band: a stop `top` of 300 dp,
/// then rows `r0` to `r2` of 260 dp in one group `rows`, whose band policy is
/// the 48 dp keyline, then 1,000 dp of room. [declare] may wrap each row's
/// stop, and [declareGroup] the group `rows`, inside the scroll view.
Widget _declaredPage(
  ScrollController controller, {
  Widget Function(String id, Widget stop)? declare,
  Widget Function(Widget group)? declareGroup,
}) {
  Widget group = FocusGroup(
    id: 'rows',
    kind: FocusGroupKind.list,
    order: 1,
    bandReveal: const RevealPolicy.browseKeyline(48),
    child: Column(
      children: [
        for (var r = 0; r < 3; r++)
          (declare ?? (_, stop) => stop)(
            'r$r',
            TestStop('r$r', order: r, size: const Size(150, 260)),
          ),
      ],
    ),
  );
  group = declareGroup?.call(group) ?? group;
  return FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    reveal: const RevealPolicy.centre(),
    child: ListView(
      controller: controller,
      scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
      children: [
        const TestStop('top', order: 0, autofocus: true, size: Size(400, 300)),
        group,
        const SizedBox(height: 1000),
      ],
    ),
  );
}

/// A browse page of six rows of 260 dp, each a row of cards as [_row] is.
Widget _page() => FocusGroup(
  id: 'page',
  kind: FocusGroupKind.list,
  reveal: const RevealPolicy.browseKeyline(48),
  child: ListView(
    scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
    children: [
      for (var r = 0; r < 6; r++)
        FocusGroup(
          id: 'row$r',
          kind: FocusGroupKind.row,
          order: r,
          reveal: const RevealPolicy.focusLine(0.30),
          child: SizedBox(
            height: 260,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.only(start: 48, end: 48),
              itemCount: 20,
              separatorBuilder: (_, _) => const SizedBox(width: 16),
              itemBuilder: (_, i) => TestStop(
                'r$r-c$i',
                order: i,
                autofocus: r == 0 && i == 0,
                size: const Size(150, 220),
              ),
            ),
          ),
        ),
    ],
  ),
);

/// Where the scrollable [levels] up from the stop [id] is scrolled to: 0 is
/// the nearest one around it.
double _pixels(WidgetTester tester, String id, {int levels = 0}) {
  var scrollable = Scrollable.of(
    tester.element(find.byKey(TestStop.boxKey(id))),
  );
  for (var i = 0; i < levels; i++) {
    scrollable = Scrollable.of(scrollable.context);
  }
  return scrollable.position.pixels;
}
