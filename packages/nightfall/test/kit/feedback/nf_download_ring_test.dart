import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderCustomPaint;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const _track = Color(0x29FFFFFF);
const _accent = Color(0xFFE6E6E6);

final _ring = find.byType(NfDownloadRing);

/// Where the arc starts and how long it is, in radians, or null for no arc.
(double, double)? _arcOf(WidgetTester tester) {
  (double, double)? arc;
  final painted = find.descendant(
    of: _ring,
    matching: find.byType(CustomPaint),
  );
  expect(
    tester.renderObject<RenderCustomPaint>(painted.first),
    paints..everything((method, arguments) {
      if (method == #drawArc) {
        arc = (arguments[1] as double, arguments[2] as double);
      }
      return true;
    }),
  );
  return arc;
}

Widget _of(NfRing ring, {IconData icon = NfIcons.download, double? size}) =>
    Center(
      child: NfDownloadRing(icon: icon, ring: ring, size: size),
    );

void main() {
  testWidgets(
    'its size, its glyph and its stroke: 28, 20 and 2.5 dp, on a TV 20 and 14',
    (tester) async {
      for (final preset in FormFactorPreset.values) {
        final isTv = preset.device == DeviceClass.tv;
        await pumpKit(tester, _of(const NfRing()), preset: preset);
        expect(tester.getSize(_ring), Size.square(isTv ? 20 : 28));
        final icon = tester.widget<Icon>(find.byIcon(NfIcons.download));
        expect(icon.size, moreOrLessEquals(isTv ? 14.29 : 20, epsilon: .01));
        expect(icon.color, const Color(0xFFF5F5F5));
        expect(
          _ring,
          paints..something((method, arguments) {
            if (method != #drawCircle) return false;
            final paint = arguments[2] as Paint;
            // A Paint holds both in 32 bits.
            expect(paint.color.toARGB32(), _track.toARGB32());
            expect(paint.style, PaintingStyle.stroke);
            expect(
              paint.strokeWidth,
              moreOrLessEquals(isTv ? 20 * 2.5 / 28 : 2.5, epsilon: 1e-6),
            );
            return true;
          }),
        );
        expect(_arcOf(tester), isNull);
      }
    },
  );

  testWidgets(
    'it fills clockwise from twelve o\'clock, right to left too, and a step asks for one frame',
    (tester) async {
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          _of(const NfRing(progress: .25)),
          direction: direction,
        );
        expect(_arcOf(tester), (-math.pi / 2, math.pi / 2));
        expect(_ring, paints..arc(color: _accent, strokeWidth: 2.5));
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
      await pumpKit(tester, _of(const NfRing(progress: .5)));
      expect(_arcOf(tester), (-math.pi / 2, math.pi));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'a quarter turns while the progress is unknown, and only then a frame is asked for',
    (tester) async {
      await pumpKit(tester, _of(const NfRing(progress: null)));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      final (start, length) = _arcOf(tester)!;
      expect(start, moreOrLessEquals(0, epsilon: .001));
      expect(length, math.pi / 2);
      // Known now: it stands.
      await pumpKit(tester, _of(const NfRing(progress: .1)));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_arcOf(tester)!.$1, -math.pi / 2);
      // And unknown again.
      await pumpKit(tester, _of(const NfRing(progress: null)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isTrue);
      // Under another page it rests.
      await pumpKit(
        tester,
        TickerMode(enabled: false, child: _of(const NfRing(progress: null))),
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('under Reduce Motion the quarter stands still', (tester) async {
    await pumpKit(
      tester,
      _of(const NfRing(progress: null)),
      reduceMotion: true,
    );
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_arcOf(tester), (-math.pi / 2, math.pi / 2));
  });

  testWidgets(
    'its text takes the glyph\'s place where it can be read, and never grows the ring',
    (tester) async {
      const ring = NfRing(progress: .37, text: '37%');
      final text = find.text('37%');
      await pumpKit(tester, _of(ring));
      expect(text, findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      expect(tester.getSize(text).height, greaterThanOrEqualTo(9));
      expect(tester.getSize(text).width, lessThanOrEqualTo(23));
      // Too small a ring, large text, and a text that is too long for it.
      await pumpKit(tester, _of(ring, size: 20));
      expect(text, findsNothing);
      expect(find.byIcon(NfIcons.download), findsOneWidget);
      await pumpKit(tester, _of(ring), preset: FormFactorPreset.tv);
      expect(text, findsNothing);
      await pumpKit(tester, _of(const NfRing(progress: 1, text: '100 000')));
      expect(find.byType(Text), findsNothing);
      await pumpKit(tester, _of(ring), textScale: 2);
      expect(text, findsNothing);
      expect(tester.getSize(_ring), const Size.square(28));
      expect(tester.getSize(find.byType(Icon)), const Size.square(20));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a tone has a disc in the ring\'s place', (tester) async {
    for (final (tone, disc, glyph) in const [
      (NfRingTone.success, Color(0x243DD68C), Color(0xFF3DD68C)),
      (NfRingTone.danger, Color(0x24FF5D5D), Color(0xFFFF8A8A)),
    ]) {
      await pumpKit(tester, _of(NfRing(progress: .4, tone: tone)));
      expect(_ring, paints..circle(color: disc, style: PaintingStyle.fill));
      expect(_arcOf(tester), isNull);
      expect(tester.widget<Icon>(find.byType(Icon)).color, glyph);
    }
  });

  testWidgets(
    'a step paints the ring alone, and one at rest has no layer of its own',
    (tester) async {
      Finder layer() =>
          find.descendant(of: _ring, matching: find.byType(RepaintBoundary));
      for (final (progress, count) in [
        (0.0, 0),
        (.37, 1),
        (null, 1),
        (1.0, 0),
      ]) {
        await pumpKit(
          tester,
          TickerMode(enabled: false, child: _of(NfRing(progress: progress))),
        );
        expect(layer(), findsNWidgets(count), reason: '$progress');
      }
    },
  );

  testWidgets(
    'a button has it in its glyph\'s place, black on a TV\'s white, and stays as wide',
    (tester) async {
      Widget button(NfRing? ring) => Center(
        child: NfButton(
          label: 'Downloading',
          icon: NfIcons.download,
          ring: ring,
          size: NfButtonSize.l,
          stopId: 'it',
          onPressed: () {},
        ),
      );
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(tester, button(null), preset: preset);
        final size = tester.getSize(find.byType(NfButton));
        final glyph = tester.getSize(find.byType(Icon));
        await pumpKit(
          tester,
          button(const NfRing(progress: .37)),
          preset: preset,
        );
        expect(tester.getSize(find.byType(NfButton)), size);
        expect(tester.getSize(_ring), glyph);
        expect(
          _ring,
          paints
            ..circle(color: _track)
            ..arc(color: _accent),
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        _ring,
        paints
          ..circle(color: const Color(0x26000000))
          ..arc(color: const Color(0xFF000000)),
      );
    },
  );

  testWidgets('an icon button has it too, with the name that it is given', (
    tester,
  ) async {
    var pressed = 0;
    await pumpKit(
      tester,
      Center(
        child: NfIconButton(
          icon: NfIcons.download,
          ring: const NfRing(progress: .37, text: '37%'),
          tooltip: 'Downloading 37%',
          name: 'Downloading, 37 percent, S1 E4',
          onPressed: () => pressed++,
        ),
      ),
    );
    expect(tester.getSize(_ring), const Size.square(28));
    expect(
      find.bySemanticsLabel('Downloading, 37 percent, S1 E4'),
      findsOneWidget,
    );
    await tester.tap(find.byType(NfIconButton));
    expect(pressed, 1);
  });

  testWidgets('golden: how a download goes', (tester) async {
    await pumpKit(
      tester,
      const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 16,
        children: [
          NfDownloadRing(icon: NfIcons.download),
          NfDownloadRing(
            icon: NfIcons.download,
            ring: NfRing(progress: .37, text: '37%'),
          ),
          NfDownloadRing(icon: NfIcons.pause, ring: NfRing(progress: .37)),
          NfDownloadRing(icon: NfIcons.clock, ring: NfRing(progress: .37)),
          NfDownloadRing(
            icon: NfIcons.check,
            ring: NfRing(tone: NfRingTone.success),
          ),
          NfDownloadRing(
            icon: NfIcons.alert,
            ring: NfRing(tone: NfRingTone.danger),
          ),
        ],
      ),
    );
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('../../goldens/nf_download_ring.png'),
    );
  }, skip: skipGoldens);
}
