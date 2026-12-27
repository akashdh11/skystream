import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderBox, RenderObject, RenderProxyBox, TextBaseline;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfTokens;
import 'package:nightfall/src/kit/interaction/nf_touch_target.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const Key _child = ValueKey<String>('child');

/// A surface [height] high, whose own width is [childWidth] (null for as wide
/// as it is let be), in a touch target of [target], in a host that gives
/// [host]. The host is at the top left of the window, so every size is the
/// size of what it holds.
Future<void> _pump(
  WidgetTester tester, {
  required BoxConstraints host,
  double? childWidth,
  double height = 32,
  double? width,
  double target = 48,
}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: host,
        child: NfTouchTarget(
          height: height,
          width: width,
          target: target,
          child: SizedBox(
            width: childWidth,
            child: const ColoredBox(key: _child, color: Color(0xFF232323)),
          ),
        ),
      ),
    ),
  ),
);

/// The box, the surface in it, and how far the surface lies from the box's
/// top and left.
({Size box, Size surface, Offset offset}) _read(WidgetTester tester) {
  final box = tester.getRect(find.byType(NfTouchTarget));
  final surface = tester.getRect(find.byKey(_child));
  return (
    box: box.size,
    surface: surface.size,
    offset: surface.topLeft - box.topLeft,
  );
}

void main() {
  group('NfTouchTarget', () {
    testWidgets(
      'the box is as tall as its host lets it be, up to 48, and the surface keeps its height and lies in the middle of it (1C Ruling 73)',
      (tester) async {
        // [maxHeight, tight height] of the host, then the box's height, and the
        // surface's offset from the box's top.
        for (final (maxHeight, tightHeight, box, offset) in [
          (double.infinity, null, 48.0, 8.0),
          (100.0, null, 48.0, 8.0),
          (48.0, null, 48.0, 8.0),
          (44.0, null, 44.0, 6.0),
          (40.0, null, 40.0, 4.0),
          (32.0, null, 32.0, 0.0),
          // A host that gives less than the surface's own height does not
          // squash it: the box is the host's, and the surface overflows it
          // evenly.
          (20.0, null, 20.0, -6.0),
          // A tight host gives the box its size, and the surface still keeps its
          // own.
          (64.0, 64.0, 64.0, 16.0),
          (32.0, 32.0, 32.0, 0.0),
          (40.0, 40.0, 40.0, 4.0),
        ]) {
          await _pump(
            tester,
            host: BoxConstraints(
              maxHeight: maxHeight,
              minHeight: tightHeight ?? 0,
              maxWidth: 300,
            ),
            childWidth: 100,
          );
          final seen = _read(tester);
          final reason = 'host $maxHeight tight $tightHeight';
          expect(
            [seen.box.height, seen.surface.height, seen.offset.dy],
            [box, 32, offset],
            reason: reason,
          );
          expect(tester.takeException(), isNull, reason: reason);
        }
      },
    );

    testWidgets(
      'a surface that is under 48 dp wide is widened to 48, a wider one keeps its width, a tight width is filled, and a host under 48 gives what it can',
      (tester) async {
        // [host width: min, max], the child's own width, the box's width.
        for (final (min, max, own, box) in [
          (0.0, 300.0, 20.0, 48.0),
          (0.0, 300.0, 47.0, 48.0),
          (0.0, 300.0, 48.0, 48.0),
          (0.0, 300.0, 100.0, 100.0),
          (0.0, double.infinity, 20.0, 48.0),
          (0.0, double.infinity, 100.0, 100.0),
          // A tight width is the box's, and the surface fills it.
          (200.0, 200.0, 20.0, 200.0),
          (200.0, 200.0, 300.0, 200.0),
          // A host narrower than the target: what it allows.
          (0.0, 40.0, 20.0, 40.0),
          (30.0, 30.0, 100.0, 30.0),
          // A host that wants more than 48 is given it.
          (80.0, 300.0, 20.0, 80.0),
        ]) {
          await _pump(
            tester,
            host: BoxConstraints(minWidth: min, maxWidth: max),
            childWidth: own,
          );
          final seen = _read(tester);
          final reason = 'host $min to $max, own $own';
          // The surface is as wide as the box, so that the ink and the ring,
          // which follow the surface, need no room at the sides.
          expect(
            [seen.box.width, seen.surface.width, seen.offset.dx],
            [box, box, 0],
            reason: reason,
          );
        }
      },
    );

    testWidgets(
      'a surface taller than the target has a box as tall as itself, and a bigger target than 48 is kept',
      (tester) async {
        await _pump(
          tester,
          host: const BoxConstraints(maxWidth: 300),
          childWidth: 100,
          height: 52,
        );
        expect(_read(tester).box.height, 52);
        await _pump(
          tester,
          host: const BoxConstraints(maxWidth: 300),
          childWidth: 100,
          height: 32,
          target: 56,
        );
        expect([_read(tester).box.height, _read(tester).offset.dy], [56, 12]);
        // A change of its height or its target is laid out again.
        await _pump(
          tester,
          host: const BoxConstraints(maxWidth: 300),
          childWidth: 100,
          height: 28,
          target: 48,
        );
        expect(
          [
            _read(tester).box.height,
            _read(tester).surface.height,
            _read(tester).offset.dy,
          ],
          [48, 28, 10],
        );
      },
    );

    testWidgets(
      'a new height alone, and a new target alone, lay the box out again (1C-9 review)',
      (tester) async {
        const host = BoxConstraints(maxWidth: 300);
        await _pump(tester, host: host, height: 32, target: 48);
        expect(
          [_read(tester).box.height, _read(tester).surface.height],
          [48, 32],
        );
        // The height alone changes: the surface is laid out at its new height
        // in the same box.
        await _pump(tester, host: host, height: 40, target: 48);
        expect(
          [
            _read(tester).box.height,
            _read(tester).surface.height,
            _read(tester).offset.dy,
          ],
          [48, 40, 4],
        );
        // The target alone changes: the box takes the new target.
        await _pump(tester, host: host, height: 40, target: 56);
        expect(
          [
            _read(tester).box.height,
            _read(tester).surface.height,
            _read(tester).offset.dy,
          ],
          [56, 40, 8],
        );
      },
    );

    testWidgets(
      'its intrinsic sizes and its dry layout say what its layout does',
      (tester) async {
        Future<RenderBox> pump(BoxConstraints host, double childWidth) async {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: host,
                  child: NfTouchTarget(
                    height: 32,
                    target: 48,
                    child: SizedBox(width: childWidth),
                  ),
                ),
              ),
            ),
          );
          return tester.renderObject<RenderBox>(find.byType(NfTouchTarget));
        }

        for (final (childWidth, width) in [(20.0, 48.0), (100.0, 100.0)]) {
          var box = await pump(const BoxConstraints(maxWidth: 300), childWidth);
          // What is in it is under the target's width, or not; and a box that is
          // let be as tall as it likes is 48 dp high.
          expect(
            [
              box.getMinIntrinsicWidth(32),
              box.getMaxIntrinsicWidth(32),
              box.getMinIntrinsicHeight(100),
              box.getMaxIntrinsicHeight(100),
            ],
            [width, width, 48, 48],
            reason: 'a child of $childWidth',
          );
          // Dry, it says the size it takes in a given host.
          for (final host in [
            const BoxConstraints(maxWidth: 300),
            const BoxConstraints(maxWidth: 300, maxHeight: 40),
            const BoxConstraints(maxWidth: 300, maxHeight: 32),
            const BoxConstraints.tightFor(width: 120, height: 64),
            const BoxConstraints(minWidth: 80, maxWidth: 300),
            const BoxConstraints(maxWidth: 40),
          ]) {
            box = await pump(host, childWidth);
            expect(
              box.getDryLayout(box.constraints),
              box.size,
              reason: 'a child of $childWidth in $host',
            );
          }
        }
      },
    );

    testWidgets(
      'a surface with a width of its own, a disc, keeps both its sides: the box is 48 wide and as tall as its host lets it be, and the disc lies in the middle of it (1C Ruling 79)',
      (tester) async {
        // The host, the box, and how far the surface lies from the box's top left.
        for (final (host, box, offset) in [
          (
            const BoxConstraints(maxWidth: 300),
            const Size(48, 48),
            const Offset(8, 8),
          ),
          (
            const BoxConstraints(maxWidth: 300, maxHeight: 44),
            const Size(48, 44),
            const Offset(8, 6),
          ),
          (
            const BoxConstraints(maxWidth: 300, maxHeight: 40),
            const Size(48, 40),
            const Offset(8, 4),
          ),
          (
            const BoxConstraints(maxWidth: 300, maxHeight: 32),
            const Size(48, 32),
            const Offset(8, 0),
          ),
          (
            const BoxConstraints(maxWidth: 300, maxHeight: 20),
            const Size(48, 20),
            const Offset(8, -6),
          ),
          (
            const BoxConstraints.tightFor(width: 100, height: 64),
            const Size(100, 64),
            const Offset(34, 16),
          ),
          (
            const BoxConstraints(minWidth: 80, maxWidth: 300),
            const Size(80, 48),
            const Offset(24, 8),
          ),
          // A host narrower than the target gives what it can, and a disc wider
          // than the host overflows it evenly.
          (
            const BoxConstraints(maxWidth: 40),
            const Size(40, 48),
            const Offset(4, 8),
          ),
          (
            const BoxConstraints(maxWidth: 30),
            const Size(30, 48),
            const Offset(-1, 8),
          ),
        ]) {
          await _pump(tester, host: host, width: 32);
          final seen = _read(tester);
          expect(
            [seen.box, seen.surface, seen.offset],
            [box, const Size(32, 32), offset],
            reason: '$host',
          );
        }
        // Not a square: both its sides are its own.
        await _pump(
          tester,
          host: const BoxConstraints(maxWidth: 300),
          width: 20,
        );
        expect(
          [_read(tester).box, _read(tester).surface, _read(tester).offset],
          [const Size(48, 48), const Size(20, 32), const Offset(14, 8)],
        );
        // As big as the target or bigger: a box of its own size.
        await _pump(
          tester,
          host: const BoxConstraints(maxWidth: 300),
          width: 52,
          height: 52,
        );
        expect(
          [_read(tester).box, _read(tester).surface, _read(tester).offset],
          [const Size(52, 52), const Size(52, 52), Offset.zero],
        );
      },
    );

    testWidgets(
      'a surface with a width of its own is that wide to an IntrinsicWidth, or as wide as the target, and its dry layout says what its layout does',
      (tester) async {
        for (final (width, wide) in [
          (32.0, 48.0),
          (20.0, 48.0),
          (52.0, 52.0),
        ]) {
          await _pump(
            tester,
            host: const BoxConstraints(maxWidth: 300),
            width: width,
          );
          var box = tester.renderObject<RenderBox>(find.byType(NfTouchTarget));
          expect(
            [
              box.getMinIntrinsicWidth(32),
              box.getMaxIntrinsicWidth(32),
              box.getMinIntrinsicHeight(100),
              box.getMaxIntrinsicHeight(100),
            ],
            [wide, wide, 48, 48],
            reason: 'a width of $width',
          );
          for (final host in [
            const BoxConstraints(maxWidth: 300),
            const BoxConstraints(maxWidth: 300, maxHeight: 40),
            const BoxConstraints(maxWidth: 300, maxHeight: 32),
            const BoxConstraints.tightFor(width: 120, height: 64),
            const BoxConstraints(minWidth: 80, maxWidth: 300),
            const BoxConstraints(maxWidth: 40),
          ]) {
            await _pump(tester, host: host, width: width);
            box = tester.renderObject<RenderBox>(find.byType(NfTouchTarget));
            expect(
              box.getDryLayout(box.constraints),
              box.size,
              reason: 'a width of $width in $host',
            );
          }
        }
      },
    );

    testWidgets(
      'its baseline is its child\'s, in the middle of the box, and the dry baseline says the same',
      (tester) async {
        // A parent asks for baselines while it lays out, which is the only time
        // it may: this one asks the touch target for both, dry and actual, in
        // each host.
        for (final host in [
          const BoxConstraints(maxWidth: 300),
          const BoxConstraints(maxWidth: 300, maxHeight: 40),
          const BoxConstraints(maxWidth: 300, maxHeight: 32),
          const BoxConstraints.tightFor(width: 120, height: 64),
        ]) {
          final probe = _BaselineProbe();
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: DefaultTextStyle(
                style: const TextStyle(fontSize: 14),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: host,
                    child: _BaselineProbeWidget(
                      probe,
                      const NfTouchTarget(
                        height: 32,
                        target: 48,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: 20,
                            child: Text('Wg', maxLines: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final (:dry, :actual) = probe.seen!;
          expect(actual, isNotNull, reason: '$host');
          expect(dry, actual, reason: '$host');
          // The text lies in the middle of the 32 dp surface, which lies in the
          // middle of the box, so the baseline is in the text's line, seen from
          // the box.
          final box = tester.getRect(find.byType(NfTouchTarget));
          final text = tester.getRect(find.text('Wg'));
          expect(
            actual,
            inInclusiveRange(text.top - box.top, text.bottom - box.top),
            reason: '$host',
          );
        }
      },
    );

    testWidgets(
      'what is wide is as wide as its widest content in an IntrinsicWidth, and as tall as its tallest sibling in an IntrinsicHeight',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        NfTouchTarget(
                          key: ValueKey('short'),
                          height: 32,
                          target: 48,
                          child: SizedBox(width: 20),
                        ),
                        NfTouchTarget(
                          key: ValueKey('long'),
                          height: 32,
                          target: 48,
                          child: SizedBox(width: 120),
                        ),
                      ],
                    ),
                  ),
                  IntrinsicHeight(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        NfTouchTarget(
                          key: ValueKey('stretched'),
                          height: 32,
                          target: 48,
                          child: SizedBox(width: 60),
                        ),
                        SizedBox(width: 8, height: 64),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          [
            tester.getSize(find.byKey(const ValueKey('short'))),
            tester.getSize(find.byKey(const ValueKey('long'))),
            tester.getSize(find.byKey(const ValueKey('stretched'))),
          ],
          [const Size(120, 48), const Size(120, 48), const Size(60, 64)],
        );
      },
    );
  });

  group('NfTouchTarget on a device', () {
    // What `applies`, `wrap` and `shape` say on each device, for a surface of
    // [height].
    testWidgets(
      'a phone and a tablet put a surface under 48 dp in a touch target, and a desktop, a TV and a surface of 48 or more do not',
      (tester) async {
        for (final (preset, height, applies) in [
          (FormFactorPreset.phonePortrait, 40.0, true),
          (FormFactorPreset.phonePortrait, 32.0, true),
          (FormFactorPreset.phonePortrait, 28.0, true),
          (FormFactorPreset.phonePortrait, 47.9, true),
          (FormFactorPreset.phonePortrait, 48.0, false),
          (FormFactorPreset.phonePortrait, 52.0, false),
          (FormFactorPreset.tabletPortrait, 40.0, true),
          (FormFactorPreset.tabletPortrait, 32.0, true),
          (FormFactorPreset.tabletPortrait, 52.0, false),
          (FormFactorPreset.desktop, 40.0, false),
          (FormFactorPreset.desktop, 32.0, false),
          (FormFactorPreset.tv, 30.0, false),
          (FormFactorPreset.tv, 24.0, false),
        ]) {
          late NfTokens tokens;
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                tokens = context.nf;
                return const SizedBox();
              },
            ),
            preset: preset,
          );
          final reason = '${preset.name} $height';
          expect(
            NfTouchTarget.applies(tokens, height),
            applies,
            reason: reason,
          );
          // `wrap` puts the touch target round the surface where one applies,
          // and a box of the surface's height where none does.
          final wrapped = NfTouchTarget.wrap(
            tokens,
            height: height,
            surface: const SizedBox(key: _child),
          );
          expect(
            wrapped,
            applies ? isA<NfTouchTarget>() : isA<SizedBox>(),
            reason: reason,
          );
          if (wrapped is NfTouchTarget) {
            expect(
              [wrapped.height, wrapped.target],
              [height, tokens.sizes.touchTarget],
              reason: reason,
            );
          } else {
            expect((wrapped as SizedBox).height, height, reason: reason);
          }
          // `shape` follows the surface in a touch target, and is the outline
          // as it is where there is none.
          final shape = NfTouchTarget.shape(
            tokens,
            const StadiumBorder(),
            height,
          );
          expect(
            shape,
            applies
                ? NfSurfaceBorder(const StadiumBorder(), height: height)
                : const StadiumBorder(),
            reason: reason,
          );
        }
      },
    );
  });

  group('NfTouchTarget for an icon button', () {
    testWidgets(
      'an icon button has the target on a desktop too, and a button and a chip do not: onDesktop is the difference, and a TV never has it (1C Ruling 79)',
      (tester) async {
        for (final (preset, onDesktop, applies) in [
          (FormFactorPreset.phonePortrait, false, true),
          (FormFactorPreset.phonePortrait, true, true),
          (FormFactorPreset.tabletPortrait, false, true),
          (FormFactorPreset.tabletPortrait, true, true),
          (FormFactorPreset.desktop, false, false),
          (FormFactorPreset.desktop, true, true),
          (FormFactorPreset.tv, false, false),
          (FormFactorPreset.tv, true, false),
        ]) {
          late NfTokens tokens;
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                tokens = context.nf;
                return const SizedBox();
              },
            ),
            preset: preset,
          );
          final reason = '${preset.name} onDesktop $onDesktop';
          expect(
            NfTouchTarget.applies(tokens, 32, onDesktop: onDesktop),
            applies,
            reason: reason,
          );
          // A disc of 48 dp or more is a target already, on a desktop too.
          expect(
            NfTouchTarget.applies(tokens, 48, onDesktop: onDesktop),
            false,
            reason: reason,
          );
          // The width of its own goes into the box, and into the plain one.
          final wrapped = NfTouchTarget.wrap(
            tokens,
            height: 32,
            width: 32,
            surface: const SizedBox(key: _child),
            onDesktop: onDesktop,
          );
          if (applies) {
            expect(wrapped, isA<NfTouchTarget>(), reason: reason);
            expect(
              [
                (wrapped as NfTouchTarget).height,
                wrapped.width,
                wrapped.target,
              ],
              [32, 32, tokens.sizes.touchTarget],
              reason: reason,
            );
          } else {
            expect(wrapped, isA<SizedBox>(), reason: reason);
            expect(
              [(wrapped as SizedBox).height, wrapped.width],
              [32, 32],
              reason: reason,
            );
          }
          expect(
            NfTouchTarget.shape(
              tokens,
              const CircleBorder(),
              32,
              width: 32,
              onDesktop: onDesktop,
            ),
            applies
                ? const NfSurfaceBorder(CircleBorder(), height: 32, width: 32)
                : const CircleBorder(),
            reason: reason,
          );
        }
      },
    );
  });

  group('NfSurfaceBorder', () {
    const shape = NfSurfaceBorder(StadiumBorder(), height: 32);

    test('in its box, the outline of a surface of its height in the middle of it, as wide as the box', () {
      for (final (box, top) in [
        (const Rect.fromLTWH(0, 0, 120, 48), 8.0),
        (const Rect.fromLTWH(0, 0, 120, 44), 6.0),
        (const Rect.fromLTWH(0, 0, 120, 40), 4.0),
        (const Rect.fromLTWH(0, 0, 120, 32), 0.0),
        (const Rect.fromLTWH(0, 0, 120, 64), 16.0),
        // A box shorter than the surface: the surface overflows it evenly.
        (const Rect.fromLTWH(0, 0, 120, 20), -6.0),
      ]) {
        expect(
          shape.getOuterPath(box).getBounds(),
          Rect.fromLTWH(0, top, 120, 32),
          reason: '$box',
        );
      }
      // The ends are round, and the margin of the box is outside.
      final path = shape.getOuterPath(const Rect.fromLTWH(0, 0, 120, 48));
      expect(path.contains(const Offset(60, 9)), isTrue);
      expect(path.contains(const Offset(60, 7)), isFalse);
      expect(path.contains(const Offset(1, 9)), isFalse);
    });

    test('the focus ring asks for the box grown by the width of its bands, and the outline grows round the surface, concentric, whatever the height of the box', () {
      // `NfInteractive` asks for its box at the origin, and the ring for that box
      // grown by `d`, so a rect that starts at `-d` is a box grown by `d`.
      for (final box in [48.0, 44.0, 40.0, 32.0, 64.0]) {
        for (final d in [1.0, 3.5, 5.0, 0.0]) {
          final grown = Rect.fromLTWH(0, 0, 120, box).inflate(d);
          final top = (box - 32) / 2;
          expect(
            shape.getOuterPath(grown).getBounds(),
            Rect.fromLTWH(-d, top - d, 120 + 2 * d, 32 + 2 * d),
            reason: 'box $box grown by $d',
          );
        }
      }
    });

    test(
      'a rect that is not a box at the origin, grown evenly, is a mistake',
      () {
        expect(
          () => shape.getOuterPath(const Rect.fromLTWH(0, 4, 120, 48)),
          throwsAssertionError,
        );
        expect(
          () => shape.getOuterPath(const Rect.fromLTWH(3, 0, 120, 48)),
          throwsAssertionError,
        );
      },
    );

    test(
      'it takes no room, paints nothing, and the inner path is the outer one',
      () {
        const box = Rect.fromLTWH(0, 0, 120, 48);
        expect(shape.dimensions, EdgeInsets.zero);
        expect(
          shape.getInnerPath(box).getBounds(),
          shape.getOuterPath(box).getBounds(),
        );
        expect(
          shape.getOuterPath(box, textDirection: TextDirection.rtl).getBounds(),
          shape.getOuterPath(box, textDirection: TextDirection.ltr).getBounds(),
        );
      },
    );

    test('two outlines are equal when their shape and their height are', () {
      expect(shape, const NfSurfaceBorder(StadiumBorder(), height: 32));
      expect(
        shape.hashCode,
        const NfSurfaceBorder(StadiumBorder(), height: 32).hashCode,
      );
      expect(shape, isNot(const NfSurfaceBorder(StadiumBorder(), height: 40)));
      expect(shape, isNot(const NfSurfaceBorder(CircleBorder(), height: 32)));
    });

    test('scaled, its height scales with it', () {
      expect(
        shape.scale(2),
        const NfSurfaceBorder(StadiumBorder(), height: 64),
      );
    });

    test('with a width of its own, the outline is that wide in the middle of the box, and a circle in a box of 48 is the disc (1C Ruling 79)', () {
      const disc = NfSurfaceBorder(CircleBorder(), height: 32, width: 32);
      for (final (box, left, top) in [
        (const Rect.fromLTWH(0, 0, 48, 48), 8.0, 8.0),
        (const Rect.fromLTWH(0, 0, 48, 44), 8.0, 6.0),
        (const Rect.fromLTWH(0, 0, 48, 40), 8.0, 4.0),
        (const Rect.fromLTWH(0, 0, 48, 32), 8.0, 0.0),
        (const Rect.fromLTWH(0, 0, 100, 64), 34.0, 16.0),
        (const Rect.fromLTWH(0, 0, 40, 48), 4.0, 8.0),
      ]) {
        expect(
          disc.getOuterPath(box).getBounds(),
          Rect.fromLTWH(left, top, 32, 32),
          reason: '$box',
        );
      }
      // The ring asks for the box grown by the width of its bands, and the disc
      // grows round it, concentric, whatever the height of the box.
      for (final height in [48.0, 44.0, 40.0, 32.0, 64.0]) {
        for (final g in [1.0, 3.5, 5.0]) {
          final grown = Rect.fromLTWH(0, 0, 48, height).inflate(g);
          final top = (height - 32) / 2;
          expect(
            disc.getOuterPath(grown).getBounds(),
            Rect.fromLTWH(8 - g, top - g, 32 + 2 * g, 32 + 2 * g),
            reason: 'box $height grown by $g',
          );
        }
      }
      // Not a square.
      const pill = NfSurfaceBorder(StadiumBorder(), height: 32, width: 20);
      expect(
        pill.getOuterPath(const Rect.fromLTWH(0, 0, 48, 48)).getBounds(),
        const Rect.fromLTWH(14, 8, 20, 32),
      );
      expect(
        pill.getOuterPath(const Rect.fromLTWH(-5, -5, 58, 58)).getBounds(),
        const Rect.fromLTWH(9, 3, 30, 42),
      );
    });

    test(
      'a width of its own is part of what makes two outlines equal, and scales',
      () {
        const a = NfSurfaceBorder(CircleBorder(), height: 32, width: 32);
        expect(a, const NfSurfaceBorder(CircleBorder(), height: 32, width: 32));
        expect(
          a.hashCode,
          const NfSurfaceBorder(CircleBorder(), height: 32, width: 32).hashCode,
        );
        expect(
          a,
          isNot(const NfSurfaceBorder(CircleBorder(), height: 32, width: 30)),
        );
        expect(a, isNot(const NfSurfaceBorder(CircleBorder(), height: 32)));
        expect(
          a.scale(2),
          const NfSurfaceBorder(CircleBorder(), height: 64, width: 64),
        );
      },
    );
  });
}

/// What a parent saw of its child's baseline while it laid out.
class _BaselineProbe {
  ({double? dry, double? actual})? seen;
}

/// A parent that asks its child for its baseline, dry and actual, when it lays
/// out, and keeps the answers in [probe].
class _BaselineProbeWidget extends SingleChildRenderObjectWidget {
  const _BaselineProbeWidget(this.probe, Widget child) : super(child: child);

  final _BaselineProbe probe;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBaselineProbe(probe);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBaselineProbe renderObject,
  ) {
    renderObject.probe = probe;
  }
}

class _RenderBaselineProbe extends RenderProxyBox {
  _RenderBaselineProbe(this.probe);

  _BaselineProbe probe;

  @override
  void performLayout() {
    super.performLayout();
    final child = this.child!;
    probe.seen = (
      dry: child.getDryBaseline(constraints, TextBaseline.alphabetic),
      actual: child.getDistanceToBaseline(TextBaseline.alphabetic),
    );
  }
}
