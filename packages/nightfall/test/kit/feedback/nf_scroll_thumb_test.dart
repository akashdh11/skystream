import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show OffsetLayer, RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/src/kit/feedback/nf_scroll_thumb.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show withSemantics;
import '../../support/probes.dart';

/// The box the lists are in, and the room that they leave the thumb at their
/// end. 100 lines of 20 are 2000 high, so a fifth of them shows.
const Size _box = Size(200, 400);
const double _room = 12;
const double _line = 20;

/// How far the thumb keeps from each end of the list, and how far it can go and
/// how long it is beside 100 lines.
const double _margin = 2;
const double _track = 400 - 2 * _margin;
const double _fifth = _track / 5;

/// [count] lines, each [line] high, scrolled by [controller].
ListView _lines(
  ScrollController controller, {
  int count = 100,
  double line = _line,
  ScrollPhysics? physics,
  void Function(int index)? onBuild,
}) => ListView.builder(
  controller: controller,
  physics: physics,
  padding: const EdgeInsetsDirectional.only(end: _room),
  itemExtent: line,
  itemCount: count,
  itemBuilder: (_, index) {
    onBuild?.call(index);
    return Text('Line $index');
  },
);

/// Pumps [list], and beside it its thumb in a strip [room] wide unless [thumb]
/// is false, in the middle of the window and inside [around] when it is given.
/// It gives the controller of the list.
Future<ScrollController> _pump(
  WidgetTester tester,
  Widget Function(ScrollController controller) list, {
  Widget Function(Widget child)? around,
  bool thumb = true,
  double room = _room,
  Size box = _box,
  FormFactorPreset preset = FormFactorPreset.desktop,
  TextDirection direction = TextDirection.ltr,
}) async {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  final child = thumb
      ? NfScrollThumb(
          controller: controller,
          room: room,
          child: list(controller),
        )
      : list(controller);
  await pumpKit(
    tester,
    Center(
      child: SizedBox.fromSize(size: box, child: around?.call(child) ?? child),
    ),
    preset: preset,
    direction: direction,
  );
  return controller;
}

Rect _listBox(WidgetTester tester) => tester.getRect(find.byType(ListView));

/// Checks that the last frame shows the thumb where its painter would draw it
/// now, or none where that would draw none. It is read from the pixels of that
/// frame, so a thumb that should have been drawn again, and was not, is seen.
Future<void> _expectShown(WidgetTester tester, {String? reason}) async {
  const scale = 4;
  final strip = find.byKey(const ValueKey('nf.scroll'));
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: strip, matching: find.byType(RepaintBoundary)).first,
  );
  final lit = (await tester.runAsync(() async {
    // The layer, and not the boundary, which gives no picture while it waits to
    // be painted once more.
    final image = await (boundary.debugLayer! as OffsetLayer).toImage(
      Offset.zero & boundary.size,
      pixelRatio: scale.toDouble(),
    );
    final pixels = (await image.toByteData())!;
    final (width, height) = (image.width, image.height);
    image.dispose();
    return [
      for (var y = 0; y < height; y++)
        if (pixels.getUint8((y * width + width ~/ 2) * 4 + 3) > 30) y / scale,
    ];
  }))!;
  final drawn = scrollThumb(tester)?.shift(-tester.getTopLeft(strip));
  expect(
    lit.isEmpty ? null : (lit.first, lit.last + 1 / scale),
    drawn == null
        ? isNull
        : isA<(double, double)>()
              .having((lit) => lit.$1, 'its top', closeTo(drawn.top, .5))
              .having((lit) => lit.$2, 'its end', closeTo(drawn.bottom, .5)),
    reason: reason,
  );
}

/// What a screen reader is told of everything on screen, node by node.
List<String> _said(WidgetTester tester) {
  final said = <String>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    said.add('"${data.label}" ${data.actions} ${data.flagsCollection}');
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return said;
}

/// The thumb of a long list (plan 6A, after the review of 6A-2).
void main() {
  group('scroll thumb: what it shows', () {
    for (final (preset, width) in [
      (FormFactorPreset.phonePortrait, 4.0),
      (FormFactorPreset.tabletLandscape, 4.0),
      (FormFactorPreset.desktop, 4.0),
      (FormFactorPreset.tv, 3.0),
    ]) {
      testWidgets(
        'it is as long as what shows is of the list, and lies where that is: '
        '$width wide, in the middle of its room · ${preset.name}',
        (tester) async {
          final list = await _pump(tester, _lines, preset: preset);
          final box = _listBox(tester);
          expect(box.size, _box);
          for (final (at, top) in const [
            (0.0, _margin),
            (800.0, _margin + (_track - _fifth) / 2),
            (1600.0, _margin + _track - _fifth),
          ]) {
            list.jumpTo(at);
            await tester.pump();
            expect(
              scrollThumb(tester),
              rectMoreOrLessEquals(
                Rect.fromLTWH(
                  box.right - _room / 2 - width / 2,
                  box.top + top,
                  width,
                  _fifth,
                ),
                epsilon: .01,
              ),
              reason: 'at $at',
            );
          }
          // Fully round, and white at 24 %.
          expect(
            find.byKey(const ValueKey('nf.scroll')),
            paints..something((method, arguments) {
              if (method != #drawRRect) return false;
              final shape = arguments[0] as RRect;
              expectColor((arguments[1] as Paint).color, 0x57FFFFFF);
              expect([
                shape.tlRadius,
                shape.trRadius,
                shape.blRadius,
                shape.brRadius,
              ], everyElement(Radius.circular(width / 2)));
              return true;
            }),
          );
        },
      );
    }

    testWidgets('right to left it lies on the left', (tester) async {
      await _pump(tester, _lines, direction: TextDirection.rtl);
      final thumb = scrollThumb(tester)!;
      expect(thumb.center.dx, _listBox(tester).left + _room / 2);
      expect(thumb.width, 4);
    });

    testWidgets(
      'in a narrow room it is narrower, and a dp of the room is free at each side of it',
      (tester) async {
        for (final (preset, room, width) in const [
          (FormFactorPreset.desktop, 6.0, 4.0),
          (FormFactorPreset.desktop, 5.0, 3.0),
          (FormFactorPreset.tv, 5.0, 3.0),
          (FormFactorPreset.tv, 4.0, 2.0),
        ]) {
          await _pump(tester, _lines, preset: preset, room: room);
          final thumb = scrollThumb(tester)!;
          final reason = '${preset.name}, $room';
          expect(thumb.width, width, reason: reason);
          expect(
            thumb.center.dx,
            _listBox(tester).right - room / 2,
            reason: reason,
          );
          expect(
            find.byKey(const ValueKey('nf.scroll')),
            paints..something((method, arguments) {
              if (method != #drawRRect) return false;
              final shape = arguments[0] as RRect;
              expect(shape.tlRadius, Radius.circular(width / 2));
              return true;
            }),
            reason: reason,
          );
        }
      },
    );

    testWidgets('there is none while all of the list shows, or with no list', (
      tester,
    ) async {
      for (final count in [0, 1, 19, 20]) {
        await _pump(tester, (list) => _lines(list, count: count));
        expect(scrollThumb(tester), isNull, reason: '$count lines');
        await _expectShown(tester, reason: '$count lines');
      }
      await _pump(tester, (list) => _lines(list, count: 21));
      expect(scrollThumb(tester), isNotNull);
      await _pump(tester, (_) => const SizedBox.expand());
      expect(scrollThumb(tester), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'beside thousands of lines it is long enough to see and to take, and still goes from end to end',
      (tester) async {
        final list = await _pump(tester, (list) => _lines(list, count: 9000));
        final box = _listBox(tester);
        for (final (at, top) in [
          (0.0, _margin),
          (list.position.maxScrollExtent, 400 - _margin - 32),
        ]) {
          list.jumpTo(at);
          await tester.pump();
          expect(
            [scrollThumb(tester)!.top - box.top, scrollThumb(tester)!.height],
            [moreOrLessEquals(top), 32],
          );
        }
        // In a window that is hardly there it leaves itself room to go.
        await _pump(tester, _lines, box: const Size(200, 40));
        expect(scrollThumb(tester)!.height, 18);
        for (final height in [4.0, 1.0, 0.0]) {
          await _pump(tester, _lines, box: Size(200, height));
          expect(scrollThumb(tester), isNull, reason: '$height');
          expect(tester.takeException(), isNull, reason: '$height');
        }
      },
    );

    testWidgets('it stays at the end that a list is pulled past', (
      tester,
    ) async {
      for (final (from, pull, top) in const [
        (0.0, 120.0, _margin),
        (1600.0, -120.0, _margin + _track - _fifth),
      ]) {
        final list = await _pump(
          tester,
          (list) => _lines(list, physics: const BouncingScrollPhysics()),
          preset: FormFactorPreset.phonePortrait,
        );
        list.jumpTo(from);
        await tester.pump();
        final finger = await tester.startGesture(_listBox(tester).center);
        await finger.moveBy(Offset(0, pull / 2));
        await finger.moveBy(Offset(0, pull / 2));
        await tester.pump();
        expect(list.position.outOfRange, isTrue);
        final thumb = scrollThumb(tester)!;
        expect(thumb.top - _listBox(tester).top, moreOrLessEquals(top));
        expect(thumb.height, moreOrLessEquals(_fifth));
        await finger.up();
      }
    });
  });

  group('scroll thumb: it follows the list', () {
    testWidgets(
      'from the first frame on, through a jump, a view that shrinks, lines that grow and a view that all of them fit',
      (tester) async {
        final shape = ValueNotifier((height: 400.0, line: _line));
        addTearDown(shape.dispose);
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpKit(
          tester,
          Align(
            alignment: Alignment.topCenter,
            child: ValueListenableBuilder(
              valueListenable: shape,
              builder: (_, shape, _) => SizedBox(
                width: 200,
                height: shape.height,
                child: NfScrollThumb(
                  controller: controller,
                  room: _room,
                  child: _lines(controller, count: 30, line: shape.line),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await _expectShown(tester, reason: 'the first frame');

        /// Checks the one frame that [change] makes, and gives how long the
        /// thumb is in it. No frame is waiting when it is made.
        Future<double?> after(String reason, VoidCallback change) async {
          await tester.pumpAndSettle();
          change();
          await tester.pump();
          await _expectShown(tester, reason: reason);
          return scrollThumb(tester)?.height;
        }

        await after('a jump', () => controller.jumpTo(150));
        final lower = await after(
          'a lower view',
          () => shape.value = (height: 250, line: 20),
        );
        expect(
          await after(
            'lines twice as high',
            () => shape.value = (height: 250, line: 40),
          ),
          moreOrLessEquals(lower! / 2),
        );
        expect(
          await after(
            'a view as high as the list',
            () => shape.value = (height: 600, line: 20),
          ),
          isNull,
        );
        expect(
          await after(
            'a lower view once more',
            () => shape.value = (height: 300, line: 20),
          ),
          isNotNull,
        );
      },
    );

    testWidgets(
      'when the list alone changes, with no scroll, in the frame after',
      (tester) async {
        late StateSetter change;
        var (count, line) = (10, _line);
        await _pump(
          tester,
          (list) => StatefulBuilder(
            builder: (_, setState) {
              change = setState;
              return _lines(list, count: count, line: line);
            },
          ),
        );
        expect(scrollThumb(tester), isNull);
        double? before;
        for (final lines in const [
          (100, 20.0),
          (100, 40.0),
          (15, 40.0),
          (10, 40.0),
        ]) {
          final reason = '$lines';
          change(() => (count, line) = lines);
          await tester.pump();
          expect(
            tester
                .renderObject(find.byKey(const ValueKey('nf.scroll')))
                .debugNeedsPaint,
            isTrue,
            reason: '$reason: it asks for no frame',
          );
          await tester.pump();
          await _expectShown(tester, reason: reason);
          expect(scrollThumb(tester)?.height, isNot(before), reason: reason);
          before = scrollThumb(tester)?.height;
        }
        expect(before, isNull);
      },
    );

    testWidgets('it is still: it does not fade, and asks for no frame', (
      tester,
    ) async {
      final list = await _pump(tester, _lines);
      list.jumpTo(300);
      await tester.pumpAndSettle();
      final thumb = scrollThumb(tester);
      expect(thumb, isNotNull);
      await tester.binding.delayed(const Duration(seconds: 10));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
      expect(scrollThumb(tester), thumb);
      await _expectShown(tester);
    });

    testWidgets('it builds no line, of a list of thousands', (tester) async {
      Future<List<int>> built({required bool thumb}) async {
        final built = <int>[];
        final list = await _pump(
          tester,
          (list) => _lines(list, count: 9000, onBuild: built.add),
          thumb: thumb,
        );
        list.jumpTo(90000);
        await tester.pumpAndSettle();
        if (thumb) expect(scrollThumb(tester), isNotNull);
        return built;
      }

      final plain = await built(thumb: false);
      expect(plain, hasLength(lessThan(200)));
      expect(await built(thumb: true), plain);
    });
  });

  group('scroll thumb: a pointer on it', () {
    /// How far the list goes for each dp that the thumb is dragged.
    const each = 1600 / (_track - _fifth);

    testWidgets(
      'a mouse drags it, and the list with it, up to its ends; the thumb stays under the pointer',
      (tester) async {
        for (final preset in [
          FormFactorPreset.desktop,
          FormFactorPreset.desktopNarrow,
        ]) {
          final list = await _pump(tester, _lines, preset: preset);
          final mouse = await tester.startGesture(
            scrollThumb(tester)!.center,
            kind: PointerDeviceKind.mouse,
          );
          for (final (move, at) in [
            (100.0, 100 * each),
            (50.0, 150 * each),
            // Past the end, and back: it waits there for the pointer.
            (400.0, 1600.0),
            (-400.0, 150 * each),
            (-900.0, 0.0),
            (900.0, 150 * each),
          ]) {
            await mouse.moveBy(Offset(0, move));
            await tester.pump();
            expect(list.offset, moreOrLessEquals(at), reason: '$move');
          }
          await mouse.up();
          await tester.pumpAndSettle();
          expect(list.offset, moreOrLessEquals(150 * each));
        }
      },
    );

    testWidgets(
      'a mouse that is pressed on it stops a list that still flies, and drags it on from there',
      (tester) async {
        final list = await _pump(tester, _lines);
        await tester.fling(find.byType(ListView), const Offset(0, -150), 2000);
        await tester.pump(const Duration(milliseconds: 50));
        final mouse = await tester.startGesture(
          scrollThumb(tester)!.center,
          kind: PointerDeviceKind.mouse,
        );
        final at = list.offset;
        expect(at, inExclusiveRange(100, 1000));
        await tester.pump(const Duration(milliseconds: 150));
        expect(list.offset, at);
        await mouse.moveBy(const Offset(0, 2));
        await tester.pump();
        expect(list.offset, moreOrLessEquals(at + 2 * each));
        await mouse.up();
      },
    );

    testWidgets(
      'the mouse takes it anywhere in its room, and over or under it brings its nearer end along',
      (tester) async {
        for (final direction in TextDirection.values) {
          final list = await _pump(tester, _lines, direction: direction);
          Future<void> drag(Offset from, double by) async {
            final mouse = await tester.startGesture(
              from,
              kind: PointerDeviceKind.mouse,
            );
            await mouse.moveBy(Offset(0, by));
            await mouse.up();
            await tester.pumpAndSettle();
          }

          final box = _listBox(tester);
          final edge = direction == TextDirection.ltr
              ? box.right - .5
              : box.left + .5;
          await drag(Offset(edge, scrollThumb(tester)!.center.dy), 100);
          expect(list.offset, moreOrLessEquals(100 * each));
          // Under it: its end comes to where the pointer goes.
          await drag(Offset(edge, box.top + 300), 20);
          expect(scrollThumb(tester)!.bottom, moreOrLessEquals(box.top + 320));
          // Over it: its top does.
          await drag(Offset(edge, box.top + 120), -20);
          expect(scrollThumb(tester)!.top, moreOrLessEquals(box.top + 100));
        }
      },
    );

    testWidgets(
      'a finger scrolls the list there as it does anywhere, and a mouse on a TV moves nothing',
      (tester) async {
        for (final (preset, kind, at) in const [
          (FormFactorPreset.phonePortrait, PointerDeviceKind.touch, 460.0),
          (FormFactorPreset.desktop, PointerDeviceKind.touch, 460.0),
          (FormFactorPreset.tabletLandscape, PointerDeviceKind.stylus, 460.0),
          (FormFactorPreset.tv, PointerDeviceKind.mouse, 400.0),
          (FormFactorPreset.tv, PointerDeviceKind.touch, 460.0),
        ]) {
          final list = await _pump(tester, _lines, preset: preset);
          list.jumpTo(400);
          await tester.pump();
          await tester.dragFrom(
            scrollThumb(tester)!.center,
            const Offset(0, -80),
            kind: kind,
            touchSlopY: 20,
          );
          await tester.pumpAndSettle();
          expect(
            list.offset,
            moreOrLessEquals(at, epsilon: 21),
            reason: '${preset.name}, ${kind.name}',
          );
        }
      },
    );

    testWidgets(
      'in something that a mouse drags too, as in a sheet, it takes the whole drag, and leaves it alone while there is no thumb',
      (tester) async {
        for (final count in [100, 20]) {
          var around = 0.0;
          final list = await _pump(
            tester,
            (list) => _lines(list, count: count),
            around: (child) => GestureDetector(
              onVerticalDragUpdate: (details) => around += details.delta.dy,
              child: child,
            ),
          );
          final box = _listBox(tester);
          final mouse = await tester.startGesture(
            Offset(box.right - _room / 2, box.top + 40),
            kind: PointerDeviceKind.mouse,
          );
          await mouse.moveBy(const Offset(0, 50));
          await mouse.moveBy(const Offset(0, 50));
          await mouse.up();
          expect(
            [list.offset, around],
            count == 100
                ? [moreOrLessEquals(100 * each), 0]
                : [0, greaterThan(0)],
            reason: '$count lines',
          );
        }
      },
    );

    testWidgets('what scrolls inside a line of the list changes nothing', (
      tester,
    ) async {
      late StateSetter change;
      var inside = 2 * _line;
      final list = await _pump(
        tester,
        (list) => ListView.builder(
          controller: list,
          padding: const EdgeInsetsDirectional.only(end: _room),
          itemExtent: _line,
          itemCount: 100,
          itemBuilder: (_, _) => StatefulBuilder(
            builder: (_, setState) {
              change = setState;
              return SingleChildScrollView(child: SizedBox(height: inside));
            },
          ),
        ),
      );
      // What is in one line comes to fit it.
      change(() => inside = _line);
      await tester.pumpAndSettle();
      await tester.dragFrom(
        scrollThumb(tester)!.center,
        const Offset(0, 50),
        kind: PointerDeviceKind.mouse,
      );
      expect(list.offset, moreOrLessEquals(50 * each));
    });

    testWidgets('the wheel over it scrolls the list', (tester) async {
      final list = await _pump(tester, _lines);
      final wheel = TestPointer(7, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(wheel.hover(scrollThumb(tester)!.center));
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 300)));
      await tester.pumpAndSettle();
      expect(list.offset, 300);
    });

    testWidgets(
      'the bar that a desktop puts on every list is off in its list, and what else the app scrolls by stays',
      (tester) async {
        final bar = find.byWidgetPredicate(
          (widget) => widget is Scrollbar || widget is RawScrollbar,
        );
        await _pump(tester, _lines, thumb: false);
        expect(bar, findsWidgets);
        final behavior = ScrollConfiguration.of(
          tester.element(find.byType(ListView)),
        );
        await _pump(tester, _lines);
        expect(bar, findsNothing);
        final element = tester.element(find.byType(ListView));
        final inside = ScrollConfiguration.of(element);
        expect(
          inside.getScrollPhysics(element).toString(),
          behavior.getScrollPhysics(element).toString(),
        );
        expect(inside.dragDevices, behavior.dragDevices);
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  testWidgets('it is no focus stop and says nothing to a screen reader', (
    tester,
  ) async {
    await withSemantics(tester, () async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        await _pump(tester, _lines, preset: preset, thumb: false);
        final said = _said(tester);
        final nodes = FocusManager.instance.rootScope.descendants.length;
        expect(said.join(), contains('Line 3'));
        await _pump(tester, _lines, preset: preset);
        expect(scrollThumb(tester), isNotNull);
        expect(_said(tester), said, reason: preset.name);
        expect(
          FocusManager.instance.rootScope.descendants.length,
          nodes,
          reason: preset.name,
        );
      }
    });
  });
}
