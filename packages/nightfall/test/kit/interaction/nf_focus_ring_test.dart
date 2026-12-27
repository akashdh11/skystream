import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const s = NfStates(), white = Color(0xFFF5F5F5), black = Color(0xFF000000);
Color over(Set<WidgetState> st, Color bg, [Color content = white]) =>
    Color.alphaBlend(
      NfStateLayer.colorFor(st, content: content, alphas: s)!,
      bg,
    );
double progress(WidgetTester t) =>
    (t
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(NfFocusRing),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .foregroundPainter!
            as NfRingPainter)
        .progress;
Widget ring(bool on) => Center(
  child: NfFocusRing(
    visible: on,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
    child: const SizedBox(width: 100, height: 60),
  ),
);
void main() {
  test('state layers over the surface ladder (IX-03, IX-06)', () {
    expectColor(
      over({WidgetState.hovered}, const Color(0xFF000000)),
      0xFF141414,
    );
    expectColor(
      over({WidgetState.hovered}, const Color(0xFF232323)),
      0xFF343434,
    );
    expectColor(
      over({WidgetState.pressed}, const Color(0xFF232323)),
      0xFF383838,
    );
    expectColor(
      over({WidgetState.focused}, const Color(0xFF141414)),
      0xFF2B2B2B,
    );
    expectColor(over({WidgetState.hovered}, white, black), 0xFFE1E1E1);
    expect(
      NfStateLayer.colorFor(
        {WidgetState.hovered, WidgetState.pressed},
        content: white,
        alphas: s,
      )!.a,
      closeTo(.10, .001),
    );
    expect(
      NfStateLayer.colorFor(
        {WidgetState.dragged},
        content: white,
        alphas: s,
      )!.a,
      closeTo(.16, .001),
    );
    expect(
      NfStateLayer.colorFor(
        {WidgetState.disabled, WidgetState.hovered},
        content: white,
        alphas: s,
      ),
      isNull,
    );
  });
  test('ring geometry: 2 black + 3 white outside; inset 2 white then 2 black (IX-01, IX-05)', () {
    final o = NfRingGeometry.of(NfRingPlacement.outside),
        i = NfRingGeometry.of(NfRingPlacement.inset);
    expect([o.blackFrom, o.blackTo, o.whiteFrom, o.whiteTo], [0, 2, 2, 5]);
    expect([i.whiteFrom, i.whiteTo, i.blackFrom, i.blackTo], [0, -2, -2, -4]);
    expect(NfRingGeometry.of(NfRingPlacement.artwork), o);
    expect(
      NfFocusRing.outerBounds(const Size(100, 60), NfRingPlacement.outside),
      const Rect.fromLTWH(-5, -5, 110, 70),
    );
    expect(
      NfFocusRing.outerBounds(const Size(100, 60), NfRingPlacement.inset),
      const Rect.fromLTWH(0, 0, 100, 60),
    );
  });
  testWidgets(
    'grows in over 150 ms, vanishes at once, never pulses; two strokes and no shadow (IX-02, IX-04)',
    (tester) async {
      await pumpKit(tester, ring(false));
      await pumpKit(tester, ring(true));
      await tester.pump(const Duration(milliseconds: 75));
      expect(
        progress(tester),
        closeTo(const Cubic(0.2, 0, 0, 1).transform(.5), .05),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(NfFocusRing),
        paints
          ..path(color: black)
          ..path(color: white),
      ); // strokes of shape.getOuterPath
      // Read after a bounded wait: straight after pumpAndSettle the read could
      // only see no frame (1C-7 review).
      await tester.binding.delayed(const Duration(seconds: 2));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await pumpKit(tester, ring(false));
      expect(progress(tester), 0);
      expect(
        find.descendant(
          of: find.byType(NfFocusRing),
          matching: find.byType(PhysicalModel),
        ),
        findsNothing,
      );
    },
  );
  testWidgets('Reduce Motion: the ring appears at once', (tester) async {
    await pumpKit(tester, ring(true), reduceMotion: true);
    expect(progress(tester), 1);
  });
  testWidgets(
    'iOS\'s Reduce Motion alone, which Flutter keeps out of disableAnimations, has the ring appear at once too (1C-7 review)',
    (tester) async {
      final on = ValueNotifier<bool>(false);
      addTearDown(on.dispose);
      await pumpKit(tester, _toggled(on));
      // The iOS flag alone: Android's, which the media query reads, is off.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(NfFocusRing)),
        ),
        isFalse,
      );
      on.value = true;
      await tester.pump();
      expect(progress(tester), 1);
    },
  );
  kitGolden(
    'nf_focus_ring',
    () => const _RingSpecimen(),
  ); // outside, inset and artwork rings over #000, #141414, #232323 and art

  // Beyond the brief: what its four tests leave open.

  group('NfStateLayer', () {
    // Four alphas that no token has, so a layer that took the wrong one, or a
    // fixed one, shows.
    const alphas = _Alphas();
    const order = [
      (WidgetState.dragged, .5),
      (WidgetState.pressed, .4),
      (WidgetState.focused, .3),
      (WidgetState.hovered, .2),
    ];

    test('the strongest state wins: dragged, pressed, focused, hovered', () {
      for (var mask = 1; mask < 16; mask++) {
        final states = {
          for (var i = 0; i < order.length; i++)
            if (mask & (1 << i) != 0) order[i].$1,
        };
        final strongest = order.firstWhere((e) => states.contains(e.$1)).$2;
        final layer = NfStateLayer.colorFor(
          states,
          content: white,
          alphas: alphas,
        );
        expect(layer!.a, closeTo(strongest, .001), reason: '$states');
      }
    });

    test('a disabled control has no layer, whatever else it is in', () {
      for (final other in WidgetState.values) {
        expect(
          NfStateLayer.colorFor(
            {WidgetState.disabled, other},
            content: white,
            alphas: alphas,
          ),
          isNull,
          reason: other.name,
        );
      }
    });

    test('states without a layer give none, and are passed over', () {
      for (final states in [
        <WidgetState>{},
        {WidgetState.selected},
        {WidgetState.error},
        {WidgetState.scrolledUnder},
        {WidgetState.selected, WidgetState.error},
      ]) {
        expect(
          NfStateLayer.colorFor(states, content: white, alphas: alphas),
          isNull,
          reason: '$states',
        );
      }
      final layer = NfStateLayer.colorFor(
        {WidgetState.selected, WidgetState.hovered},
        content: white,
        alphas: alphas,
      );
      expect(layer!.a, closeTo(.2, .001));
    });

    test('the layer is the content colour at the state alpha', () {
      // The content's own alpha is replaced, not multiplied.
      const content = Color(0x80336699);
      final layer = NfStateLayer.colorFor(
        {WidgetState.focused},
        content: content,
        alphas: s,
      )!;
      expect([layer.r, layer.g, layer.b], [content.r, content.g, content.b]);
      expect(layer.a, closeTo(.10, .001));
    });

    test('property: one for each pair, resolving as colorFor does', () {
      final property = NfStateLayer.property(content: white, alphas: s);
      // An equal colour that is another object is the same pair.
      final equal = white.withValues(alpha: 1);
      expect(identical(equal, white), isFalse);
      expect(
        identical(NfStateLayer.property(content: equal, alphas: s), property),
        isTrue,
      );
      expect(
        identical(NfStateLayer.property(content: black, alphas: s), property),
        isFalse,
      );
      expect(
        identical(
          NfStateLayer.property(content: white, alphas: alphas),
          property,
        ),
        isFalse,
      );
      final onWhite = NfStateLayer.property(content: black, alphas: alphas);
      for (final states in [
        <WidgetState>{},
        {WidgetState.hovered},
        {WidgetState.focused, WidgetState.hovered},
        {WidgetState.pressed},
        {WidgetState.dragged, WidgetState.pressed},
        {WidgetState.disabled, WidgetState.pressed},
      ]) {
        expect(
          property.resolve(states),
          NfStateLayer.colorFor(states, content: white, alphas: s),
          reason: '$states',
        );
        // Another pair resolves by its own colour and its own alphas.
        expect(
          onWhite.resolve(states),
          NfStateLayer.colorFor(states, content: black, alphas: alphas),
          reason: 'black: $states',
        );
      }
    });
  });

  group('NfRingGeometry and outerBounds', () {
    test('gap and width size the outside ring and never the inset one', () {
      final wide = NfRingGeometry.of(NfRingPlacement.outside, gap: 4, width: 2);
      expect(
        [wide.blackFrom, wide.blackTo, wide.whiteFrom, wide.whiteTo],
        [0, 4, 4, 6],
      );
      expect(
        NfRingGeometry.of(NfRingPlacement.artwork, gap: 4, width: 2),
        wide,
      );
      expect(
        NfRingGeometry.of(NfRingPlacement.inset, gap: 4, width: 2),
        NfRingGeometry.of(NfRingPlacement.inset),
      );
    });

    test('NfSizes.ringGap and ringWidth are the geometry\'s defaults on every device, so a ring is the same with or without them (1C-7 review)', () {
      for (final device in DeviceClass.values) {
        final sizes = NfSizes.forDevice(device);
        for (final placement in NfRingPlacement.values) {
          expect(
            NfRingGeometry.of(
              placement,
              gap: sizes.ringGap,
              width: sizes.ringWidth,
            ),
            NfRingGeometry.of(placement),
            reason: '${device.name} ${placement.name}',
          );
        }
      }
    });

    test('geometries are values', () {
      final a = NfRingGeometry.of(NfRingPlacement.outside);
      final b = NfRingGeometry.of(NfRingPlacement.outside);
      expect(identical(a, b), isFalse);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      for (final other in [
        NfRingGeometry.of(NfRingPlacement.inset),
        NfRingGeometry.of(NfRingPlacement.outside, gap: 3),
        NfRingGeometry.of(NfRingPlacement.outside, width: 4),
      ]) {
        expect(a == other, isFalse, reason: '$other');
      }
    });

    test('the box a ring fills, for any child', () {
      expect(
        NfFocusRing.outerBounds(const Size(100, 60), NfRingPlacement.artwork),
        NfFocusRing.outerBounds(const Size(100, 60), NfRingPlacement.outside),
      );
      expect(
        NfFocusRing.outerBounds(const Size(40, 24), NfRingPlacement.outside),
        const Rect.fromLTWH(-5, -5, 50, 34),
      );
      expect(
        NfFocusRing.outerBounds(Size.zero, NfRingPlacement.outside),
        const Rect.fromLTWH(-5, -5, 10, 10),
      );
      expect(
        NfFocusRing.outerBounds(const Size(40, 24), NfRingPlacement.inset),
        const Rect.fromLTWH(0, 0, 40, 24),
      );
    });
  });

  group('NfFocusRing', () {
    testWidgets(
      'grows over 150 ms on the standard curve and never falls back',
      (tester) async {
        await pumpKit(tester, _ringOf());
        final seen = [progress(tester)];
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 15));
          seen.add(progress(tester));
        }
        const curve = Cubic(0.2, 0, 0, 1);
        for (var i = 0; i < seen.length; i++) {
          expect(
            seen[i],
            closeTo(curve.transform(i / 10), .01),
            reason: '${i * 15} ms',
          );
          if (i > 0) expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
        }
        expect(seen[9], lessThan(1), reason: 'still growing at 135 ms');
        expect(seen[10], 1, reason: 'grown at 150 ms');
        // A controller ends on the first frame after its duration, not on the
        // frame that reaches it, and then nothing asks for another.
        await tester.pump(const Duration(milliseconds: 1));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets('turning off is at once, half-grown too, and leaves nothing '
        'to paint', (tester) async {
      final on = ValueNotifier(false);
      addTearDown(on.dispose);
      await pumpKit(tester, _toggled(on));
      expect(progress(tester), 0);
      expect(find.byType(NfFocusRing), paintsNothing);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // The animation takes its first step on the frame after the one that
      // starts it.
      on.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(progress(tester), allOf(greaterThan(0), lessThan(1)));

      on.value = false;
      await tester.pump(); // no time passes
      expect(progress(tester), 0);
      expect(find.byType(NfFocusRing), paintsNothing);
      // The ticker that was running left a request for a frame behind when it
      // was cancelled; that frame is empty, and nothing asks for another.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      // And it comes back the way it came the first time.
      on.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(progress(tester), 1);
      on.value = false;
      await tester.pump();
      expect(progress(tester), 0);
    });

    testWidgets('Reduce Motion: it also turns on at once in a tree that is '
        'already up', (tester) async {
      final on = ValueNotifier(false);
      addTearDown(on.dispose);
      await pumpKit(tester, _toggled(on), reduceMotion: true);
      on.value = true;
      await tester.pump();
      expect(progress(tester), 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      on.value = false;
      await tester.pump();
      expect(progress(tester), 0);
    });

    testWidgets('it takes no room, clips nothing and draws no shadow, layer or '
        'fade', (tester) async {
      const child = ValueKey('child');
      await pumpKit(tester, _ringOf(on: false, childKey: child));
      final rect = tester.getRect(find.byKey(child));
      expect(rect.size, const Size(100, 60));
      expect(tester.getSize(find.byType(NfFocusRing)), rect.size);

      await pumpKit(tester, _ringOf(childKey: child));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(child)), rect);
      expect(tester.getSize(find.byType(NfFocusRing)), rect.size);

      final ring = find.byType(NfFocusRing);
      expect(ring, paintsExactlyCountTimes(#drawPath, 2));
      for (final call in [#clipRect, #clipRRect, #clipPath, #saveLayer]) {
        expect(ring, paintsExactlyCountTimes(call, 0), reason: '$call');
      }
      expect(ring, paintsExactlyCountTimes(#drawShadow, 0));
      expect(
        find.descendant(
          of: ring,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Opacity ||
                w is FadeTransition ||
                w is ClipRect ||
                w is ClipRRect ||
                w is ClipPath ||
                w is DecoratedBox,
          ),
        ),
        findsNothing,
      );
      // It reaches out to the box that outerBounds reports, no further: the
      // outer edge of the white band is half its width beyond its centre line.
      expect(
        _strokes(tester).last.$1.getBounds().inflate(1.5),
        NfFocusRing.outerBounds(rect.size, NfRingPlacement.outside),
      );
    });

    testWidgets('a child with no area has no ring', (tester) async {
      await pumpKit(tester, _ringOf(size: Size.zero));
      await tester.pumpAndSettle();
      expect(find.byType(NfFocusRing), paintsNothing);
    });

    testWidgets('outside: two strokes, a black one 2 dp wide against the shape '
        'and a white one 3 dp wide beyond it', (tester) async {
      await pumpKit(tester, _ringOf());
      await tester.pumpAndSettle();
      final [(blackPath, blackPaint), (whitePath, whitePaint)] = _strokes(
        tester,
      );
      for (final (paint, color, width) in [
        (blackPaint, black, 2.0),
        (whitePaint, white, 3.0),
      ]) {
        expectColor(paint.color, color.toARGB32());
        expect(paint.strokeWidth, width);
        expect(paint.style, PaintingStyle.stroke);
        expect(paint.maskFilter, isNull, reason: 'no blur, so no glow');
      }
      // The centre lines: the shape inflated by the middle of each band, its
      // corners grown by as much (12 + 1 and 12 + 3.5).
      expect(blackPath.getBounds(), const Rect.fromLTRB(-1, -1, 101, 61));
      expect(
        whitePath.getBounds(),
        const Rect.fromLTRB(-3.5, -3.5, 103.5, 63.5),
      );
      expect(
        _sameRegion(
          blackPath,
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(-1, -1, 101, 61),
              const Radius.circular(13),
            ),
          ),
        ),
        isTrue,
      );
      expect(
        _sameRegion(
          whitePath,
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(-3.5, -3.5, 103.5, 63.5),
              const Radius.circular(15.5),
            ),
          ),
        ),
        isTrue,
      );
    });

    testWidgets('outside: on the pixels, the corners stay concentric with the '
        "shape's at radius + 2 and radius + 5 (IX-01)", (tester) async {
      await pumpKit(tester, _ringOf());
      await tester.pumpAndSettle();
      final at = await _raster(tester, _painter(tester), const Size(100, 60));
      // A straight edge, half way along the top: black from 0 to 2 dp out and
      // white from 2 to 5.
      expectColor(at(50, 1), 0x00000000); // inside the shape: its fill's
      expectColor(at(50, -1), 0xFF000000);
      expectColor(at(50, -3.5), 0xFFF5F5F5);
      expectColor(at(50, -5.7), 0x00000000);
      // The corner, whose arc of radius 12 is centred on (12, 12): the same
      // distances out from the arc, so 14 and 17 from its centre.
      Color corner(double d) => at(12 - d / math.sqrt2, 12 - d / math.sqrt2);
      expectColor(corner(11.5), 0x00000000);
      expectColor(corner(13), 0xFF000000);
      expectColor(corner(15.5), 0xFFF5F5F5);
      expectColor(corner(17.6), 0x00000000);
    });

    testWidgets('inset: a white edge 2 dp wide, then a black band 2 dp wide '
        'inside it (IX-05)', (tester) async {
      await pumpKit(tester, _ringOf(placement: NfRingPlacement.inset));
      await tester.pumpAndSettle();
      final [(blackPath, blackPaint), (whitePath, whitePaint)] = _strokes(
        tester,
      );
      expectColor(blackPaint.color, black.toARGB32());
      expectColor(whitePaint.color, white.toARGB32());
      expect([blackPaint.strokeWidth, whitePaint.strokeWidth], [2, 2]);
      expect(blackPath.getBounds(), const Rect.fromLTRB(3, 3, 97, 57));
      expect(whitePath.getBounds(), const Rect.fromLTRB(1, 1, 99, 59));

      final at = await _raster(tester, _painter(tester), const Size(100, 60));
      expectColor(at(50, -1), 0x00000000);
      expectColor(at(50, 1), 0xFFF5F5F5);
      expectColor(at(50, 3), 0xFF000000);
      expectColor(at(50, 5), 0x00000000);
      // Round the corner, centred on (12, 12), the white edge lies from 12 to
      // 10 from the centre and the black band from 10 to 8.
      Color corner(double d) => at(12 - d / math.sqrt2, 12 - d / math.sqrt2);
      expectColor(corner(13), 0x00000000);
      expectColor(corner(11), 0xFFF5F5F5);
      expectColor(corner(9), 0xFF000000);
      expectColor(corner(7), 0x00000000);
      // It stays inside the child.
      expect(
        NfFocusRing.outerBounds(
          const Size(100, 60),
          NfRingPlacement.inset,
        ).contains(blackPath.getBounds().topLeft),
        isTrue,
      );
    });

    testWidgets('artwork has the outside geometry', (tester) async {
      await pumpKit(tester, _ringOf());
      await tester.pumpAndSettle();
      final outside = [
        for (final (path, paint) in _strokes(tester))
          (path.getBounds(), paint.strokeWidth, paint.color),
      ];
      await pumpKit(tester, _ringOf(placement: NfRingPlacement.artwork));
      await tester.pumpAndSettle();
      expect([
        for (final (path, paint) in _strokes(tester))
          (path.getBounds(), paint.strokeWidth, paint.color),
      ], outside);
    });

    for (final direction in TextDirection.values) {
      testWidgets('a corner of the shape that starts the line is resolved in '
          '${direction.name}', (tester) async {
        // Only the start of the top edge is rounded, by 24 dp.
        const shape = RoundedRectangleBorder(
          borderRadius: BorderRadiusDirectional.only(
            topStart: Radius.circular(24),
          ),
        );
        await pumpKit(tester, _ringOf(shape: shape), direction: direction);
        await tester.pumpAndSettle();
        final (path, _) = _strokes(tester).first;
        // Just inside the black centre line, at each top corner.
        const left = Offset(-0.5, -0.5), right = Offset(100.5, -0.5);
        final (rounded, square) = switch (direction) {
          TextDirection.ltr => (left, right),
          TextDirection.rtl => (right, left),
        };
        expect(path.contains(rounded), isFalse, reason: 'cut by the corner');
        expect(path.contains(square), isTrue, reason: 'a square corner');
      });
    }

    // The kit rings three shapes: a rounded rectangle (cards, rows), a
    // stadium (buttons, chips, pills) and a circle (icon buttons, the nav
    // discs). The other shapes it hands over wrap these (1C-7 review).
    testWidgets('a circle is its outer path over the inflated box, a circle '
        'still', (tester) async {
      await pumpKit(
        tester,
        _ringOf(shape: const CircleBorder(), size: const Size(40, 40)),
      );
      await tester.pumpAndSettle();
      final [(blackPath, _), (whitePath, _)] = _strokes(tester);
      expect(blackPath.getBounds(), const Rect.fromLTRB(-1, -1, 41, 41));
      expect(
        _sameRegion(
          whitePath,
          const CircleBorder().getOuterPath(
            const Rect.fromLTRB(-3.5, -3.5, 43.5, 43.5),
          ),
        ),
        isTrue,
      );
    });

    testWidgets('a shape that is not a rounded rectangle is its outer path '
        'over the inflated box', (tester) async {
      await pumpKit(
        tester,
        _ringOf(shape: const StadiumBorder(), size: const Size(100, 40)),
      );
      await tester.pumpAndSettle();
      final [(blackPath, _), (whitePath, _)] = _strokes(tester);
      // A stadium grows with its box: the ends are half circles still.
      expect(blackPath.getBounds(), const Rect.fromLTRB(-1, -1, 101, 41));
      expect(
        whitePath.getBounds(),
        const Rect.fromLTRB(-3.5, -3.5, 103.5, 43.5),
      );
      expect(
        _sameRegion(
          whitePath,
          const StadiumBorder().getOuterPath(
            const Rect.fromLTRB(-3.5, -3.5, 103.5, 43.5),
          ),
        ),
        isTrue,
      );
    });
  });

  group('NfRingPainter', () {
    const box = Size(100, 60);

    test('paints nothing at progress 0, or for a box with no area', () {
      for (final (painter, size) in [
        (_painterOf(progress: 0), box),
        (_painterOf(progress: -0.1), box),
        (_painterOf(), Size.zero),
        (_painterOf(), const Size(0, 60)),
        (_painterOf(), const Size(100, 0)),
      ]) {
        final canvas = TestRecordingCanvas();
        painter.paint(canvas, size);
        expect(canvas.invocations, isEmpty, reason: '$size');
      }
    });

    test('grows out from the edge: every offset is scaled by the progress', () {
      final [(blackPath, blackPaint), (whitePath, whitePaint)] = _draw(
        _painterOf(progress: .5),
        box,
      );
      expect([blackPaint.strokeWidth, whitePaint.strokeWidth], [1, 1.5]);
      expect(blackPath.getBounds(), const Rect.fromLTRB(-.5, -.5, 100.5, 60.5));
      expect(
        whitePath.getBounds(),
        const Rect.fromLTRB(-1.75, -1.75, 101.75, 61.75),
      );
      // The same for a ring that starts inside.
      final [
        (innerBlack, innerBlackPaint),
        (innerWhite, innerWhitePaint),
      ] = _draw(
        _painterOf(progress: .5, placement: NfRingPlacement.inset),
        box,
      );
      expect(
        [innerBlackPaint.strokeWidth, innerWhitePaint.strokeWidth],
        [1, 1],
      );
      expect(innerBlack.getBounds(), const Rect.fromLTRB(1.5, 1.5, 98.5, 58.5));
      expect(innerWhite.getBounds(), const Rect.fromLTRB(.5, .5, 99.5, 59.5));
    });

    test('a ring grown past 1 is the ring at rest', () {
      final rest = _draw(_painterOf(), box);
      final past = _draw(_painterOf(progress: 1.3), box);
      expect(
        [
          for (final (path, paint) in past)
            (path.getBounds(), paint.strokeWidth),
        ],
        [
          for (final (path, paint) in rest)
            (path.getBounds(), paint.strokeWidth),
        ],
      );
    });

    test(
      'the paths at rest are built once for each shape, size and geometry',
      () {
        final first = _draw(_painterOf(), box);
        // A painter of its own with the same inputs.
        final again = _draw(_painterOf(), box);
        expect(identical(first[0].$1, again[0].$1), isTrue);
        expect(identical(first[1].$1, again[1].$1), isTrue);
        // Another size, shape, geometry or direction is another path.
        for (final other in [
          _draw(_painterOf(), const Size(100, 61)),
          _draw(_painterOf(shape: _pill), box),
          _draw(_painterOf(placement: NfRingPlacement.inset), box),
          _draw(_painterOf(direction: TextDirection.rtl), box),
        ]) {
          expect(identical(first[0].$1, other[0].$1), isFalse);
          expect(identical(first[1].$1, other[1].$1), isFalse);
        }
        // While it grows, the paths are built afresh for each paint.
        final half = _draw(_painterOf(progress: .5), box);
        expect(identical(half[0].$1, first[0].$1), isFalse);
        expect(
          identical(half[0].$1, _draw(_painterOf(progress: .5), box)[0].$1),
          isFalse,
        );
        // What is kept does not go stale however many kinds the app draws.
        for (var width = 100; width < 400; width++) {
          final size = Size(width.toDouble(), 60);
          expect(
            _draw(_painterOf(), size)[0].$1.getBounds(),
            Rect.fromLTRB(-1, -1, width + 1.0, 61),
            reason: '$size',
          );
        }
        // And what is kept is bounded: after that many other kinds the cache
        // has started over, and the first kind is built afresh.
        expect(identical(first[0].$1, _draw(_painterOf(), box)[0].$1), isFalse);
      },
    );

    test('it repaints for a change of any input, and for no other', () {
      final base = _painterOf(progress: .5);
      expect(base.shouldRepaint(_painterOf(progress: .5)), isFalse);
      for (final changed in [
        _painterOf(progress: .6),
        _painterOf(progress: .5, shape: _pill),
        _painterOf(progress: .5, placement: NfRingPlacement.inset),
        _painterOf(progress: .5, black: const Color(0xFF111111)),
        _painterOf(progress: .5, white: const Color(0xFFEEEEEE)),
        _painterOf(progress: .5, direction: TextDirection.rtl),
      ]) {
        expect(base.shouldRepaint(changed), isTrue);
      }
      // Its semantics are none, so a change to it rebuilds none.
      expect(base.shouldRebuildSemantics(_painterOf(progress: .6)), isFalse);
    });
  });
}

/// Four alphas that no token has, for a layer that has to take its alphas from
/// its argument and not from a number of its own.
class _Alphas extends NfStates {
  const _Alphas();

  @override
  double get hover => .2;

  @override
  double get focus => .3;

  @override
  double get pressed => .4;

  @override
  double get dragged => .5;
}

const _card = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
);
const _pill = StadiumBorder();

/// A ring round a box of [size], with the 12 dp corners of a card.
Widget _ringOf({
  bool on = true,
  NfRingPlacement placement = NfRingPlacement.outside,
  ShapeBorder shape = _card,
  Size size = const Size(100, 60),
  Key? childKey,
}) => Center(
  child: NfFocusRing(
    visible: on,
    shape: shape,
    placement: placement,
    child: SizedBox(key: childKey, width: size.width, height: size.height),
  ),
);

/// A ring that turns on and off with [on], in one tree.
Widget _toggled(ValueNotifier<bool> on) => ValueListenableBuilder<bool>(
  valueListenable: on,
  builder: (context, value, _) => ring(value),
);

/// The `CustomPaint` of the ring in the tree.
CustomPaint _ringPaint(WidgetTester tester) => tester.widget<CustomPaint>(
  find.descendant(
    of: find.byType(NfFocusRing),
    matching: find.byType(CustomPaint),
  ),
);

NfRingPainter _painter(WidgetTester tester) =>
    _ringPaint(tester).foregroundPainter! as NfRingPainter;

/// What the painter of the ring in the tree draws now, over the ring's own
/// box: the path and the paint of each `drawPath`, black first.
List<(Path, Paint)> _strokes(WidgetTester tester) =>
    _draw(_painter(tester), tester.getSize(find.byType(NfFocusRing)));

/// A painter for the ring of a card, as the widget builds it.
NfRingPainter _painterOf({
  double progress = 1,
  ShapeBorder shape = _card,
  NfRingPlacement placement = NfRingPlacement.outside,
  Color black = black,
  Color white = white,
  TextDirection direction = TextDirection.ltr,
}) => NfRingPainter(
  progress: progress,
  shape: shape,
  geometry: NfRingGeometry.of(placement),
  black: black,
  white: white,
  textDirection: direction,
);

/// The `drawPath` calls that [painter] makes over [size], in order.
List<(Path, Paint)> _draw(CustomPainter painter, Size size) {
  final canvas = TestRecordingCanvas();
  painter.paint(canvas, size);
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawPath)
        (
          call.invocation.positionalArguments[0] as Path,
          call.invocation.positionalArguments[1] as Paint,
        ),
  ];
}

/// Whether [a] and [b] cover the same points of the plane, by testing points
/// half a dp apart over the whole reach of a ring on a box of 100 × 60.
bool _sameRegion(Path a, Path b) {
  for (var x = -8.25; x < 112; x += .5) {
    for (var y = -8.25; y < 72; y += .5) {
      if (a.contains(Offset(x, y)) != b.contains(Offset(x, y))) return false;
    }
  }
  return true;
}

/// Draws [painter] over a box of [box] at the origin, with room round it, at
/// four pixels to the dp, and returns the colour at a point in the box's own
/// coordinates: transparent where it paints nothing.
Future<Color Function(double x, double y)> _raster(
  WidgetTester tester,
  CustomPainter painter,
  Size box,
) async {
  const scale = 4.0, margin = 10.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..scale(scale)
    ..translate(margin, margin);
  painter.paint(canvas, box);
  final picture = recorder.endRecording();
  final width = ((box.width + 2 * margin) * scale).ceil();
  final height = ((box.height + 2 * margin) * scale).ceil();
  late final ByteData pixels;
  await tester.runAsync(() async {
    final image = await picture.toImage(width, height);
    pixels = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
  });
  return (double x, double y) {
    final column = ((x + margin) * scale).round();
    final row = ((y + margin) * scale).round();
    final at = (row * width + column) * 4;
    return Color.fromARGB(
      pixels.getUint8(at + 3),
      pixels.getUint8(at),
      pixels.getUint8(at + 1),
      pixels.getUint8(at + 2),
    );
  };
}

/// The golden's specimen: the three placements, one to a row, over the four
/// grounds a ring meets, one to a column: the surfaces `#000000`, `#141414` and
/// `#232323`, and artwork.
class _RingSpecimen extends StatelessWidget {
  const _RingSpecimen();

  static const _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  static const _surfaces = [
    Color(0xFF000000),
    Color(0xFF141414),
    Color(0xFF232323),
  ];
  static const _ground = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B7DB1), Color(0xFFE39A5C)],
  );
  static const _poster = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFF7A3E65), Color(0xFFF2C14E)],
  );

  /// What the ring wraps: a filled control for the outside ring, nothing for
  /// the inset ring (the ring is the edge, over the ground), and a poster for
  /// the artwork ring.
  static Decoration? _tile(NfRingPlacement placement) => switch (placement) {
    NfRingPlacement.outside => const ShapeDecoration(
      shape: _shape,
      color: Color(0xFF3D3D3D),
    ),
    NfRingPlacement.inset => null,
    NfRingPlacement.artwork => const ShapeDecoration(
      shape: _shape,
      gradient: _poster,
    ),
  };

  static Widget _cell(NfRingPlacement placement, Decoration ground) =>
      DecoratedBox(
        decoration: ground,
        child: SizedBox(
          width: 88,
          height: 72,
          child: Center(
            child: NfFocusRing(
              visible: true,
              shape: _shape,
              placement: placement,
              child: DecoratedBox(
                decoration: _tile(placement) ?? const BoxDecoration(),
                child: const SizedBox(width: 64, height: 40),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final placement in NfRingPlacement.values)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final surface in _surfaces)
              _cell(placement, BoxDecoration(color: surface)),
            _cell(placement, const BoxDecoration(gradient: _ground)),
          ],
        ),
    ],
  );
}
