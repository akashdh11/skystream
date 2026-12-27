import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

void main() {
  testWidgets(
    'spinner: white 12 % ring + accent quarter arc, sizes per device, its own boundary',
    (tester) async {
      await pumpKit(tester, const Center(child: NfSpinner()));
      expect(tester.getSize(find.byType(NfSpinner)), const Size(32, 32));
      expect(
        find.byType(NfSpinner),
        paints
          ..arc(color: const Color(0x1FFFFFFF), strokeWidth: 3)
          ..arc(color: const Color(0xFFE6E6E6), strokeWidth: 3),
      );
      expect(
        find.descendant(
          of: find.byType(NfSpinner),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      await pumpKit(
        tester,
        const Center(child: NfSpinner(size: NfSpinnerSize.l)),
        preset: FormFactorPreset.tv,
      );
      expect(tester.getSize(find.byType(NfSpinner)), const Size(36, 36));
    },
  );
  testWidgets(
    'spinner stops when TickerMode is off and keeps turning under Reduce Motion',
    (tester) async {
      await pumpKit(
        tester,
        const TickerMode(enabled: false, child: NfSpinner()),
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await pumpKit(
        tester,
        const NfSpinner(semanticLabel: 'Loading'),
        reduceMotion: true,
      );
      expect(tester.binding.hasScheduledFrame, isTrue);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    },
  );
  testWidgets(
    'skeletons are static #141414 shapes with token radii and bars, never stops or announced',
    (tester) async {
      await pumpKit(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfSkeleton.box(width: 112, height: 168),
            NfSkeleton.text(width: 80),
            NfSkeleton.text(width: 40, caption: true),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      expect(
        surfaceColor(tester, find.byType(NfSkeleton).first),
        const Color(0xFF141414),
      );
      expect(
        [
          for (final i in [1, 2])
            tester.getSize(find.byType(NfSkeleton).at(i)).height,
        ],
        [9, 7.5],
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(
        find.descendant(
          of: find.byType(NfSkeleton),
          matching: find.byType(Focus),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(NfSkeleton),
          matching: find.byType(ExcludeSemantics),
        ),
        findsNWidgets(3),
      );
    },
  );
  testWidgets(
    'NfSectionReveal: skeleton, then one 150 ms fade, and never back',
    (tester) async {
      final loading = ValueNotifier(true);
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: loading,
          builder: (c, l, _) => NfSectionReveal(
            loading: l,
            skeleton: const NfSkeleton.box(width: 100, height: 40),
            child: const Text('Row'),
          ),
        ),
      );
      expect(find.text('Row'), findsNothing);
      loading.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.text('Row'),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(
        fade.opacity.value,
        closeTo(const Cubic(0.2, 0, 0, 1).transform(.5), .05),
      );
      await tester.pumpAndSettle();
      loading.value = true;
      await tester.pump();
      expect(
        [
          find.text('Row').evaluate().length,
          find.byType(NfSkeleton).evaluate().length,
          tester.binding.hasScheduledFrame,
        ],
        [1, 0, false],
      );
    },
  );
  kitGolden(
    'nf_loading',
    () => const _LoadingSpecimen(),
  ); // spinners XS–L on dark and on white; skeleton primitives

  // Two things differ from the brief's four tests, and both are forced. The
  // first test pumps the spinner bare, and pumpKit lays a bare child out in the
  // whole window, 390 x 844 (its doc says to wrap what should keep its own
  // size in a Center), so the spinner sits in a Center there. And the lint
  // prefer_const_constructors asks for a `const` in the third test, on the
  // Column, and in the fourth, on the skeleton.
  //
  // Beyond the brief: what the four tests leave open.

  group('NfSpinner', () {
    testWidgets(
      'a ring and a quarter arc from twelve o\'clock, round at the ends, inside the box',
      (tester) async {
        await pumpKit(tester, const Center(child: NfSpinner()));
        final [ring, arc] = _arcs(tester);
        expect([ring.start, ring.sweep], [0, 2 * math.pi]);
        expect([arc.start, arc.sweep], [-math.pi / 2, math.pi / 2]);
        for (final stroke in [ring.paint, arc.paint]) {
          expect(stroke.style, PaintingStyle.stroke);
          expect(stroke.strokeWidth, 3);
          expect(stroke.maskFilter, isNull, reason: 'no blur, so no glow');
        }
        expect(arc.paint.strokeCap, StrokeCap.round);
        // The strokes lie inside the 32 dp box: the centre line is half a stroke
        // in from its edge, so the outer edge of the ring is the box's.
        expect(
          ring.rect,
          Rect.fromCircle(center: const Offset(16, 16), radius: 14.5),
        );
        expect(arc.rect, ring.rect);
        expect(ring.rect.inflate(1.5), const Rect.fromLTWH(0, 0, 32, 32));
      },
    );

    testWidgets('sizes and strokes follow the tokens of the device', (
      tester,
    ) async {
      const phone = [(16.0, 2.0), (20.0, 2.4), (32.0, 3.0), (48.0, 4.0)];
      const tv = [(12.0, 1.5), (15.0, 1.5), (24.0, 2.0), (36.0, 2.5)];
      for (final (preset, boards) in [
        (FormFactorPreset.phonePortrait, phone),
        (FormFactorPreset.tabletPortrait, phone),
        (FormFactorPreset.desktop, phone),
        (FormFactorPreset.tv, tv),
      ]) {
        for (final size in NfSpinnerSize.values) {
          final (diameter, stroke) = boards[size.index];
          await pumpKit(
            tester,
            Center(child: NfSpinner(size: size)),
            preset: preset,
          );
          final reason = '${preset.name} ${size.name}';
          expect(
            tester.getSize(find.byType(NfSpinner)),
            Size(diameter, diameter),
            reason: reason,
          );
          final [ring, arc] = _arcs(tester);
          expect(ring.paint.strokeWidth, closeTo(stroke, 1e-6), reason: reason);
          expect(arc.paint.strokeWidth, closeTo(stroke, 1e-6), reason: reason);
          expect(
            ring.rect.inflate(stroke / 2),
            rectMoreOrLessEquals(Rect.fromLTWH(0, 0, diameter, diameter)),
            reason: reason,
          );
        }
      }
    });

    testWidgets('one turn every 800 ms at a steady pace, clockwise', (
      tester,
    ) async {
      await pumpKit(tester, const Center(child: NfSpinner()));
      expect(_turned(tester), closeTo(0, .005));
      var elapsed = 0;
      for (final (ms, turned) in [
        (100, .125),
        (100, .25),
        (200, .5),
        (200, .75),
        (300, .125),
      ]) {
        await tester.pump(Duration(milliseconds: ms));
        elapsed += ms;
        expect(_turned(tester), closeTo(turned, .005), reason: '$elapsed ms');
      }
    });

    testWidgets(
      'it turns the same way and as fast in right-to-left, and under Reduce Motion',
      (tester) async {
        for (final (direction, reduceMotion) in [
          (TextDirection.ltr, false),
          (TextDirection.rtl, false),
          (TextDirection.ltr, true),
          (TextDirection.rtl, true),
        ]) {
          await pumpKit(
            tester,
            const Center(child: NfSpinner()),
            direction: direction,
            reduceMotion: reduceMotion,
          );
          await tester.pump(const Duration(milliseconds: 200));
          final reason = '${direction.name}, Reduce Motion $reduceMotion';
          expect(_turned(tester), closeTo(.25, .005), reason: reason);
          await tester.pump(const Duration(milliseconds: 200));
          expect(_turned(tester), closeTo(.5, .005), reason: reason);
          expect(tester.binding.hasScheduledFrame, isTrue, reason: reason);
        }
      },
    );

    testWidgets(
      'turning rebuilds nothing: the arc is painted from the controller',
      (tester) async {
        final rebuilt = <Widget>[];
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            rebuilt.add(element.widget);
        addTearDown(() => debugOnRebuildDirtyWidget = null);
        final spinnerSize = ValueNotifier(NfSpinnerSize.m);
        addTearDown(spinnerSize.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<NfSpinnerSize>(
            valueListenable: spinnerSize,
            builder: (context, current, _) =>
                Center(child: NfSpinner(size: current)),
          ),
        );
        rebuilt.clear();
        final before = _turned(tester);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(
          _turned(tester),
          isNot(closeTo(before, .05)),
          reason: 'it did turn',
        );
        expect(rebuilt, isEmpty);
        // The same hook sees a rebuild when there is one.
        spinnerSize.value = NfSpinnerSize.l;
        await tester.pump();
        expect(rebuilt.whereType<NfSpinner>(), hasLength(1));
      },
    );

    testWidgets(
      'a rebuild that changes nothing repaints nothing; a change repaints',
      (tester) async {
        // (onWhite, and a count that only makes the parent rebuild)
        final props = ValueNotifier<(bool, int)>((false, 0));
        addTearDown(props.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<(bool, int)>(
            valueListenable: props,
            builder: (context, value, _) =>
                Center(child: NfSpinner(onWhite: value.$1)),
          ),
        );
        CustomPainter painter() => tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(NfSpinner),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!;
        final first = painter();
        props.value = (false, 1);
        await tester.pump();
        final again = painter();
        expect(
          identical(again, first),
          isFalse,
          reason: 'a rebuild makes a new painter',
        );
        expect(again.shouldRepaint(first), isFalse);
        expect(again.shouldRebuildSemantics(first), isFalse);
        props.value = (true, 1);
        await tester.pump();
        expect(painter().shouldRepaint(again), isTrue);
        expect(painter().shouldRebuildSemantics(again), isFalse);
      },
    );

    testWidgets(
      'its painter repaints for a change of any one of its fields: the arc, the ring, the diameter and the turn (1C-10 review)',
      (tester) async {
        final props = ValueNotifier<(NfSpinnerSize, bool, Color?)>((
          NfSpinnerSize.xs,
          false,
          null,
        ));
        addTearDown(props.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<(NfSpinnerSize, bool, Color?)>(
            valueListenable: props,
            builder: (context, value, _) => Center(
              child: NfSpinner(
                size: value.$1,
                onWhite: value.$2,
                color: value.$3,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        CustomPainter painter() => tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(NfSpinner),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!;
        Future<bool> repaints((NfSpinnerSize, bool, Color?) next) async {
          final before = painter();
          props.value = next;
          await tester.pump();
          return painter().shouldRepaint(before);
        }

        const red = Color(0xFFFF0000);
        // The arc alone: a colour of its own.
        expect(await repaints((NfSpinnerSize.xs, false, red)), isTrue);
        // The ring alone: onWhite, with the arc's colour kept.
        expect(await repaints((NfSpinnerSize.xs, true, red)), isTrue);
        // The diameter alone: a TV's extra-small and small share a stroke,
        // 1.5 dp, and differ in size, 12 and 15.
        expect(await repaints((NfSpinnerSize.s, true, red)), isTrue);
        // Nothing: the same spinner built again.
        expect(await repaints((NfSpinnerSize.s, true, red)), isFalse);
        // The turn alone: another spinner's controller.
        final mine = painter();
        await pumpKit(
          tester,
          const Center(
            child: NfSpinner(size: NfSpinnerSize.s, onWhite: true, color: red),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(painter().shouldRepaint(mine), isTrue);
      },
    );

    testWidgets(
      'on white the ring is NfColors.spinnerRingOnWhite, a token (1C-10 review)',
      (tester) async {
        await pumpKit(tester, const Center(child: NfSpinner(onWhite: true)));
        final [ring, _] = _arcs(tester);
        expectColor(
          ring.paint.color,
          const NfColors().spinnerRingOnWhite.toARGB32(),
        );
        expectColor(const NfColors().spinnerRingOnWhite, 0x26000000);
      },
    );

    testWidgets('TickerMode off mutes the turn, and on starts it again', (
      tester,
    ) async {
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: enabled,
          builder: (context, on, _) => TickerMode(
            enabled: on,
            child: const Center(child: NfSpinner()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_turned(tester), 0, reason: 'muted, it stays where it began');

      enabled.value = true;
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 16)); // the first tick
      final first = _turned(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect((_turned(tester) - first) % 1, closeTo(.125, .005));

      enabled.value = false;
      await tester.pump();
      final held = _turned(tester);
      // The ticker left a request for a frame behind when it was muted; that
      // frame is empty and nothing asks for another.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_turned(tester), held);
    });

    testWidgets('it leaves no ticker behind when it goes', (tester) async {
      await pumpKit(tester, const Center(child: NfSpinner()));
      await pumpKit(tester, const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets(
      'onWhite: a black arc on a ring of black at 15 %; color changes the arc alone',
      (tester) async {
        Future<(Color, Color)> colours(NfSpinner spinner) async {
          await pumpKit(tester, Center(child: spinner));
          final [ring, arc] = _arcs(tester);
          return (ring.paint.color, arc.paint.color);
        }

        final (ring, arc) = await colours(const NfSpinner());
        expectColor(ring, 0x1FFFFFFF);
        expectColor(arc, 0xFFE6E6E6);
        final (whiteRing, whiteArc) = await colours(
          const NfSpinner(onWhite: true),
        );
        expectColor(whiteRing, 0x26000000);
        expectColor(whiteArc, 0xFF000000);
        const red = Color(0xFFFF0000);
        final (ownRing, ownArc) = await colours(const NfSpinner(color: red));
        expectColor(ownRing, 0x1FFFFFFF);
        expectColor(ownArc, 0xFFFF0000);
        final (bothRing, bothArc) = await colours(
          const NfSpinner(onWhite: true, color: red),
        );
        expectColor(bothRing, 0x26000000);
        expectColor(bothArc, 0xFFFF0000);
      },
    );

    testWidgets('the arc is the person\'s accent', (tester) async {
      final own = NfTokens.forDevice(DeviceClass.phone)
          .copyWith(colors: const NfColors(accent: Color(0xFF3DD68C)));
      await pumpKit(
        tester,
        Theme(
          data: NfTheme.build(device: DeviceClass.phone)
              .copyWith(extensions: [own]),
          child: const Center(child: NfSpinner()),
        ),
      );
      expectColor(_arcs(tester).last.paint.color, 0xFF3DD68C);
    });

    testWidgets(
      'a parent that forces a larger box gets the spinner at its size in the middle',
      (tester) async {
        await pumpKit(
          tester,
          const Center(
            child: SizedBox.square(dimension: 100, child: NfSpinner()),
          ),
        );
        expect(tester.getSize(find.byType(NfSpinner)), const Size(100, 100));
        expect(
          _arcs(tester).first.rect,
          Rect.fromCircle(center: const Offset(50, 50), radius: 14.5),
        );
      },
    );

    testWidgets(
      'without a label it says nothing; with one it is a live loading spinner',
      (tester) async {
        await pumpKit(tester, const Center(child: NfSpinner()));
        expect(
          find.descendant(
            of: find.byType(NfSpinner),
            matching: find.byType(Semantics),
          ),
          findsNothing,
        );
        await pumpKit(
          tester,
          const Center(child: NfSpinner(semanticLabel: 'Loading')),
        );
        expect(
          tester.getSemantics(find.byType(NfSpinner)),
          isSemantics(
            label: 'Loading',
            isLiveRegion: true,
            role: SemanticsRole.loadingSpinner,
          ),
        );
      },
    );
  });

  group('NfSkeleton', () {
    testWidgets(
      'a box, a text bar and a circle take their sizes, corners and fill from the tokens',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final (preset, card, bar) in [
            (FormFactorPreset.phonePortrait, 12.0, 6.0),
            (FormFactorPreset.desktop, 12.0, 6.0),
            (FormFactorPreset.tv, 9.0, 4.5),
          ]) {
            await pumpKit(
              tester,
              const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfSkeleton.box(width: 112, height: 168),
                  NfSkeleton.box(width: 60, height: 20, radius: 4),
                  NfSkeleton.text(width: 80),
                  NfSkeleton.circle(size: 40),
                ],
              ),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            final shapes = find.byType(NfSkeleton);
            expect(
              [for (var i = 0; i < 4; i++) tester.getSize(shapes.at(i)).width],
              [112, 60, 80, 40],
              reason: reason,
            );
            expect(
              [
                tester.getSize(shapes.at(0)).height,
                tester.getSize(shapes.at(1)).height,
                tester.getSize(shapes.at(3)).height,
              ],
              [168, 20, 40],
              reason: reason,
            );
            expect(
              [
                for (var i = 0; i < 4; i++)
                  _decoration(tester, shapes.at(i)).borderRadius,
              ],
              [
                BorderRadius.circular(card),
                BorderRadius.circular(4),
                BorderRadius.circular(bar),
                null,
              ],
              reason: reason,
            );
            expect(
              _decoration(tester, shapes.at(3)).shape,
              BoxShape.circle,
              reason: reason,
            );
            for (var i = 0; i < 4; i++) {
              expect(
                surfaceColor(tester, shapes.at(i)),
                const Color(0xFF141414),
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a text bar is 0.75 of its type size, the size the text scale makes it, and a TV ignores the scale',
      (tester) async {
        Future<List<double>> bars(
          FormFactorPreset preset,
          double textScale,
        ) async {
          await pumpKit(
            tester,
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfSkeleton.text(width: 80),
                NfSkeleton.text(width: 40, caption: true),
              ],
            ),
            preset: preset,
            textScale: textScale,
          );
          return [
            for (var i = 0; i < 2; i++)
              tester.getSize(find.byType(NfSkeleton).at(i)).height,
          ];
        }

        // The body is 15 and the caption 12 on a phone, 16 and 13 on a desktop,
        // and 12 and 10 on a TV.
        expect(await bars(FormFactorPreset.phonePortrait, 1), [11.25, 9]);
        expect(await bars(FormFactorPreset.desktop, 1), [12, 9.75]);
        expect(await bars(FormFactorPreset.tv, 1), [9, 7.5]);
        expect(await bars(FormFactorPreset.phonePortrait, 2), [22.5, 18]);
        expect(await bars(FormFactorPreset.phonePortrait, 3), [
          22.5,
          18,
        ], reason: 'the kit stops at 200 %');
        expect(await bars(FormFactorPreset.tv, 2), [
          9,
          7.5,
        ], reason: 'a TV ignores the system font size');
      },
    );

    testWidgets(
      'a page of skeletons draws one frame and schedules none, and takes no focus',
      (tester) async {
        await pumpKit(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfSkeleton.box(width: 50, height: 50),
              NfSkeleton.text(width: 50),
              NfSkeleton.circle(size: 20),
            ],
          ),
        );
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.binding.transientCallbackCount, 0);
        expect(
          find.descendant(
            of: find.byType(NfSkeleton),
            matching: find.byType(AnimatedBuilder),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(NfSkeleton),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(NfSkeleton),
            matching: find.byType(Semantics),
          ),
          findsNothing,
        );
        expect(
          find.bySemanticsLabel(RegExp('.')),
          findsNothing,
          reason: 'nothing to announce',
        );
      },
    );
  });

  group('NfSectionReveal', () {
    testWidgets(
      'while it loads it shows the skeleton, does not build the content and schedules no frame',
      (tester) async {
        var built = 0;
        await pumpKit(
          tester,
          _section(ValueNotifier(true), onInit: () => built++),
        );
        expect(find.byType(NfSkeleton), findsOneWidget);
        expect(find.byType(_Probe), findsNothing);
        expect(built, 0);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.binding.transientCallbackCount, 0);
      },
    );

    for (final direction in TextDirection.values) {
      testWidgets(
        'the fade is 150 ms on the standard curve, and then nothing runs · ${direction.name}',
        (tester) async {
          final loading = ValueNotifier(true);
          addTearDown(loading.dispose);
          await pumpKit(tester, _section(loading), direction: direction);
          loading.value = false;
          await tester.pump();
          expect(
            find.byType(NfSkeleton),
            findsNothing,
            reason: 'the skeleton goes in the first frame',
          );
          const curve = Cubic(0.2, 0, 0, 1);
          final seen = [_opacity(tester)];
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 15));
            seen.add(_opacity(tester));
          }
          for (var i = 0; i < seen.length; i++) {
            expect(
              seen[i],
              closeTo(curve.transform(i / 10), .01),
              reason: '${i * 15} ms',
            );
            if (i > 0) expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
          }
          expect(seen.first, 0);
          expect(seen[9], lessThan(1), reason: 'still fading at 135 ms');
          expect(seen[10], 1, reason: 'clear at 150 ms');
          // A controller ends on the first frame after its duration.
          await tester.pump(const Duration(milliseconds: 1));
          expect(tester.binding.hasScheduledFrame, isFalse);
          expect(tester.binding.transientCallbackCount, 0);
          // It has let its animation go: what is left holds a constant.
          expect(
            identical(_fadeOf(tester).opacity, kAlwaysCompleteAnimation),
            isTrue,
          );
        },
      );
    }

    testWidgets(
      'the content is built once and keeps its state when the fade ends',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        var built = 0;
        await pumpKit(tester, _section(loading, onInit: () => built++));
        loading.value = false;
        await tester.pump();
        expect(built, 1);
        final state = tester.state(find.byType(_Probe));
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(_Probe)), same(state));
        expect(built, 1);
      },
    );

    testWidgets(
      'it never goes back: a later load shows no skeleton and fades nothing',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        var built = 0;
        await pumpKit(tester, _section(loading, onInit: () => built++));
        loading.value = false;
        await tester.pump();
        await tester.pumpAndSettle();
        for (final again in [true, false, true, false]) {
          loading.value = again;
          await tester.pump();
          expect(
            find.byType(NfSkeleton),
            findsNothing,
            reason: 'loading $again',
          );
          expect(_opacity(tester), 1, reason: 'loading $again');
          expect(
            tester.binding.transientCallbackCount,
            0,
            reason: 'loading $again',
          );
        }
        await tester.pump(const Duration(milliseconds: 75));
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(built, 1);
      },
    );

    testWidgets(
      'built loaded it shows the content at once, with no fade and nothing running',
      (tester) async {
        await pumpKit(tester, _section(ValueNotifier(false)));
        expect(find.byType(NfSkeleton), findsNothing);
        expect(find.byType(_Probe), findsOneWidget);
        expect(_opacity(tester), 1);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.binding.transientCallbackCount, 0);
      },
    );

    testWidgets(
      'Reduce Motion: the content appears at once, in the frame the loading ends',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        await pumpKit(tester, _section(loading), reduceMotion: true);
        loading.value = false;
        await tester.pump();
        expect(find.byType(NfSkeleton), findsNothing);
        expect(_opacity(tester), 1);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.binding.transientCallbackCount, 0);
      },
    );

    for (final (flag, android) in [
      ('Android\'s Remove animations', true),
      ('iOS\'s Reduce Motion', false),
    ]) {
      testWidgets(
        '$flag alone shows the content at once, with no fade (1C-10 review)',
        (tester) async {
          final loading = ValueNotifier(true);
          addTearDown(loading.dispose);
          await pumpKit(tester, _section(loading));
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              FakeAccessibilityFeatures(
                disableAnimations: android,
                reduceMotion: !android,
              );
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await tester.pump();
          loading.value = false;
          await tester.pump();
          expect(_opacity(tester), 1);
          expect(tester.binding.transientCallbackCount, 0);
        },
      );
    }

    testWidgets(
      'Reduce Motion turned on after the section mounted, before its data came, is read as the loading ends',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        await pumpKit(tester, _section(loading));
        // Turned on while the skeleton shows, with nobody told (iOS's flag).
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(reduceMotion: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        loading.value = false;
        await tester.pump();
        expect(_opacity(tester), 1);
        expect(tester.binding.transientCallbackCount, 0);
      },
    );

    testWidgets(
      'the State tracks one ticker while the fade runs and none after it (1C-10 review)',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        await pumpKit(tester, _section(loading));
        String tickers() => tester
            .state(find.byType(NfSectionReveal))
            .toDiagnosticsNode()
            .getProperties()
            .singleWhere((p) => p.name == 'tickers')
            .toDescription();
        loading.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(_opacity(tester), inExclusiveRange(0, 1));
        expect(tickers(), 'tracking 1 ticker');
        await tester.pumpAndSettle();
        expect(tickers(), 'tracking 0 tickers');
      },
    );

    testWidgets(
      'a screen reader has the content from the first frame of the fade',
      (tester) async {
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        await pumpKit(tester, _section(loading));
        loading.value = false;
        await tester.pump();
        expect(_opacity(tester), 0, reason: 'still clear');
        expect(find.bySemanticsLabel('Row'), findsOneWidget);
      },
    );
  });

  group('the loading specimen', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final direction in TextDirection.values) {
        testWidgets(
          'lays out without overflow · ${preset.name} · ${direction.name}',
          (tester) async {
            // The golden tests are compared on Linux only; this one runs where the
            // goldens are skipped, so a specimen that does not lay out is found.
            await pumpKit(
              tester,
              const Center(child: _LoadingSpecimen()),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull);
            expect(
              tester.binding.hasScheduledFrame,
              isFalse,
              reason: 'the specimen is at rest',
            );
            expect(
              [
                for (final s in tester.widgetList<NfSpinner>(
                  find.byType(NfSpinner),
                ))
                  s.size,
              ],
              [...NfSpinnerSize.values, ...NfSpinnerSize.values],
            );
            expect(find.byType(NfSkeleton), findsNWidgets(4));
          },
        );
      }
    }
  });
}

/// A spinner's drawing: one of the arcs it paints.
typedef _Arc = ({Rect rect, double start, double sweep, Paint paint});

/// What the painter of the spinner in the tree draws now, in the order it draws
/// it: the ring, then the arc.
List<_Arc> _arcs(WidgetTester tester) {
  final surface = find.descendant(
    of: find.byType(NfSpinner),
    matching: find.byType(CustomPaint),
  );
  final canvas = TestRecordingCanvas();
  tester
      .widget<CustomPaint>(surface)
      .painter!
      .paint(canvas, tester.getSize(surface));
  final arcs = <_Arc>[];
  for (final call in canvas.invocations) {
    if (call.invocation.memberName != #drawArc) continue;
    final args = call.invocation.positionalArguments;
    // An arc of the stroke, never a wedge to the centre (1C-10 review).
    expect(args[3], isFalse, reason: 'useCenter');
    arcs.add((
      rect: args[0] as Rect,
      start: args[1] as double,
      sweep: args[2] as double,
      paint: args[4] as Paint,
    ));
  }
  return arcs;
}

/// How far round the arc has come from twelve o'clock, as a part of a turn.
double _turned(WidgetTester tester) =>
    (((_arcs(tester).last.start + math.pi / 2) / (2 * math.pi)) % 1 + 1) % 1;

BoxDecoration _decoration(WidgetTester tester, Finder skeleton) =>
    tester
            .widget<DecoratedBox>(
              find.descendant(
                of: skeleton,
                matching: find.byKey(const ValueKey('nf.surface')),
              ),
            )
            .decoration
        as BoxDecoration;

/// A section that reveals a [_Probe] when [loading] turns false.
Widget _section(ValueNotifier<bool> loading, {VoidCallback? onInit}) =>
    ValueListenableBuilder<bool>(
      valueListenable: loading,
      builder: (context, isLoading, _) => NfSectionReveal(
        loading: isLoading,
        skeleton: const NfSkeleton.box(width: 100, height: 40),
        child: _Probe(onInit: onInit),
      ),
    );

/// The fade round the content: the nearest `FadeTransition` above the probe.
FadeTransition _fadeOf(WidgetTester tester) => tester.widget<FadeTransition>(
  find
      .ancestor(of: find.byType(_Probe), matching: find.byType(FadeTransition))
      .first,
);

double _opacity(WidgetTester tester) => _fadeOf(tester).opacity.value;

/// The content of a section, which says when it was built.
class _Probe extends StatefulWidget {
  const _Probe({this.onInit});

  final VoidCallback? onInit;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit?.call();
  }

  @override
  Widget build(BuildContext context) =>
      Semantics(label: 'Row', child: const SizedBox(width: 20, height: 10));
}

/// The golden's specimen: the four spinners on the dark page and on the white
/// of a focused TV control, then the skeleton shapes.
class _LoadingSpecimen extends StatelessWidget {
  const _LoadingSpecimen();

  @override
  Widget build(BuildContext context) {
    final c = context.nf.colors;
    // The spinners are held at the start of their turn, so the picture does not
    // depend on how many frames the golden draws.
    Widget spinners({required bool onWhite}) => ColoredBox(
      color: onWhite ? c.text1 : c.base,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: TickerMode(
          enabled: false,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final size in NfSpinnerSize.values) ...[
                NfSpinner(size: size, onWhite: onWhite),
                const SizedBox(width: 16),
              ],
            ],
          ),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        spinners(onWhite: false),
        spinners(onWhite: true),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfSkeleton.box(width: 112, height: 168),
              SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NfSkeleton.circle(size: 40),
                  SizedBox(height: 12),
                  NfSkeleton.text(width: 120),
                  SizedBox(height: 8),
                  NfSkeleton.text(width: 72, caption: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
