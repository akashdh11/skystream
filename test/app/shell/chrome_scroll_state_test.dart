// How the shell reads the page's scroll: the phone pill shrinks and the
// landscape pill hides after 24 dp of travel down, and both come back after as
// much up or at the top of the page. Which scrollables count, how the travel
// adds up, and when listeners hear of it.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/shell/chrome_scroll_state.dart';

/// A place in a tree to say a notification came from: a scroll notification
/// needs the context of the widget that fired it.
Future<BuildContext> _context(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  return tester.element(find.byType(SizedBox));
}

/// A scroll of the page that ended at [to] after moving by [by], as its list
/// reports it, and that can scroll as far as [end]. [axis] is the direction the
/// list scrolls in.
ScrollUpdateNotification _moved(
  BuildContext context,
  double to,
  double by, {
  double end = 900,
  AxisDirection axis = AxisDirection.down,
}) => ScrollUpdateNotification(
  metrics: FixedScrollMetrics(
    minScrollExtent: 0,
    maxScrollExtent: end,
    pixels: to,
    viewportDimension: 844,
    axisDirection: axis,
    devicePixelRatio: 3,
  ),
  context: context,
  scrollDelta: by,
);

/// Has [state] hear a page that stood at the first of [places] and went to each
/// of the others in turn, and returns whether the pill was shrunk at each of
/// those.
List<bool> _along(
  ChromeScrollState state,
  BuildContext context,
  List<double> places, {
  double end = 900,
}) => [
  for (var i = 1; i < places.length; i++)
    () {
      final by = places[i] - places[i - 1];
      state.handle(_moved(context, places[i], by, end: end));
      expect(state.hidden, state.shrunk, reason: 'both, at ${places[i]}');
      return state.shrunk;
    }(),
];

/// A page that is a list inside [state]'s listener, with [inner] in it ahead of
/// fifty rows.
Future<void> _pumpPage(
  WidgetTester tester,
  ChromeScrollState state,
  ScrollController page,
  Widget inner, {
  Axis axis = Axis.vertical,
}) => tester.pumpWidget(
  MaterialApp(
    home: NotificationListener<ScrollNotification>(
      onNotification: state.handle,
      child: ListView(
        controller: page,
        scrollDirection: axis,
        children: [
          inner,
          for (var i = 0; i < 50; i++)
            axis == Axis.vertical
                ? const SizedBox(height: 60)
                : const SizedBox(width: 60),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets(
    '24 dp down shrinks; as much up or the top restores; nested scrollables '
    'are ignored',
    (tester) async {
      final state = ChromeScrollState(),
          page = ScrollController(),
          rail = ScrollController();
      addTearDown(() {
        state.dispose();
        page.dispose();
        rail.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationListener<ScrollNotification>(
            onNotification: state.handle,
            child: ListView(
              controller: page,
              children: [
                SizedBox(
                  height: 100,
                  child: ListView(
                    controller: rail,
                    scrollDirection: Axis.horizontal,
                    children: const [SizedBox(width: 2000)],
                  ),
                ),
                for (var i = 0; i < 50; i++) const SizedBox(height: 60),
              ],
            ),
          ),
        ),
      );
      rail.jumpTo(300);
      await tester.pump();
      expect(state.shrunk, isFalse);
      page.jumpTo(20);
      await tester.pump();
      expect(state.shrunk, isFalse);
      page.jumpTo(30);
      await tester.pump();
      expect((state.shrunk, state.hidden), (true, true));
      page.jumpTo(7);
      await tester.pump();
      expect((state.shrunk, state.hidden), (true, true), reason: '23 dp up');
      page.jumpTo(6);
      await tester.pump();
      expect((state.shrunk, state.hidden), (false, false));
      page.jumpTo(200);
      await tester.pump();
      expect((state.shrunk, state.hidden), (true, true));
      page.jumpTo(0);
      await tester.pump();
      expect((state.shrunk, state.hidden), (false, false));
    },
  );

  testWidgets('a vertical scrollable inside the page is ignored: it is not '
      'the page\'s own', (tester) async {
    final state = ChromeScrollState(),
        page = ScrollController(),
        inner = ScrollController();
    addTearDown(() {
      state.dispose();
      page.dispose();
      inner.dispose();
    });
    await _pumpPage(
      tester,
      state,
      page,
      SizedBox(
        height: 100,
        child: ListView(
          controller: inner,
          children: const [SizedBox(height: 2000)],
        ),
      ),
    );
    inner.jumpTo(300);
    await tester.pump();
    expect((state.shrunk, state.hidden), (false, false));
    // The page's own scroll still counts after it.
    page.jumpTo(30);
    await tester.pump();
    expect((state.shrunk, state.hidden), (true, true));
  });

  testWidgets('a page that scrolls sideways is ignored: only a vertical '
      'scroll moves the chrome', (tester) async {
    final state = ChromeScrollState(), page = ScrollController();
    addTearDown(() {
      state.dispose();
      page.dispose();
    });
    await _pumpPage(
      tester,
      state,
      page,
      const SizedBox(width: 100),
      axis: Axis.horizontal,
    );
    page.jumpTo(300);
    await tester.pump();
    expect((state.shrunk, state.hidden), (false, false));
  });

  testWidgets('the travel adds up over many small moves, each way from where '
      'the page turned', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    expect(_along(state, context, [0, 10, 20, 30]), [false, false, true]);
    // On down, and back: the way up counts from the lowest place, 60.
    expect(_along(state, context, [30, 60, 50, 40, 37, 36]), [
      true,
      true,
      true,
      true,
      false,
    ]);
    // And the way down from the highest since, 20.
    expect(_along(state, context, [36, 20, 30, 40, 43, 44]), [
      false,
      false,
      false,
      false,
      true,
    ]);
  });

  // The owner, 27 December 2026: after a little scroll the pill grew again by
  // itself. A finger goes back by a pixel or two as it lifts.
  testWidgets('a short drag whose finger goes back a little as it lifts leaves '
      'the pill small', (tester) async {
    final context = await _context(tester);
    for (final back in [0.4, 1.0, 3.0, 12.0, 23.5]) {
      final state = ChromeScrollState();
      addTearDown(state.dispose);
      expect(_along(state, context, [0, 12, 30, 44, 44 - back]), [
        false,
        true,
        true,
        true,
      ], reason: '$back dp back');
      // A trembling finger adds nothing up: what goes back and comes again
      // starts at the same place.
      expect(
        _along(state, context, [
          44 - back,
          for (var i = 0; i < 20; i++) ...[44, 44 - back],
        ]),
        everyElement(isTrue),
        reason: '$back dp to and fro',
      );
    }
  });

  testWidgets('a slow drag down that trembles still shrinks it, and one up '
      'still brings it back', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    // Two dp on and one back, over and over: one dp a turn.
    final down = [
      100.0,
      for (var at = 100.0; at < 140; at++) ...[at + 2, at + 1],
    ];
    final shrunk = _along(state, context, down);
    expect(down[shrunk.indexOf(true) + 1], 124);
    expect(shrunk.skipWhile((small) => !small), everyElement(isTrue));
    final up = [
      140.0,
      for (var at = 140.0; at > 100; at--) ...[at - 2, at - 1],
    ];
    final small = _along(state, context, up);
    // Its lowest place was 141.
    expect(up[small.indexOf(false) + 1], 117);
    expect(small.skipWhile((small) => small), everyElement(isFalse));
  });

  // iOS lets a list go past its end and brings it back; so does a list that
  // grew shorter than the place it stands at.
  testWidgets('the way back from past the end is no move up', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    expect(
      _along(state, context, [700, 860, 980, 1020, 990, 940, 900]),
      everyElement(isTrue),
    );
    // From the end on it counts: 20 dp of these 60, then 4 more.
    expect(_along(state, context, [900, 940, 880, 876]), [true, true, false]);
    // Past the end is no move down either.
    state.changePage(from: 0, to: 1);
    expect(
      _along(state, context, [880, 890, 960, 900, 980, 900]),
      everyElement(isFalse),
      reason: '20 dp down to the end',
    );
  });

  testWidgets('a list hardly longer than its window shrinks the pill only if '
      'it has the way for it, and its top always brings it back', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    expect(
      _along(state, context, end: 20, [0, 15, 60, 90, 40, 20, 5, 0]),
      everyElement(isFalse),
      reason: 'it goes 20 dp, and the rest is past its end',
    );
    expect(_along(state, context, end: 30, [0, 30, 70, 30, 8, 0]), [
      true,
      true,
      true,
      true,
      false,
    ]);
    // One that is no longer than its window: its end is its top.
    expect(
      _along(state, context, end: 0, [0, 40, 80, 20, 0]),
      everyElement(isFalse),
    );
  });

  testWidgets('exactly 24 dp is enough, and 23.5 is not', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    state.handle(_moved(context, 23.5, 23.5));
    expect(state.shrunk, isFalse);
    state.handle(_moved(context, 24, 0.5));
    expect(state.shrunk, isTrue);
    state.handle(_moved(context, 60, 36));
    state.handle(_moved(context, 36.5, -23.5));
    expect(state.shrunk, isTrue, reason: 'nor is it on the way up');
    state.handle(_moved(context, 36, -0.5));
    expect(state.shrunk, isFalse);
  });

  testWidgets('the distance is the one it is given, and not a fixed 24 dp', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState(shrinkAfter: 40);
    addTearDown(state.dispose);
    state.handle(_moved(context, 39.5, 39.5));
    expect(state.shrunk, isFalse);
    state.handle(_moved(context, 40, 0.5));
    expect(state.shrunk, isTrue);
    state.handle(_moved(context, 100, 60));
    state.handle(_moved(context, 60.5, -39.5));
    expect(state.shrunk, isTrue);
    state.handle(_moved(context, 60, -0.5));
    expect(state.shrunk, isFalse);
  });

  testWidgets('a notification that moved nothing changes nothing', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    state.handle(_moved(context, 20, 20));
    state.handle(_moved(context, 20, 0));
    state.handle(_moved(context, 24, 4));
    expect(state.shrunk, isTrue, reason: 'a still page did not count against');
    state.handle(_moved(context, 24, 0));
    expect(state.shrunk, isTrue, reason: 'nor does it restore');
    // Another place with no move, as a layout that corrected it tells.
    state.handle(_moved(context, 400, 0));
    state.handle(_moved(context, 80, 0));
    expect(state.shrunk, isTrue, reason: 'far up, and nobody scrolled');
    state.handle(_moved(context, 57, -23));
    expect(state.shrunk, isTrue, reason: '23 dp up in all');
    state.handle(_moved(context, 56, -1));
    expect(state.shrunk, isFalse);
  });

  testWidgets('an overscroll at the top restores, as the top does', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    state.handle(_moved(context, 100, 100));
    expect(state.shrunk, isTrue);
    expect(
      state.handle(
        OverscrollNotification(
          metrics: _moved(context, 0, 0).metrics,
          context: context,
          overscroll: -12,
        ),
      ),
      isFalse,
    );
    expect((state.shrunk, state.hidden), (false, false));
  });

  testWidgets('the top of the page restores both, and travel into it does not '
      'count', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    state.handle(_moved(context, 100, 100));
    expect(state.shrunk, isTrue);
    // At the top, the page may report a move down (the end of a bounce), but
    // the page is at its top.
    state.handle(_moved(context, 0, 5));
    expect((state.shrunk, state.hidden), (false, false));
    state.handle(_moved(context, -10, 30));
    expect(state.shrunk, isFalse, reason: 'above the top is the top');
    state.handle(_moved(context, 14, 14));
    expect(state.shrunk, isFalse, reason: 'the travel started at the top');
    state.handle(_moved(context, 30, 16));
    expect(state.shrunk, isTrue);
  });

  // A list tells its new measures, after a layout that changed them, with no
  // scroll. The shell hands them on as `asScrollUpdate` makes them a scroll: one
  // that moved nothing (plan 3S, Task 3S-14).
  testWidgets('a list\'s new measures restore both at its top, and start the '
      'travel again; anywhere else, or sideways, they change nothing', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    var heard = 0;
    state.addListener(() => heard++);
    ScrollNotification measures(
      double at, {
      AxisDirection axis = AxisDirection.down,
    }) => ScrollMetricsNotification(
      metrics: _moved(context, at, 0, axis: axis).metrics,
      context: context,
    ).asScrollUpdate();
    state.handle(_moved(context, 100, 100));
    expect((state.shrunk, state.hidden, heard), (true, true, 1));
    state.handle(measures(60));
    expect((state.shrunk, heard), (true, 1), reason: 'scrolled still');
    state.handle(measures(0, axis: AxisDirection.right));
    expect((state.shrunk, heard), (true, 1), reason: 'a row, at its start');
    expect(state.handle(measures(0)), isFalse, reason: 'it keeps bubbling');
    expect((state.shrunk, state.hidden, heard), (false, false, 2));
    state
      ..handle(_moved(context, 20, 20))
      ..handle(measures(0))
      ..handle(_moved(context, 20, 20));
    expect(state.shrunk, isFalse, reason: '20 dp since the top, not 40');
    expect(heard, 2, reason: 'at rest already');
  });

  testWidgets('it never takes a notification: they keep bubbling', (
    tester,
  ) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    expect(state.handle(_moved(context, 100, 100)), isFalse);
    expect(state.shrunk, isTrue, reason: 'it did see it');
    expect(state.handle(_moved(context, 50, -50)), isFalse);
    expect(state.handle(_moved(context, 0, -50)), isFalse);
    expect(
      state.handle(
        ScrollStartNotification(
          metrics: _moved(context, 0, 0).metrics,
          context: context,
        ),
      ),
      isFalse,
    );
  });

  testWidgets('listeners hear a change and only a change', (tester) async {
    final context = await _context(tester);
    final state = ChromeScrollState();
    addTearDown(state.dispose);
    var heard = 0;
    state.addListener(() => heard++);
    state.handle(_moved(context, 10, 10));
    expect(heard, 0, reason: 'nothing changed yet');
    state.handle(_moved(context, 40, 30));
    expect(heard, 1);
    state.handle(_moved(context, 80, 40));
    expect(heard, 1, reason: 'still shrunk');
    state.handle(_moved(context, 70, -10));
    expect(heard, 1, reason: '10 dp up is not enough');
    state.handle(_moved(context, 50, -20));
    expect(heard, 2);
    state.handle(_moved(context, 40, -10));
    expect(heard, 2, reason: 'still restored');
  });

  testWidgets(
    'another page clears both and the travel so far, and tells nobody when '
    'there is nothing to clear',
    (tester) async {
      final context = await _context(tester);
      final state = ChromeScrollState();
      addTearDown(state.dispose);
      var heard = 0;
      state.addListener(() => heard++);
      state.changePage(from: 0, to: 1);
      expect(heard, 0);
      state.handle(_moved(context, 30, 30));
      expect((state.shrunk, state.hidden, heard), (true, true, 1));
      state.changePage(from: 0, to: 1);
      expect((state.shrunk, state.hidden, heard), (false, false, 2));
      state
        ..handle(_moved(context, 60, 15))
        ..changePage(from: 0, to: 1);
      expect(heard, 2, reason: '15 dp was not enough to change anything');
      state.handle(_moved(context, 75, 15));
      expect(
        state.shrunk,
        isFalse,
        reason: '15 dp since the page changed, not 30',
      );
      // Nor does the way up on one page count on the next.
      state
        ..handle(_moved(context, 90, 15))
        ..handle(_moved(context, 70, -20))
        ..changePage(from: 0, to: 1)
        ..handle(_moved(context, 300, 30));
      expect(state.shrunk, isTrue);
      state.handle(_moved(context, 290, -10));
      expect(state.shrunk, isTrue, reason: '10 dp up on this page, not 30');
    },
  );

  // What the wordmark beside a top pill goes by (plan 3I, Task 3I-2).
  group('the page has left its top', () {
    late ChromeScrollState state;
    late List<bool> heard;
    late int pills;

    setUp(() {
      state = ChromeScrollState();
      heard = [];
      pills = 0;
      state.addListener(() => pills++);
      state.leftTop.addListener(() => heard.add(state.leftTop.value));
      addTearDown(state.dispose);
    });

    testWidgets(
      '24 dp from it, however it got there, and until it is back at 0; '
      'nobody is told anything else',
      (tester) async {
        final context = await _context(tester);
        state.handle(_moved(context, 23, 23));
        expect(state.leftTop.value, isFalse);
        state.handle(_moved(context, 24, 0));
        expect(state.leftTop.value, isTrue, reason: 'laid out there');
        expect((state.shrunk, pills), (false, 0), reason: '23 dp of travel');
        state
          ..handle(_moved(context, 400, 376))
          ..handle(_moved(context, 390, -10))
          ..handle(_moved(context, 5, -385));
        expect(state.leftTop.value, isTrue, reason: 'up, and not at the top');
        state.handle(_moved(context, -3, -8));
        expect(state.leftTop.value, isFalse);
        expect(heard, [true, false]);
      },
    );

    testWidgets(
      'while any of its lists has, of two side by side, and no longer '
      'for one that has gone',
      (tester) async {
        final one = GlobalKey(), other = GlobalKey();
        Future<void> pump({required bool both}) => tester.pumpWidget(
          Row(
            textDirection: TextDirection.ltr,
            children: [
              SizedBox(key: one),
              if (both) SizedBox(key: other),
            ],
          ),
        );
        await pump(both: true);
        state
          ..handle(_moved(one.currentContext!, 0, 0))
          ..handle(_moved(other.currentContext!, 60, 60))
          ..handle(_moved(one.currentContext!, 0, 0));
        expect(state.leftTop.value, isTrue, reason: 'the other is far down');
        await pump(both: false);
        state.handle(_moved(one.currentContext!, 0, 0));
        expect(state.leftTop.value, isFalse);
      },
    );

    testWidgets('as it had when another took its place, until it tells', (
      tester,
    ) async {
      final context = await _context(tester);
      state
        ..handle(_moved(context, 100, 100))
        ..changePage(from: 0, to: 1);
      expect(state.leftTop.value, isFalse, reason: 'a page never seen');
      state.changePage(from: 1, to: 0);
      expect(state.leftTop.value, isTrue);
      expect(state.shrunk, isFalse, reason: 'the pills are at rest');
      state.handle(_moved(context, 0, 0));
      expect(state.leftTop.value, isFalse, reason: 'it was forgotten');
      state
        ..changePage(from: 0, to: 1)
        ..changePage(from: 1, to: 0);
      expect(state.leftTop.value, isFalse);
    });
  });

  // What the status bar's backing goes by (plan 3I, Task 3I-13).
  group('the page is off its top', () {
    testWidgets('however little, until it is back at 0, and as it was when '
        'another page took its place', (tester) async {
      final state = ChromeScrollState();
      addTearDown(state.dispose);
      final heard = <bool>[];
      state.offTop.addListener(() => heard.add(state.offTop.value));
      final context = await _context(tester);
      state.handle(_moved(context, 0, 0));
      expect(state.offTop.value, isFalse);
      state.handle(_moved(context, 1, 1));
      expect(state.offTop.value, isTrue);
      expect(state.leftTop.value, isFalse, reason: 'no 24 dp from it');
      state
        ..handle(_moved(context, 300, 299))
        ..handle(_moved(context, 1, -299));
      expect(heard, [true]);

      state.changePage(from: 0, to: 1);
      expect(state.offTop.value, isFalse, reason: 'a page never seen');
      state.changePage(from: 1, to: 0);
      expect(state.offTop.value, isTrue);
      state.handle(_moved(context, -2, -3));
      expect(state.offTop.value, isFalse);
      expect(heard, [true, false, true, false]);
    });
  });
}
