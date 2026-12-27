import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart'
    show GestureBinding, PointerAddedEvent, PointerDeviceKind, PointerEvent;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart' as real;

import 'kit_harness.dart';
import 'probes.dart';

const _surface = ValueKey<String>('nf.surface');
const _scale = ValueKey<String>('nf.scale');
const _tenBySix = SizedBox(width: 10, height: 6);

Finder _key(String name) => find.byKey(ValueKey<String>(name));

void main() {
  group('surfaceColor and surfaceBorder', () {
    testWidgets('read the box that is the finder itself, keyed or not', (
      tester,
    ) async {
      const border = Border.fromBorderSide(
        BorderSide(color: Color(0xFF654321), width: 2),
      );
      await pumpKit(
        tester,
        const Center(
          child: DecoratedBox(
            key: ValueKey('own'),
            decoration: BoxDecoration(color: Color(0xFF123456), border: border),
            // A keyed box below is passed over: the finder's own comes first.
            child: DecoratedBox(
              key: _surface,
              decoration: BoxDecoration(color: Color(0xFFABCDEF)),
              child: _tenBySix,
            ),
          ),
        ),
      );
      expect(surfaceColor(tester, _key('own')), const Color(0xFF123456));
      expect(surfaceBorder(tester, _key('own')), border);
    });

    testWidgets(
      'below any other widget, they read the first box keyed nf.surface in tree order',
      (tester) async {
        const start = BorderDirectional(
          start: BorderSide(color: Color(0xFFFFFFFF)),
        );
        await pumpKit(
          tester,
          const Center(
            child: Column(
              key: ValueKey('part'),
              mainAxisSize: MainAxisSize.min,
              children: [
                // Not the one: a box with no key.
                DecoratedBox(
                  decoration: BoxDecoration(color: Color(0xFF111111)),
                  child: _tenBySix,
                ),
                // Not the one: the key on something that is not a box.
                ColoredBox(
                  key: _surface,
                  color: Color(0xFF222222),
                  child: _tenBySix,
                ),
                // The one: the first box that is keyed, deep in its own branch.
                Padding(
                  padding: EdgeInsets.all(1),
                  child: Padding(
                    padding: EdgeInsets.all(1),
                    child: DecoratedBox(
                      key: _surface,
                      decoration: BoxDecoration(
                        color: Color(0xFF333333),
                        border: start,
                      ),
                      child: _tenBySix,
                    ),
                  ),
                ),
                // Not the one: the second box that is keyed, nearer the top.
                Padding(
                  padding: EdgeInsets.all(1),
                  child: DecoratedBox(
                    key: _surface,
                    decoration: BoxDecoration(color: Color(0xFF444444)),
                    child: _tenBySix,
                  ),
                ),
              ],
            ),
          ),
        );
        expect(surfaceColor(tester, _key('part')), const Color(0xFF333333));
        expect(surfaceBorder(tester, _key('part')), start);
      },
    );

    testWidgets(
      'they are null for a box with no colour or no border, and for no box',
      (tester) async {
        await pumpKit(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  key: ValueKey('shadow'),
                  decoration: BoxDecoration(
                    boxShadow: [BoxShadow(blurRadius: 2)],
                  ),
                  child: _tenBySix,
                ),
                DecoratedBox(
                  key: ValueKey('fill'),
                  decoration: BoxDecoration(color: Color(0xFF111111)),
                  child: _tenBySix,
                ),
                DecoratedBox(
                  key: ValueKey('outline'),
                  decoration: BoxDecoration(
                    border: Border.fromBorderSide(BorderSide()),
                  ),
                  child: _tenBySix,
                ),
                SizedBox(key: ValueKey('none'), child: _tenBySix),
              ],
            ),
          ),
        );
        expect([
          surfaceColor(tester, _key('shadow')),
          surfaceBorder(tester, _key('shadow')),
          surfaceBorder(tester, _key('fill')),
          surfaceColor(tester, _key('outline')),
          surfaceColor(tester, _key('none')),
          surfaceBorder(tester, _key('none')),
        ], everyElement(isNull));
        // Each of the two is there when its box has it.
        expect(surfaceColor(tester, _key('fill')), const Color(0xFF111111));
        expect(surfaceBorder(tester, _key('outline')), isNotNull);
      },
    );

    testWidgets(
      'the finder\'s own box with no colour or border reads null, whatever is keyed below it',
      (tester) async {
        // A surface below with a fill and an outline, to be mistaken for.
        const below = DecoratedBox(
          key: _surface,
          decoration: BoxDecoration(
            color: Color(0xFF123456),
            border: Border.fromBorderSide(BorderSide(color: Color(0xFF654321))),
          ),
          child: _tenBySix,
        );
        const outline = Border.fromBorderSide(
          BorderSide(color: Color(0xFFABCDEF)),
        );
        await pumpKit(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  key: ValueKey('neither'),
                  decoration: BoxDecoration(
                    boxShadow: [BoxShadow(blurRadius: 2)],
                  ),
                  child: below,
                ),
                DecoratedBox(
                  key: ValueKey('outlineOnly'),
                  decoration: BoxDecoration(border: outline),
                  child: below,
                ),
                DecoratedBox(
                  key: ValueKey('fillOnly'),
                  decoration: BoxDecoration(color: Color(0xFFFEDCBA)),
                  child: below,
                ),
              ],
            ),
          ),
        );
        // Its own box answers for what it has and for what it lacks.
        expect([
          surfaceColor(tester, _key('neither')),
          surfaceBorder(tester, _key('neither')),
          surfaceColor(tester, _key('outlineOnly')),
          surfaceBorder(tester, _key('fillOnly')),
        ], everyElement(isNull));
        expect(surfaceBorder(tester, _key('outlineOnly')), outline);
        expect(surfaceColor(tester, _key('fillOnly')), const Color(0xFFFEDCBA));
      },
    );

    testWidgets('a box with another key is not the surface', (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Only boxes with other keys: there is no surface to read.
              SizedBox(
                key: ValueKey('others'),
                child: Column(
                  children: [
                    DecoratedBox(
                      key: ValueKey('nf.surfaces'),
                      decoration: BoxDecoration(color: Color(0xFF111111)),
                      child: _tenBySix,
                    ),
                    DecoratedBox(
                      key: ValueKey('surface'),
                      decoration: BoxDecoration(color: Color(0xFF222222)),
                      child: _tenBySix,
                    ),
                    DecoratedBox(
                      key: ObjectKey('nf.surface'),
                      decoration: BoxDecoration(color: Color(0xFF333333)),
                      child: _tenBySix,
                    ),
                  ],
                ),
              ),
              // The other key comes first, and the box with the right one is
              // the one read.
              SizedBox(
                key: ValueKey('mixed'),
                child: Column(
                  children: [
                    DecoratedBox(
                      key: ValueKey('nf.surfaces'),
                      decoration: BoxDecoration(color: Color(0xFF444444)),
                      child: _tenBySix,
                    ),
                    DecoratedBox(
                      key: _surface,
                      decoration: BoxDecoration(color: Color(0xFF555555)),
                      child: _tenBySix,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      expect(surfaceColor(tester, _key('others')), isNull);
      expect(surfaceBorder(tester, _key('others')), isNull);
      expect(surfaceColor(tester, _key('mixed')), const Color(0xFF555555));
    });

    testWidgets(
      'a surface that is not a BoxDecoration is an error, not a null',
      (tester) async {
        await pumpKit(
          tester,
          const Center(
            child: DecoratedBox(
              key: _surface,
              decoration: ShapeDecoration(
                color: Color(0xFF111111),
                shape: StadiumBorder(),
              ),
              child: _tenBySix,
            ),
          ),
        );
        expect(
          () => surfaceColor(tester, find.byKey(_surface)),
          throwsA(isA<StateError>()),
        );
      },
    );

    testWidgets('a finder that matches nothing, or two widgets, is an error', (
      tester,
    ) async {
      await pumpKit(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(color: Color(0xFF111111)),
                child: _tenBySix,
              ),
              DecoratedBox(
                decoration: BoxDecoration(color: Color(0xFF222222)),
                child: _tenBySix,
              ),
            ],
          ),
        ),
      );
      expect(
        () => surfaceColor(tester, find.byKey(const ValueKey('absent'))),
        throwsA(isA<StateError>()),
      );
      expect(
        () => surfaceColor(tester, find.byType(DecoratedBox)),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('visualScale', () {
    Widget scaled(double scale, Widget child, {Key? key = _scale}) =>
        AnimatedScale(
          key: key,
          scale: scale,
          duration: const Duration(milliseconds: 100),
          child: child,
        );

    testWidgets('is the scale of the nearest nf.scale at or below the finder', (
      tester,
    ) async {
      // A branch that scales deep down, and one that scales near the top.
      Widget deep(double s) => Padding(
        padding: EdgeInsets.zero,
        child: Padding(padding: EdgeInsets.zero, child: scaled(s, _tenBySix)),
      );
      Widget near(double s) =>
          Padding(padding: EdgeInsets.zero, child: scaled(s, _tenBySix));
      await pumpKit(
        tester,
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The nearest wins, whichever of the two comes first.
              SizedBox(
                key: const ValueKey('deepFirst'),
                child: Column(children: [deep(1.5), near(1.25)]),
              ),
              SizedBox(
                key: const ValueKey('nearFirst'),
                child: Column(children: [near(1.2), deep(1.4)]),
              ),
            ],
          ),
        ),
      );
      expect(
        [
          visualScale(tester, _key('deepFirst')),
          visualScale(tester, _key('nearFirst')),
        ],
        [1.25, 1.2],
      );
    });

    testWidgets(
      'counts the finder\'s own widget, and takes the scale it is going to',
      (tester) async {
        late StateSetter update;
        var target = 1.0;
        await pumpKit(
          tester,
          Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return scaled(target, _tenBySix);
              },
            ),
          ),
        );
        expect(visualScale(tester, find.byType(AnimatedScale)), 1.0);
        update(() => target = 1.1);
        await tester.pump(); // builds the new target and starts the animation
        await tester.pump(const Duration(milliseconds: 30));
        final drawn = tester
            .widget<ScaleTransition>(
              find.descendant(
                of: find.byType(AnimatedScale),
                matching: find.byType(ScaleTransition),
              ),
            )
            .scale
            .value;
        expect(
          drawn,
          allOf(greaterThan(1.0), lessThan(1.1)),
          reason: 'mid-way',
        );
        expect(visualScale(tester, find.byType(AnimatedScale)), 1.1);
      },
    );

    testWidgets(
      'looks above the finder only when nothing at or below it scales',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: scaled(
              2.0,
              scaled(
                1.5,
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(key: ValueKey('leaf'), width: 4, height: 4),
                    SizedBox(width: 4, height: 4),
                  ],
                ),
              ),
            ),
          ),
        );
        // The nearest above the leaf is the inner one; the outer is further.
        expect(visualScale(tester, _key('leaf')), 1.5);
      },
    );

    testWidgets('is 1.0 when nothing scales, and ignores other scales', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: Transform.scale(
            key: _scale,
            scale: 3.0,
            // An AnimatedScale without the key is no kit scale.
            child: scaled(
              2.0,
              key: null,
              const SizedBox(key: ValueKey('part')),
            ),
          ),
        ),
      );
      expect(visualScale(tester, _key('part')), 1.0);
    });

    testWidgets('an AnimatedScale with another key is no kit scale', (
      tester,
    ) async {
      // A kit scale, deeper than the one with another key below the finder,
      // and further than the one with another key above it.
      Widget padded(Widget child) =>
          Padding(padding: EdgeInsets.zero, child: child);
      const other = ValueKey('nf.scales');
      await pumpKit(
        tester,
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Others at and above the finder, and nothing else: no scale.
              scaled(
                4.0,
                key: other,
                SizedBox(
                  key: const ValueKey('others'),
                  child: Column(
                    children: [
                      scaled(2.0, key: other, _tenBySix),
                      scaled(3.0, key: const ValueKey('scale'), _tenBySix),
                    ],
                  ),
                ),
              ),
              SizedBox(
                key: const ValueKey('below'),
                child: Column(
                  children: [
                    padded(scaled(1.2, key: other, _tenBySix)),
                    padded(padded(scaled(1.3, _tenBySix))),
                  ],
                ),
              ),
              scaled(
                1.5,
                scaled(
                  2.0,
                  key: other,
                  const SizedBox(key: ValueKey('leaf'), width: 4, height: 4),
                ),
              ),
            ],
          ),
        ),
      );
      expect(visualScale(tester, _key('others')), 1.0);
      expect(visualScale(tester, _key('below')), 1.3);
      expect(visualScale(tester, _key('leaf')), 1.5);
    });
  });

  group('ringVisible', () {
    Widget ring({bool on = false, required Widget child, Key? key}) =>
        real.NfFocusRing(
          key: key,
          visible: on,
          shape: const RoundedRectangleBorder(),
          child: child,
        );

    testWidgets('is true when a ring at or below the finder is on', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                key: const ValueKey('below'),
                child: ring(on: true, child: _tenBySix),
              ),
              ring(key: const ValueKey('itself'), on: true, child: _tenBySix),
              SizedBox(
                key: const ValueKey('deep'),
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: ring(child: ring(on: true, child: _tenBySix)),
                ),
              ),
            ],
          ),
        ),
      );
      expect(
        [
          for (final k in ['below', 'itself', 'deep'])
            ringVisible(tester, _key(k)),
        ],
        [true, true, true],
      );
    });

    testWidgets(
      'is false for a ring that is off, one above the finder, none, and widgets that only look like one',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: ring(
              on: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    key: const ValueKey('inside'),
                    child: ring(child: _tenBySix),
                  ),
                  const SizedBox(key: ValueKey('plain'), child: _tenBySix),
                  const SizedBox(
                    key: ValueKey('lookalike'),
                    child: _LookAlike(visible: true),
                  ),
                  // The ring's name is not the ring: the probe goes by type.
                  const SizedBox(
                    key: ValueKey('sameName'),
                    child: NfFocusRing(visible: true, child: _tenBySix),
                  ),
                ],
              ),
            ),
          ),
        );
        expect(
          [
            for (final k in ['inside', 'plain', 'lookalike', 'sameName'])
              ringVisible(tester, _key(k)),
          ],
          [false, false, false, false],
          reason: 'the ring above them is not at or below',
        );
      },
    );
  });

  group('hover', () {
    final log = <String>[];
    final at = <Offset>[];
    Widget region(String name) => MouseRegion(
      onEnter: (e) {
        log.add('enter $name ${e.device}');
        at.add(e.position);
      },
      onExit: (e) => log.add('exit $name'),
      child: SizedBox(key: ValueKey(name), width: 100, height: 50),
    );
    Widget regions() => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [region('a'), region('b'), const _Lit()],
      ),
    );

    setUp(() {
      log.clear();
      at.clear();
    });

    testWidgets('moves device 1 to the centre of the finder and pumps', (
      tester,
    ) async {
      // Tear-downs run last-in first-out, so this one runs after hover's own.
      addTearDown(
        () => expect(tester.binding.mouseTracker.mouseIsConnected, isFalse),
      );
      await pumpKit(tester, regions());
      expect(tester.binding.mouseTracker.mouseIsConnected, isFalse);
      await hover(tester, _key('a'));
      expect(log, ['enter a 1']);
      await hover(tester, _key('b'));
      expect(log, ['enter a 1', 'exit a', 'enter b 1']);
      expect(tester.binding.mouseTracker.mouseIsConnected, isTrue);
      expect(at, [tester.getCenter(_key('a')), tester.getCenter(_key('b'))]);
      // The frame is pumped: a widget that rebuilds on enter has rebuilt.
      expect(tester.widget<ColoredBox>(_key('litBox')).color, _Lit.off);
      await hover(tester, _key('lit'));
      expect(tester.widget<ColoredBox>(_key('litBox')).color, _Lit.on);
    });

    testWidgets(
      'adds device 1 at the finder\'s centre on a test\'s first call, before it moves it',
      (tester) async {
        final events = <PointerEvent>[];
        void route(PointerEvent event) {
          if (event.device == 1) events.add(event);
        }

        GestureBinding.instance.pointerRouter.addGlobalRoute(route);
        addTearDown(
          () => GestureBinding.instance.pointerRouter.removeGlobalRoute(route),
        );
        await pumpKit(tester, regions());
        await hover(tester, _key('a'));
        expect(
          [events.first.runtimeType, events.first.position],
          [PointerAddedEvent, tester.getCenter(_key('a'))],
        );
      },
    );

    // The tester's own mouse gestures are device 1 as well, and leave it
    // connected where they let go (1C-13's right click, then a hover).
    testWidgets(
      'moves the mouse that a click left, rather than adding it again',
      (tester) async {
        addTearDown(
          () => expect(tester.binding.mouseTracker.mouseIsConnected, isFalse),
        );
        await pumpKit(tester, regions());
        await tester.tapAt(
          tester.getCenter(_key('a')),
          kind: PointerDeviceKind.mouse,
        );
        expect(log, ['enter a 1']);
        await hover(tester, _key('b'));
        expect(log, ['enter a 1', 'exit a', 'enter b 1']);
        expect(at.last, tester.getCenter(_key('b')));
      },
    );

    testWidgets('keeps the one mouse across pumpKit calls', (tester) async {
      await pumpKit(tester, regions());
      await hover(tester, _key('a'));
      await pumpKit(tester, regions());
      expect(log, ['enter a 1', 'enter a 1'], reason: 'over the new tree');
      await hover(tester, _key('b'));
      expect(log.sublist(2), ['exit a', 'enter b 1']);
    });

    // One tester serves every variant of a test, and each run ends by taking
    // its mouse away.
    testWidgets('adds a mouse of its own to each variant of a test', (
      tester,
    ) async {
      addTearDown(
        () => expect(tester.binding.mouseTracker.mouseIsConnected, isFalse),
      );
      await pumpKit(tester, regions());
      await hover(tester, _key('a'));
      expect(log, ['enter a 1']);
    }, variant: ValueVariant<int>({1, 2}));
  });

  group('expectColor', () {
    test('accepts each channel within 1, in 0xAARRGGBB', () {
      expectColor(const Color(0xFF141414), 0xFF141414);
      expectColor(const Color(0xFF151313), 0xFF141414);
      expectColor(const Color(0xFE141415), 0xFF141414);
      expectColor(const Color(0x243DD68C), 0x243DD68C);
      expectColor(Colors.transparent, 0x00000000);
    });

    test('rejects a channel 2 off, and names the channel and both colours', () {
      for (final off in [
        0xFD141414,
        0xFF161414,
        0xFF141214,
        0xFF141416,
        0xFF000000,
      ]) {
        expect(
          () => expectColor(Color(off), 0xFF141414),
          throwsA(isA<TestFailure>()),
          reason: off.toRadixString(16),
        );
      }
      expect(
        () => expectColor(const Color(0xFF161414), 0xFF141414),
        throwsA(
          isA<TestFailure>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('red'),
              contains('0xFF161414'),
              contains('0xFF141414'),
            ),
          ),
        ),
      );
    });

    test('compares the colour as 8-bit channels', () {
      // 0.5 of 255 is 127.5, which Color rounds to 128.
      expectColor(Colors.white.withValues(alpha: 0.5), 0x80FFFFFF);
      expectColor(Colors.white.withValues(alpha: 0.5), 0x7FFFFFFF);
    });
  });

  // The kit gate's two motion helpers, which the kit's tests share (plan 3C,
  // Ruling 3C-67).
  group('controllersAtFullLength', () {
    testWidgets(
      'runs a controller at its full length while Reduce Motion is on, and lets the flag go when the test ends',
      (tester) async {
        // Tear-downs run last-in first-out, so this one runs after the
        // helper's own.
        addTearDown(() => expect(debugSemanticsDisableAnimations, isNull));
        await pumpKit(tester, _tenBySix, reduceMotion: true);
        // How far a 100 ms controller has gone 50 ms after it started.
        Future<double> halfway() async {
          final controller = AnimationController(
            vsync: tester,
            duration: const Duration(milliseconds: 100),
          );
          try {
            unawaited(controller.forward());
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
            return controller.value;
          } finally {
            // The tester checks for live tickers before the tear-downs run.
            controller.dispose();
          }
        }

        // Reduce Motion runs it at 5 % of its length: it is done already.
        expect(await halfway(), 1.0);
        controllersAtFullLength();
        expect(debugSemanticsDisableAnimations, isFalse);
        expect(await halfway(), closeTo(0.5, 0.01));
      },
    );
  });

  group('movingBoxes', () {
    testWidgets(
      'finds the boxes that move over the next five frames, and none on a page at rest',
      (tester) async {
        await pumpKit(tester, const Center(child: _tenBySix));
        expect(await movingBoxes(tester), isEmpty);
        // A box that slides 100 dp over a second.
        await pumpKit(
          tester,
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 100),
              duration: const Duration(seconds: 1),
              builder: (context, x, child) =>
                  Transform.translate(offset: Offset(x, 0), child: child),
              child: const SizedBox(
                key: ValueKey('slides'),
                width: 10,
                height: 6,
              ),
            ),
          ),
        );
        final before = tester.binding.clock.now();
        final moving = await movingBoxes(tester);
        expect(moving, contains(tester.renderObject(_key('slides'))));
        // Over five 16 ms frames of fake time.
        expect(
          tester.binding.clock.now().difference(before),
          const Duration(milliseconds: 80),
        );
      },
    );
  });
}

/// A widget with the focus ring's name and a `visible` field that is not the
/// focus ring: the probe finds the ring by its type, and the real one is
/// imported as `real`.
class NfFocusRing extends StatelessWidget {
  const NfFocusRing({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A box that changes colour while the mouse is over it, by `setState`.
class _Lit extends StatefulWidget {
  const _Lit();

  static const on = Color(0xFFFF0000), off = Color(0xFF0000FF);

  @override
  State<_Lit> createState() => _LitState();
}

class _LitState extends State<_Lit> {
  bool _over = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _over = true),
    onExit: (_) => setState(() => _over = false),
    child: SizedBox(
      key: const ValueKey('lit'),
      width: 100,
      height: 50,
      child: ColoredBox(
        key: const ValueKey('litBox'),
        color: _over ? _Lit.on : _Lit.off,
      ),
    ),
  );
}

/// A widget with a `visible` field that is not the ring.
class _LookAlike extends StatelessWidget {
  const _LookAlike({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) => _tenBySix;
}
