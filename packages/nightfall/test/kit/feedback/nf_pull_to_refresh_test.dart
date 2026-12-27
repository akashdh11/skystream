import 'dart:async' show Completer, runZonedGuarded, unawaited;

import 'package:flutter/foundation.dart' show AsyncCallback;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/feedback/nf_pull_disc.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-2 (decision 14): the pull that asks for a page again, as in Chrome
// since 29 December 2026.

const Color _surface3 = Color(0xFF1A1A1A);
const Color _accent = Color(0xFFE6E6E6);

/// The devices a finger can touch.
const List<FormFactorPreset> _touched = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
];

/// Both ways a page moves past its top: held there, and bouncing.
const TargetPlatformVariant _bothPhysics = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

final Finder _pull = find.byType(NfPullToRefresh);
final Finder _spinner = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is PullDiscPainter,
);

PullDiscPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_spinner).painter! as PullDiscPainter;

/// How the disc looks now.
PullLook _look(WidgetTester tester) => _painter(tester).look();

/// Where the disc is on the screen now.
Rect _disc(WidgetTester tester) {
  final box = tester.getRect(_spinner), look = _look(tester);
  return Rect.fromCenter(
    center: Offset(box.center.dx, box.top + look.top + kPullDisc / 2),
    width: kPullDisc * look.scale,
    height: kPullDisc * look.scale,
  );
}

/// Longer than the disc takes to its place once the finger lets go, 200 ms.
const Duration _settled = Duration(milliseconds: 220);

/// A page of [rows] rows, 100 dp high each, that a pull asks again through
/// [onRefresh]. [onBuild] hears each build of its first row.
Widget _page(
  AsyncCallback onRefresh, {
  int rows = 20,
  double? edgeOffset,
  String? semanticLabel,
  VoidCallback? onBuild,
  bool busy = false,
}) => NfPullToRefresh(
  onRefresh: onRefresh,
  busy: busy,
  edgeOffset: edgeOffset,
  semanticLabel: semanticLabel,
  child: ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      Builder(
        builder: (context) {
          onBuild?.call();
          return const SizedBox(height: 100);
        },
      ),
      for (var i = 1; i < rows; i++) SizedBox(height: 100, child: Text('$i')),
    ],
  ),
);

/// Shows [page] in the harness, and gives what puts another in its place, on the same
/// elements: the page that is built again.
Future<Future<void> Function(Widget page)> _show(
  WidgetTester tester,
  Widget page,
) async {
  final now = ValueNotifier(page);
  addTearDown(now.dispose);
  await pumpKit(
    tester,
    ValueListenableBuilder(valueListenable: now, builder: (_, page, _) => page),
  );
  return (Widget page) async {
    now.value = page;
    await tester.pump();
  };
}

/// Puts a pointer of [kind] in the middle of the page and pulls down by [by],
/// in steps of 20 dp and a frame each. The pointer stays down.
Future<TestGesture> _drag(
  WidgetTester tester, {
  double by = 500,
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final finger = await tester.startGesture(tester.getCenter(_pull), kind: kind);
  for (var moved = 0.0; moved < by; moved += 20) {
    await finger.moveBy(const Offset(0, 20));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return finger;
}

/// Pulls the page down by [by] and lets go, and waits until the spinner has
/// settled.
Future<void> _pullDown(WidgetTester tester, {double by = 500}) async {
  final finger = await _drag(tester, by: by);
  await finger.up();
  await tester.pump();
  await tester.pump(_settled);
}

/// Nothing of the pull is on the page, and nothing asks for a frame.
void _expectAtRest(WidgetTester tester, {String? reason}) {
  expect(_spinner, findsNothing, reason: reason);
  expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
  expect(tester.binding.transientCallbackCount, 0, reason: reason);
}

void main() {
  for (final preset in _touched) {
    testWidgets(
      "${preset.name}: a finger's pull asks the page once, and the spinner turns in the kit's colours until the answer lands",
      (tester) async {
        var asked = 0, built = 0;
        final answer = Completer<void>();
        await pumpKit(
          tester,
          _page(() {
            asked++;
            return answer.future;
          }, onBuild: () => built++),
          preset: preset,
        );
        _expectAtRest(tester, reason: 'before the pull');
        await _pullDown(tester);
        expect(asked, 1);
        final painter = _painter(tester);
        expect(
          [painter.disc, painter.arc, painter.stroke],
          [_surface3, _accent, 2.4],
        );
        await tester.pump(const Duration(seconds: 5));
        expect(_spinner, findsOneWidget, reason: 'no answer yet');
        answer.complete();
        await tester.pumpAndSettle();
        _expectAtRest(tester, reason: 'after the answer');
        expect(asked, 1);
        expect(built, 1, reason: 'the page itself is left alone');
      },
      variant: _bothPhysics,
    );
  }

  testWidgets(
    'a pull too short for a refresh asks nothing, and its spinner goes',
    (tester) async {
      var asked = 0;
      await pumpKit(tester, _page(() async => asked++));
      final finger = await _drag(tester, by: 60);
      expect(_spinner, findsOneWidget, reason: 'it follows the finger');
      await finger.up();
      await tester.pumpAndSettle();
      expect(asked, 0);
      _expectAtRest(tester);
    },
    variant: _bothPhysics,
  );

  testWidgets(
    'a second pull while a refresh runs does nothing, and the next one after it asks again',
    (tester) async {
      final answers = <Completer<void>>[];
      await pumpKit(
        tester,
        _page(() {
          answers.add(Completer<void>());
          return answers.last.future;
        }),
      );
      await _pullDown(tester);
      expect(answers, hasLength(1));
      await _pullDown(tester);
      await _pullDown(tester);
      expect(answers, hasLength(1), reason: 'while it runs');
      expect(_spinner, findsOneWidget);
      answers.single.complete();
      await tester.pumpAndSettle();
      _expectAtRest(tester);
      expect(answers, hasLength(1), reason: 'none was kept for later');
      await _pullDown(tester);
      expect(answers, hasLength(2), reason: 'after it');
      answers.last.complete();
      await tester.pumpAndSettle();
      _expectAtRest(tester);
    },
    variant: _bothPhysics,
  );

  testWidgets(
    'only a finger or a pen pulls: a mouse that drags, a trackpad, a wheel and the keys ask nothing',
    (tester) async {
      var asked = 0;
      // A page that a mouse may drag too, which the kit's own pages don't let
      // it, so that what refuses it is the pull.
      await pumpKit(
        tester,
        Builder(
          builder: (context) => ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: _page(() async => asked++),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      Future<void> expectNothing(String what) async {
        expect(_spinner, findsNothing, reason: '$what, while it moves');
        await tester.pumpAndSettle();
        expect(asked, 0, reason: what);
        _expectAtRest(tester, reason: what);
      }

      final mouse = await _drag(tester, kind: PointerDeviceKind.mouse);
      expect(_spinner, findsNothing, reason: 'a mouse');
      await mouse.up();
      await expectNothing('a mouse');

      final centre = tester.getCenter(_pull);
      final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      await pad.panZoomStart(centre);
      for (var moved = 20.0; moved <= 500; moved += 20) {
        await pad.panZoomUpdate(centre, pan: Offset(0, moved));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_spinner, findsNothing, reason: 'a trackpad');
      await pad.panZoomEnd();
      await expectNothing('a trackpad');

      final wheel = TestPointer(7, PointerDeviceKind.mouse)..hover(centre);
      for (var i = 0; i < 5; i++) {
        await tester.sendEventToBinding(wheel.scroll(const Offset(0, -200)));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await expectNothing('a wheel');

      for (final key in [
        LogicalKeyboardKey.pageUp,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.home,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      await expectNothing('the keys');

      final pen = await _drag(tester, kind: PointerDeviceKind.stylus);
      await pen.up();
      await tester.pumpAndSettle();
      expect(asked, 1, reason: 'a pen');
    },
    variant: _bothPhysics,
  );

  testWidgets('a list inside the page starts none', (tester) async {
    var asked = 0;
    await pumpKit(
      tester,
      NfPullToRefresh(
        onRefresh: () async => asked++,
        child: ListView(
          children: [
            SizedBox(
              height: 700,
              child: ListView(
                key: const ValueKey('inner'),
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [SizedBox(height: 2000)],
              ),
            ),
            const SizedBox(height: 1000),
          ],
        ),
      ),
    );
    await _pullDown(tester);
    await tester.pumpAndSettle();
    expect(asked, 0);
    _expectAtRest(tester);
  });

  testWidgets('a TV has the page alone, and no pull', (tester) async {
    var asked = 0;
    await pumpKit(
      tester,
      _page(() async => asked++),
      preset: FormFactorPreset.tv,
    );
    expect(
      find.descendant(of: _pull, matching: find.byType(Stack)),
      findsNothing,
    );
    expect(tester.getSize(find.byType(ListView)), const Size(960, 540));
    await _pullDown(tester);
    await press(tester, 'UUU');
    expect(asked, 0);
    _expectAtRest(tester);
  });

  testWidgets(
    'a refresh that fails closes the spinner as one that worked does, and says nothing',
    (tester) async {
      for (final (name, fail) in <(String, AsyncCallback)>[
        ('a future that fails', () => Future<void>.error(Exception('no'))),
        (
          'a future that fails later',
          () => Future<void>.delayed(
            const Duration(seconds: 1),
            () => throw Exception('no'),
          ),
        ),
        ('an exception thrown at once', () => throw Exception('no')),
      ]) {
        var asked = 0;
        await pumpKit(
          tester,
          _page(() {
            asked++;
            return fail();
          }),
        );
        await _pullDown(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
        _expectAtRest(tester, reason: name);
        await _pullDown(tester);
        expect(asked, 2, reason: '$name, then a pull again');
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: name);
      }
    },
  );

  testWidgets(
    'a bug in a refresh closes the spinner too, and goes on to the crash record, on the page and after it',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (name, fail) in <(String, AsyncCallback)>[
        ('at once', () => throw StateError('no')),
        (
          'later',
          () => Future<void>.delayed(
            const Duration(seconds: 1),
            () => throw StateError('no'),
          ),
        ),
      ]) {
        for (final leaves in [false, true]) {
          final why = '$name${leaves ? ', the page gone' : ''}';
          var asked = 0;
          await pumpKit(
            tester,
            _page(() {
              asked++;
              return fail();
            }),
          );
          // What the app hears of it: the errors that nobody handled.
          final heard = <Object>[];
          await runZonedGuarded(
            () => _pullDown(tester),
            (error, _) => heard.add(error),
          );
          if (leaves) await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(heard, [isStateError], reason: why);
          expect(tester.takeException(), isNull, reason: why);
          _expectAtRest(tester, reason: why);
          expect(find.semantics.byLabel('Refresh'), findsNothing, reason: why);
          if (leaves) continue;
          await runZonedGuarded(
            () => _pullDown(tester),
            (error, _) => heard.add(error),
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect([asked, heard.length], [2, 2], reason: '$why, pulled again');
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a page that goes away in the middle of a pull leaves no error and no frame behind',
    (tester) async {
      for (final fails in [false, true]) {
        for (final (stage, wait) in <(String, Duration?)>[
          ('under the finger', null),
          ('as the finger lets go', Duration.zero),
          ('while the spinner settles', const Duration(milliseconds: 60)),
          ('while the refresh runs', const Duration(milliseconds: 400)),
        ]) {
          final why = '$stage, ${fails ? 'a failure' : 'an answer'} after it';
          final answer = Completer<void>();
          // Nobody hears a failure whose refresh never began: it is no error
          // of the page's.
          answer.future.ignore();
          await pumpKit(tester, _page(() => answer.future));
          final finger = await _drag(tester);
          if (wait != null) {
            await finger.up();
            await tester.pump();
            await tester.pump(wait);
          }
          await tester.pumpWidget(const SizedBox());
          if (wait == null) await finger.up();
          fails ? answer.completeError(Exception('no')) : answer.complete();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: why);
          _expectAtRest(tester, reason: why);
        }
        // While the spinner closes, the answer already here.
        final answer = Completer<void>();
        await pumpKit(tester, _page(() => answer.future));
        await _pullDown(tester);
        fails ? answer.completeError(Exception('no')) : answer.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(_spinner, findsOneWidget, reason: 'it is closing');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'while it closes');
        _expectAtRest(tester, reason: 'while it closes');
      }
    },
  );

  testWidgets(
    'a page under another one asks for no frame while its refresh runs, and closes its spinner when it is back',
    (tester) async {
      final answer = Completer<void>();
      await pumpKit(tester, _page(() => answer.future));
      await _pullDown(tester);
      expect(_spinner, findsOneWidget);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Text('A title')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'under it');
      answer.complete();
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      _expectAtRest(tester, reason: 'back on the page');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a screen reader hears what it does once, as the refresh starts, in the page\'s words or Material\'s',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final own in <String?>[null, 'Asking for new titles']) {
        final said = own ?? 'Refresh';
        final answer = Completer<void>();
        await pumpKit(tester, _page(() => answer.future, semanticLabel: own));
        expect(find.semantics.byLabel(said), findsNothing);
        final finger = await _drag(tester);
        expect(
          find.semantics.byLabel(said),
          findsNothing,
          reason: 'a pull that may be taken back says nothing',
        );
        await finger.up();
        await tester.pump();
        await tester.pump(_settled);
        await tester.pump();
        expect(find.semantics.byLabel(said), findsOne, reason: said);
        expect(
          find.semantics.byLabel(said),
          isSemantics(label: said, isLiveRegion: true),
        );
        answer.complete();
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel(said), findsNothing, reason: 'after it');
      }
      handle.dispose();
    },
  );

  testWidgets(
    'the spinner comes out below the system bar, or as far down as the page says, and its word lies on it',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final direction in TextDirection.values) {
        for (final (edgeOffset, top) in <(double?, double)>[
          (null, 47),
          (0, 0),
          (120, 120),
        ]) {
          final answer = Completer<void>();
          await pumpKit(
            tester,
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(padding: const EdgeInsets.only(top: 47)),
                child: _page(() => answer.future, edgeOffset: edgeOffset),
              ),
            ),
            direction: direction,
          );
          await _pullDown(tester);
          final why = '${direction.name}, $edgeOffset';
          final disc = _disc(tester);
          expect(disc, Rect.fromLTWH(195 - 20, top + 24, 40, 40), reason: why);
          expect(
            tester.getRect(find.bySemanticsLabel('Refresh')),
            disc,
            reason: why,
          );
          answer.complete();
          await tester.pumpAndSettle();
        }
      }
      handle.dispose();
    },
  );

  test('the disc goes as Chrome\'s does', () {
    // From a recording of Chrome 133 on Android, 29 December 2026: how far the finger
    // has pulled, and where the disc's top is.
    for (final (finger, top) in const [
      (0.0, -40.0),
      (32.0, -24.0),
      (96.0, 8.0),
      (128.0, 24.0),
      (256.0, 72.0),
      (384.0, 88.0),
      (900.0, 88.0),
    ]) {
      expect(pullTopOf(finger), closeTo(top, 0.001), reason: '$finger');
    }
    expect([pullAsks(127.9), pullAsks(128)], [false, true]);
    // The arc comes when the disc is well in sight, and is whole when letting go asks.
    expect(pullArcOf(51).sweep, 0);
    final whole = pullArcOf(128);
    expect(whole.sweep, closeTo(0.8, 0.001));
    expect(whole.arrow, closeTo(1, 0.001));
    expect(whole.start, closeTo(0.075, 0.001));
    // After that it only turns.
    final past = pullArcOf(384);
    expect(past.sweep, closeTo(0.8, 0.001));
    expect(past.start, closeTo(0.575, 0.001));
  });

  test('the disc grows out of the line where it comes out, and is never cut', () {
    // A page's header has no edge to be seen, so a cut there would look broken.
    PullLook? now;
    final painter = PullDiscPainter(
      repaint: ValueNotifier(0),
      look: () => now!,
      disc: _surface3,
      arc: _accent,
      stroke: 2.4,
    );
    void draw(Canvas canvas) => painter.paint(canvas, const Size(40, 128));
    for (final (top, middle, part) in const [
      (-30.0, 5.0, 0.25),
      (-20.0, 10.0, 0.5),
      (0.0, 20.0, 1.0),
      (kPullRest, 44.0, 1.0),
      (kPullMost, 108.0, 1.0),
    ]) {
      now = PullLook(top: top);
      expect(
        draw,
        paints
          ..translate(x: 20.0, y: middle)
          ..scale(x: part)
          ..circle(x: 0, y: 0, radius: 20),
        reason: 'top $top',
      );
      expect(draw, isNot(paints..clipRect()), reason: 'top $top');
    }
    now = const PullLook(top: -kPullDisc);
    expect(draw, paintsNothing);
  });

  test('the arc turns on from where the finger let go of it, with no jump', () {
    for (final held in [pullArcOf(128), pullArcOf(300), kPullNoArc]) {
      var before = turningArcOf(held, 0);
      expect(before.start, closeTo(held.start, 0.001));
      expect(before.sweep, closeTo(held.sweep, 0.011));
      for (var ms = 1; ms < 8000; ms++) {
        final now = turningArcOf(held, ms / 1000);
        final why = 'after $ms ms of $held';
        expect(now.arrow, 0, reason: why);
        expect(now.sweep, inInclusiveRange(0.0099, 0.8001), reason: why);
        // Its two ends only go on, a hundredth of a circle a millisecond at most.
        expect(
          now.start - before.start,
          inInclusiveRange(-0.0001, 0.0101),
          reason: why,
        );
        final end = now.start + now.sweep;
        expect(
          end - (before.start + before.sweep),
          inInclusiveRange(-0.0001, 0.0101),
          reason: why,
        );
        before = now;
      }
    }
  });

  testWidgets(
    'the disc goes half as far as the finger, and its arrow is faint until letting go asks',
    (tester) async {
      var asked = 0;
      await pumpKit(tester, _page(() async => asked++));
      final finger = await _drag(tester, by: 100);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_look(tester).top, pullTopOf(100));
      expect(_look(tester).arc, pullArcOf(100));
      expect(_look(tester).ink, closeTo(0.3, 0.001));
      await finger.moveBy(const Offset(0, 30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_look(tester).top, pullTopOf(130));
      expect(_look(tester).ink, 1);
      // Back again: letting go asks nothing.
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_look(tester).ink, closeTo(0.3, 0.001));
      await finger.up();
      // Where a page bounces, its first move back says that the finger has let go.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_look(tester).arc, kPullNoArc, reason: 'it goes up empty');
      expect(_look(tester).top, lessThan(pullTopOf(100)));
      await tester.pumpAndSettle();
      expect(asked, 0);
      _expectAtRest(tester);
    },
    variant: _bothPhysics,
  );

  testWidgets(
    'a finger that pulls on after it pushed the page up scrolls it back to its top first',
    (tester) async {
      await pumpKit(tester, _page(() async {}));
      final finger = await _drag(tester, by: 60);
      await finger.moveBy(const Offset(0, -240));
      await tester.pump();
      final at = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .pixels;
      expect(at, greaterThan(150));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(_look(tester).top, -40, reason: 'the page scrolls');
      await finger.up();
      await tester.pumpAndSettle();
      _expectAtRest(tester);
    },
    variant: _bothPhysics,
  );

  testWidgets(
    'an answer that is there at once leaves the disc one turn of a spinner, and then it shrinks away',
    (tester) async {
      await pumpKit(tester, _page(() async {}));
      await _pullDown(tester);
      expect(_look(tester).top, kPullRest);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(_look(tester).scale, 1);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 75));
      expect(_look(tester).scale, closeTo(0.5, 0.1));
      expect(_look(tester).top, kPullRest, reason: 'round its middle');
      await tester.pumpAndSettle();
      _expectAtRest(tester);
    },
  );

  testWidgets(
    'a page that loads by itself has the disc for as long as that takes, with its word once, and a pull asks nothing',
    (tester) async {
      final handle = tester.ensureSemantics();
      var asked = 0;
      Widget page({required bool busy}) =>
          _page(() async => asked++, busy: busy, semanticLabel: 'Loading');
      for (final fromTheStart in [true, false]) {
        final show = await _show(tester, page(busy: fromTheStart));
        if (!fromTheStart) {
          _expectAtRest(tester);
          await show(page(busy: true));
        }
        await tester.pump(const Duration(milliseconds: 60));
        expect(_look(tester).top, kPullRest);
        expect(_look(tester).scale, inExclusiveRange(0, 1));
        await tester.pump(const Duration(seconds: 3));
        expect(_look(tester).scale, 1);
        expect(
          find.semantics.byLabel('Loading'),
          isSemantics(label: 'Loading', isLiveRegion: true),
        );
        await _pullDown(tester);
        expect(asked, 0);
        expect(_look(tester).top, kPullRest);
        await show(page(busy: false));
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel('Loading'), findsNothing);
        _expectAtRest(tester);
        await tester.pumpWidget(const SizedBox());
      }
      handle.dispose();
    },
    variant: _bothPhysics,
  );

  testWidgets(
    'a pull whose page then says that it loads keeps one disc, until both are over',
    (tester) async {
      final answer = Completer<void>();
      final show = await _show(tester, _page(() => answer.future));
      await _pullDown(tester);
      await show(_page(() => answer.future, busy: true));
      expect(_look(tester).top, kPullRest);
      await tester.pump(const Duration(seconds: 2));
      answer.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(_look(tester).scale, 1, reason: 'the page still loads');
      await show(_page(() => answer.future));
      await tester.pumpAndSettle();
      _expectAtRest(tester);
    },
  );

  testWidgets(
    'the disc stays where it came out, though what lies over the page grows',
    (tester) async {
      final answer = Completer<void>();
      final show = await _show(
        tester,
        _page(() => answer.future, edgeOffset: 100),
      );
      await _pullDown(tester);
      expect(_disc(tester).top, 124);
      await show(_page(() => answer.future, edgeOffset: 140));
      expect(_disc(tester).top, 124);
      answer.complete();
      await tester.pumpAndSettle();
      final finger = await _drag(tester, by: 80);
      expect(
        _disc(tester).top,
        140 + pullTopOf(80),
        reason: 'the next one comes out below it',
      );
      await finger.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('under Reduce Motion it comes and goes at once, and turns', (
    tester,
  ) async {
    final answer = Completer<void>();
    await pumpKit(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: _page(() => answer.future),
        ),
      ),
    );
    final finger = await _drag(tester);
    await finger.up();
    await tester.pump();
    expect(_look(tester).top, kPullRest);
    await tester.pump(const Duration(milliseconds: 100));
    final before = _look(tester).arc;
    await tester.pump(const Duration(milliseconds: 100));
    expect(_look(tester).arc, isNot(before));
    answer.complete();
    await tester.pumpAndSettle();
    _expectAtRest(tester);
  });

  // The spinner under a finger that has pulled far enough, which nothing but
  // the finger moves. A TV has none.
  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets(
        'nf_pull_to_refresh golden: ${preset.name} ${direction.name}',
        (tester) async {
          final shot = await pumpSpecimen(
            tester,
            SizedBox(width: 320, height: 240, child: _page(() async {})),
            preset: preset,
            direction: direction,
          );
          final finger = await _drag(tester, by: 160);
          await tester.pump(const Duration(milliseconds: 100));
          await expectLater(
            shot,
            matchesGoldenFile(
              'goldens/nf_pull_to_refresh.${preset.name}.${direction.name}.png',
            ),
          );
          await finger.up();
          await tester.pumpAndSettle();
        },
        tags: ['nf-golden'],
        skip: skipGoldens,
      );
    }
  }
}
