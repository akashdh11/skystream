import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show withSemantics;
import '../../support/probes.dart';

/// How wide the sliders of these tests are: the thumb's middle runs over 280 of
/// it, from 10 to 290.
const double _width = 300;

/// Who a slider belongs to: it holds the value, and what it was told.
class _Owner {
  _Owner(
    int value, {
    this.min = 0,
    this.max = 100,
    this.step = 10,
    this.takes = true,
  }) : value = ValueNotifier<int>(value) {
    addTearDown(this.value.dispose);
  }

  final ValueNotifier<int> value;
  final int min;
  final int max;
  final int step;

  /// Whether it takes what it is told, or leaves the value as it is.
  final bool takes;

  final List<int> told = [];

  Widget slider({String stop = 'slider', int? order, bool autofocus = false}) =>
      ValueListenableBuilder(
        valueListenable: value,
        builder: (_, now, _) => NfSlider(
          value: now,
          min: min,
          max: max,
          step: step,
          onChanged: (next) {
            told.add(next);
            if (takes) value.value = next;
          },
          label: 'Opacity',
          describe: (value) => '$value %',
          autofocus: autofocus,
          stopId: stop,
          order: order,
        ),
      );
}

Widget _box(Widget child) => Center(
  child: SizedBox(width: _width, child: child),
);

final Finder _slider = find.byType(NfSlider);

/// The box of the thumb at rest, wherever it stands.
final Finder _thumb = find.byKey(const ValueKey<String>('slider.thumb'));

/// The point of the slider that stands for [part] of its range, counted from
/// the left.
Offset _at(WidgetTester tester, double part) {
  final box = tester.getRect(_slider);
  return Offset(box.left + 10 + part * (_width - 20), box.center.dy);
}

/// What the slider paints: the radii of its circles, first to last.
List<(double, int)> _circles(WidgetTester tester) {
  final circles = <(double, int)>[];
  expect(
    find.descendant(of: _slider, matching: find.byType(CustomPaint)).first,
    paints..everything((method, arguments) {
      if (method == #drawCircle) {
        circles.add((
          arguments[1] as double,
          (arguments[2] as Paint).color.toARGB32(),
        ));
      }
      return true;
    }),
  );
  return circles;
}

/// How far across the thumb is, which is painted last.
double _across(WidgetTester tester) => _circles(tester).last.$1 * 2;

/// The kit's slider (plan 6B §5, Rulings 6B-R3 and R4; KC-SLIDERS).
void main() {
  group('how it looks (plan 6B §5)', () {
    testWidgets('a track of 4, filled to the thumb of 20, in a box of 48', (
      tester,
    ) async {
      await pumpKit(tester, _box(_Owner(50).slider()));
      final box = tester.getRect(_slider);
      expect(box.size, const Size(_width, 48));
      expect(tester.getSize(_thumb), const Size.square(20));
      expect(tester.getCenter(_thumb), box.center);
      expect(
        find.descendant(of: _slider, matching: find.byType(CustomPaint)).first,
        paints
          ..rrect(
            rrect: RRect.fromLTRBR(0, 22, 300, 26, const Radius.circular(2)),
            color: const Color(0x29FFFFFF),
          )
          ..rrect(
            rrect: RRect.fromLTRBR(0, 22, 150, 26, const Radius.circular(2)),
            color: const NfColors().accent,
          ),
      );
      expect(_circles(tester).last, (10, 0xFFF5F5F5));
    });

    testWidgets('right to left the filled part and the thumb are painted from '
        'the right', (tester) async {
      for (final (direction, thumb, from, to) in [
        (TextDirection.ltr, 94.0, 0.0, 94.0),
        (TextDirection.rtl, 206.0, 206.0, 300.0),
      ]) {
        // By fives, so that no dot is painted before the thumb.
        await pumpKit(
          tester,
          _box(_Owner(30, step: 5).slider()),
          direction: direction,
        );
        expect(
          find
              .descendant(of: _slider, matching: find.byType(CustomPaint))
              .first,
          paints
            ..rrect()
            ..rrect(
              rrect: RRect.fromLTRBR(
                from,
                22,
                to,
                26,
                const Radius.circular(2),
              ),
              color: const NfColors().accent,
            )
            ..circle(x: thumb, y: 24, radius: 10),
          reason: '$direction',
        );
        expect(
          tester.getCenter(_thumb).dx - tester.getRect(_slider).left,
          thumb,
          reason: 'the ring goes round what is painted',
        );
      }
    });

    testWidgets('at each end the thumb lies in the box, to its very edge', (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        final owner = _Owner(0);
        await pumpKit(tester, _box(owner.slider()), direction: direction);
        final box = tester.getRect(_slider);
        final ltr = direction == TextDirection.ltr;
        Rect thumb() => tester.getRect(_thumb);
        expect(ltr ? thumb().left : thumb().right, ltr ? box.left : box.right);
        owner.value.value = 100;
        await tester.pumpAndSettle();
        expect(ltr ? thumb().right : thumb().left, ltr ? box.right : box.left);
      }
    });

    testWidgets('a dot at each step where there are twelve or fewer', (
      tester,
    ) async {
      for (final (steps, dots) in [(4, 5), (12, 13), (13, 0), (70, 0)]) {
        await pumpKit(
          tester,
          _box(_Owner(0, max: steps * 5, step: 5).slider()),
        );
        expect(
          _circles(tester).where((circle) => circle.$1 == 1),
          hasLength(dots),
          reason: '$steps steps',
        );
      }
    });

    testWidgets('a mouse over it makes the thumb 24, in a halo of 8 %', (
      tester,
    ) async {
      await pumpKit(
        tester,
        _box(_Owner(50).slider()),
        preset: FormFactorPreset.desktop,
      );
      expect(_across(tester), 20);
      await hover(tester, _slider);
      await tester.pumpAndSettle();
      expect(_across(tester), 24);
      expect(_circles(tester), contains((20.0, 0x14F5F5F5)));
    });

    testWidgets('and so does a finger, for as long as it drags', (
      tester,
    ) async {
      await pumpKit(tester, _box(_Owner(50).slider()));
      final finger = await tester.startGesture(tester.getCenter(_thumb));
      await finger.moveBy(const Offset(30, 0));
      await tester.pumpAndSettle();
      expect(_across(tester), 24);
      await finger.up();
      await tester.pumpAndSettle();
      expect(_across(tester), 20);
    });
  });

  group('a tap', () {
    testWidgets('on the track goes to the step that is nearest, told once', (
      tester,
    ) async {
      final owner = _Owner(20);
      await pumpKit(tester, _box(owner.slider()));
      final finger = await tester.startGesture(_at(tester, .68));
      await tester.pump(const Duration(milliseconds: 300));
      expect(owner.told, isEmpty, reason: 'a finger that rests may scroll yet');
      await finger.up();
      await tester.pumpAndSettle();
      expect(owner.told, [70]);
      expect(tester.getCenter(_thumb), _at(tester, .7));
    });

    testWidgets('on the thumb changes nothing, a value between steps neither', (
      tester,
    ) async {
      final owner = _Owner(35);
      await pumpKit(tester, _box(owner.slider()));
      for (final aside in [-9.0, 0.0, 9.0]) {
        await tester.tapAt(tester.getCenter(_thumb) + Offset(aside, 0));
        await tester.pump();
      }
      expect(owner.told, isEmpty);
    });

    testWidgets('right to left it counts from the right', (tester) async {
      final owner = _Owner(20);
      await pumpKit(tester, _box(owner.slider()), direction: TextDirection.rtl);
      await tester.tapAt(_at(tester, .1));
      await tester.pumpAndSettle();
      expect(owner.told, [90]);
      expect(tester.getCenter(_thumb), _at(tester, .1));
    });
  });

  group('a drag', () {
    /// Drags from the thumb by [by], a point at a time, and lets go.
    Future<void> drag(
      WidgetTester tester,
      double by, {
      Offset aside = Offset.zero,
      VoidCallback? beforeUp,
    }) async {
      final finger = await tester.startGesture(
        tester.getCenter(_thumb) + aside,
      );
      for (var moved = 0; moved < by.abs(); moved++) {
        await finger.moveBy(Offset(by.sign, 0));
        await tester.pump(const Duration(milliseconds: 4));
      }
      beforeUp?.call();
      await finger.up();
      await tester.pumpAndSettle();
    }

    testWidgets('tells once a step, and nothing more once it is over', (
      tester,
    ) async {
      final owner = _Owner(20);
      await pumpKit(tester, _box(owner.slider()));
      await drag(tester, 90, beforeUp: () => expect(owner.told, [30, 40, 50]));
      expect(owner.told, [30, 40, 50]);
      expect(owner.value.value, 50);
    });

    testWidgets('tells once a step an owner that is slow to take it, too', (
      tester,
    ) async {
      final owner = _Owner(20, takes: false);
      await pumpKit(tester, _box(owner.slider()));
      await drag(tester, 90);
      expect(owner.told, [30, 40, 50]);
      // It shows what its owner says.
      expect(tester.getCenter(_thumb), _at(tester, .2));
      owner.told.clear();
      // And the next one starts from there.
      await tabTo(tester, 'slider');
      await press(tester, 'R');
      expect(owner.told, [30]);
    });

    testWidgets('stops at the ends, and turns round there at once', (
      tester,
    ) async {
      final owner = _Owner(80);
      await pumpKit(tester, _box(owner.slider()));
      final finger = await tester.startGesture(tester.getCenter(_thumb));
      await finger.moveBy(const Offset(200, 0));
      await tester.pump();
      expect(owner.told, [100]);
      await finger.moveTo(_at(tester, .9));
      await tester.pump();
      expect(owner.told, [100, 90]);
      await finger.moveBy(const Offset(-400, 0));
      await finger.up();
      expect(owner.told, [100, 90, 0]);
    });

    testWidgets('of the thumb by its edge does not make it jump', (
      tester,
    ) async {
      // 70 steps of 4 dp: a jump to the finger would be two of them.
      final owner = _Owner(40, min: 10, max: 80, step: 1);
      await pumpKit(tester, _box(owner.slider()));
      final mouse = await tester.startGesture(
        tester.getCenter(_thumb) + const Offset(9, 0),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(const Offset(4, 0));
      await tester.pump();
      expect(owner.told, [41]);
      await mouse.up();
    });

    testWidgets('right to left is mirrored', (tester) async {
      final owner = _Owner(20);
      await pumpKit(tester, _box(owner.slider()), direction: TextDirection.rtl);
      await drag(tester, -60);
      expect(owner.told, [30, 40]);
    });

    testWidgets('up or down that starts on it scrolls the list, and a finger '
        'that rested before it does too', (tester) async {
      final owner = _Owner(20);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await pumpKit(
        tester,
        ListView(
          controller: scroll,
          children: [
            const SizedBox(height: 300),
            _box(owner.slider()),
            const SizedBox(height: 2000),
          ],
        ),
      );
      for (final rest in [Duration.zero, const Duration(milliseconds: 400)]) {
        final before = scroll.offset;
        final finger = await tester.startGesture(_at(tester, .8));
        await tester.pump(rest);
        for (var i = 0; i < 10; i++) {
          await finger.moveBy(const Offset(1, -10));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await tester.pumpAndSettle();
        expect(scroll.offset, greaterThan(before + 50), reason: '$rest');
        expect(owner.told, isEmpty, reason: '$rest');
      }
    });
  });

  group('its keys (plan 6B §5)', () {
    Future<_Owner> focused(
      WidgetTester tester,
      int value, {
      int min = 0,
      int max = 100,
      int step = 10,
      FormFactorPreset preset = FormFactorPreset.desktop,
      TextDirection direction = TextDirection.ltr,
    }) async {
      final owner = _Owner(value, min: min, max: max, step: step);
      await pumpKit(
        tester,
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const TestStop('above'),
            Row(
              children: [
                const TestStop('before'),
                Expanded(child: owner.slider()),
                const TestStop('after'),
              ],
            ),
            const TestStop('below'),
          ],
        ),
        preset: preset,
        direction: direction,
      );
      stopNode('slider')!.requestFocus();
      await tester.pumpAndSettle();
      return owner;
    }

    testWidgets('the arrows go a step, the page keys a tenth, Home and End to '
        'the ends, which hold', (tester) async {
      final owner = await focused(tester, 22, min: 10, max: 80, step: 1);
      Future<void> send(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }

      await send(LogicalKeyboardKey.arrowRight);
      await send(LogicalKeyboardKey.arrowLeft);
      await send(LogicalKeyboardKey.pageUp);
      await send(LogicalKeyboardKey.pageDown);
      await send(LogicalKeyboardKey.end);
      expect(owner.told, [23, 22, 29, 22, 80]);
      owner.told.clear();
      await send(LogicalKeyboardKey.arrowRight);
      await send(LogicalKeyboardKey.pageUp);
      expectFocus('slider');
      await send(LogicalKeyboardKey.home);
      await send(LogicalKeyboardKey.arrowLeft);
      await send(LogicalKeyboardKey.home);
      expect(owner.told, [10]);
      expectFocus('slider');
    });

    testWidgets('a tenth of few steps is one step', (tester) async {
      final owner = await focused(tester, 1, min: 1, max: 5, step: 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      expect(owner.told, [2]);
    });

    testWidgets('a held arrow tells each step once, and two presses in one '
        'frame are two steps', (tester) async {
      final owner = await focused(tester, 0);
      await hold(tester, 'R', repeats: 3);
      expect(owner.told, [10, 20, 30, 40]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(owner.told, [10, 20, 30, 40, 50, 60]);
    });

    testWidgets('an arrow that was held to get here changes nothing until it '
        'goes down again', (tester) async {
      final owner = _Owner(50);
      await pumpKit(
        tester,
        Row(
          children: [
            const TestStop('before'),
            Expanded(child: owner.slider()),
          ],
        ),
        preset: FormFactorPreset.desktop,
      );
      stopNode('before')!.requestFocus();
      await tester.pumpAndSettle();
      await hold(tester, 'R', repeats: 3);
      expectFocus('slider');
      expect(owner.told, isEmpty);
      await hold(tester, 'R', repeats: 2);
      expect(owner.told, hasLength(greaterThan(1)));
    });

    testWidgets('Home and End go to an end from past it, and never the wrong '
        'way', (tester) async {
      final owner = _Owner(140);
      await pumpKit(
        tester,
        _box(owner.slider()),
        preset: FormFactorPreset.desktop,
      );
      stopNode('slider')!.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(owner.told, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      expect(owner.told, [0]);
    });

    testWidgets('from between two steps to the one that way', (tester) async {
      final owner = await focused(tester, 35);
      await press(tester, 'R');
      expect(owner.told, [40]);
      owner.value.value = 35;
      await tester.pump();
      await press(tester, 'L');
      expect(owner.told, [40, 30]);
      // A stored value past an end never moves the wrong way.
      owner.value.value = 140;
      owner.told.clear();
      await tester.pump();
      await press(tester, 'R');
      expect(owner.told, isEmpty);
      await press(tester, 'L');
      expect(owner.told, [100]);
    });

    testWidgets('right to left the arrows are mirrored, Home and End are not', (
      tester,
    ) async {
      final owner = await focused(tester, 50, direction: TextDirection.rtl);
      await press(tester, 'L R R');
      expect(owner.told, [60, 50, 40]);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      expect(owner.told, [60, 50, 40, 100, 0]);
    });

    testWidgets('up, down and Tab leave it, and a shortcut is not its own', (
      tester,
    ) async {
      final owner = await focused(tester, 50);
      for (final (key, to) in [('U', 'above'), ('D', 'below')]) {
        await press(tester, key);
        expectFocus(to);
        stopNode('slider')!.requestFocus();
        await tester.pump();
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focusedStopId(), isNot('slider'));
      expect(owner.told, isEmpty);
    });

    testWidgets('the ring is on the thumb, for keys alone', (tester) async {
      final owner = _Owner(50);
      await pumpKit(tester, _box(owner.slider()));
      await tester.tapAt(_at(tester, .8));
      stopNode('slider')!.requestFocus();
      await tester.pumpAndSettle();
      expect(ringVisible(tester, _slider), isFalse);
      await press(tester, 'R');
      expect(ringVisible(tester, _thumb), isTrue);
      await tester.tapAt(_at(tester, .2));
      await tester.pumpAndSettle();
      expect(ringVisible(tester, _slider), isFalse);
    });

    testWidgets('it has the focus from the start when it is asked to', (
      tester,
    ) async {
      final owner = _Owner(50);
      await pumpKit(tester, _box(owner.slider(autofocus: true)));
      await tester.pump();
      expectFocus('slider');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(owner.told, [60]);
    });

    testWidgets('a TV shows the ring at once, and its arrows work', (
      tester,
    ) async {
      final owner = await focused(tester, 50, preset: FormFactorPreset.tv);
      expect(ringVisible(tester, _thumb), isTrue);
      await press(tester, 'R');
      expect(owner.told, [60]);
      expectFocus('slider');
    });
  });

  testWidgets('a screen reader hears a slider and no button: its name, its '
      'value and those beside it, in words', (tester) async {
    await withSemantics(tester, () async {
      final owner = _Owner(35);
      await pumpKit(
        tester,
        _box(owner.slider()),
        preset: FormFactorPreset.desktop,
      );
      final node = tester.getSemantics(_slider);
      expect(
        node,
        isSemantics(
          label: 'Opacity',
          value: '35 %',
          increasedValue: '40 %',
          decreasedValue: '30 %',
          isSlider: true,
          isButton: false,
          isFocusable: true,
          hasIncreaseAction: true,
          hasDecreaseAction: true,
          hasTapAction: false,
          hasScrollLeftAction: false,
          hasScrollRightAction: false,
        ),
      );
      final owned = tester.binding.renderViews.first.owner!.semanticsOwner!;
      owned.performAction(node.id, SemanticsAction.increase);
      await tester.pump();
      owned.performAction(node.id, SemanticsAction.decrease);
      await tester.pump();
      expect(owner.told, [40, 30]);
      // At an end it offers no way on.
      for (final (value, on, back) in [(100, false, true), (0, true, false)]) {
        owner.value.value = value;
        await tester.pump();
        expect(
          tester.getSemantics(_slider),
          isSemantics(
            value: '$value %',
            isSlider: true,
            hasIncreaseAction: on,
            hasDecreaseAction: back,
          ),
        );
      }
    });
  });

  group('frames', () {
    testWidgets('a tap slides the thumb, not under Reduce Motion, and at rest '
        'it asks for none', (tester) async {
      for (final reduced in [false, true]) {
        final owner = _Owner(0);
        await pumpKit(tester, _box(owner.slider()), reduceMotion: reduced);
        await tester.tapAt(_at(tester, 1));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getCenter(_thumb) == _at(tester, 1),
          reduced,
          reason: 'Reduce Motion: $reduced',
        );
        await tester.pumpAndSettle();
        expect(tester.getCenter(_thumb), _at(tester, 1));
        await tabTo(tester, 'slider');
        await tester.pumpAndSettle();
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });

    testWidgets('under a finger the thumb is at its step in the same frame', (
      tester,
    ) async {
      await pumpKit(tester, _box(_Owner(50).slider()));
      final finger = await tester.startGesture(tester.getCenter(_thumb));
      await finger.moveTo(_at(tester, .8));
      await tester.pump();
      expect(tester.getCenter(_thumb), _at(tester, .8));
      await finger.up();
    });
  });

  kitGolden(
    'nf_slider',
    () => const _SliderSheet(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ],
  );
}

/// The golden's sheet, top to bottom: at the lowest value, at the highest,
/// between two steps, with a dot at each step, with a mouse over it, and with
/// the focus.
class _SliderSheet extends StatefulWidget {
  const _SliderSheet();

  @override
  State<_SliderSheet> createState() => _SliderSheetState();
}

class _SliderSheetState extends State<_SliderSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _drive());
  }

  void _drive() {
    if (!mounted) return;
    final over = stopNode('hovered')!.rect.center;
    final mouse = TestPointer(903, PointerDeviceKind.mouse, 903);
    final pointers = GestureBinding.instance
      ..handlePointerEvent(mouse.addPointer(location: over))
      ..handlePointerEvent(mouse.hover(over));
    addTearDown(() => pointers.handlePointerEvent(mouse.removePointer()));
    InputModalityScope.revealFocus(context);
    stopNode('focused')!.requestFocus();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.nf.colors.sheet,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (stop, value, step) in const [
              ('lowest', 10, 1),
              ('highest', 80, 1),
              ('between', 35, 10),
              ('dots', 50, 10),
              ('hovered', 30, 1),
              ('focused', 60, 10),
            ])
              NfSlider(
                value: value,
                min: 10,
                max: 80,
                step: step,
                onChanged: (_) {},
                label: stop,
                describe: (value) => '$value',
                stopId: stop,
              ),
          ],
        ),
      ),
    ),
  );
}
