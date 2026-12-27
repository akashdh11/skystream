import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const Color _accent = Color(0xFFE6E6E6);
const Color _dark = Color(0xFF0D0D0D);

/// The thumb as the switch paints it: its centre in the track and its radius.
({Offset centre, double radius}) _thumb(WidgetTester tester) {
  late ({Offset centre, double radius}) thumb;
  expect(
    find.byType(NfSwitch),
    paints..something((method, arguments) {
      if (method != #drawCircle) return false;
      thumb = (centre: arguments[0] as Offset, radius: arguments[1] as double);
      return true;
    }),
  );
  return thumb;
}

RRect _track(double width, double height) =>
    RRect.fromLTRBR(0, 0, width, height, Radius.circular(height / 2));

/// Painted straight onto the canvas: a fade is in the colours, and never in a
/// `saveLayer`.
final Matcher _paintsNoLayer = isNot(
  paints..something((method, _) => method == #saveLayer),
);

void main() {
  testWidgets("a switch is 52 × 32, and 39 × 24 dp on a TV", (tester) async {
    for (final (preset, size) in const [
      (FormFactorPreset.phonePortrait, Size(52, 32)),
      (FormFactorPreset.tabletLandscape, Size(52, 32)),
      (FormFactorPreset.desktop, Size(52, 32)),
      (FormFactorPreset.tv, Size(39, 24)),
    ]) {
      await pumpKit(
        tester,
        const Center(child: NfSwitch(true)),
        preset: preset,
      );
      expect(tester.getSize(find.byType(NfSwitch)), size, reason: preset.name);
    }
  });

  testWidgets(
    'on, a dark thumb lies at the end of an accent track; off, a small grey one at the start of an outlined dark track',
    (tester) async {
      await pumpKit(tester, const Center(child: NfSwitch(true)));
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(52, 32), color: _accent)
          ..circle(x: 36, y: 16, radius: 12, color: _dark),
      );
      // An accent track needs no outline.
      expect(find.byType(NfSwitch), isNot(paints..drrect()));

      await pumpKit(tester, const Center(child: NfSwitch(false)));
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(52, 32), color: const Color(0xFF1A1A1A))
          ..drrect(
            outer: _track(52, 32),
            inner: _track(52, 32).deflate(2),
            color: const Color(0xFF3D3D3D),
          )
          ..circle(x: 16, y: 16, radius: 8, color: const Color(0xFF808080)),
      );

      await pumpKit(
        tester,
        const Center(child: NfSwitch(true)),
        preset: FormFactorPreset.tv,
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(39, 24), color: _accent)
          ..circle(x: 27, y: 12, radius: 9, color: _dark),
      );
      await pumpKit(
        tester,
        const Center(child: NfSwitch(false)),
        preset: FormFactorPreset.tv,
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(39, 24))
          ..drrect(outer: _track(39, 24), inner: _track(39, 24).deflate(1.5))
          ..circle(x: 12, y: 12, radius: 6),
      );
    },
  );

  testWidgets("the accent is the person's own", (tester) async {
    const blue = Color(0xFF8AB4F8);
    await pumpKit(
      tester,
      Builder(
        builder: (context) => Theme(
          data: Theme.of(context).copyWith(
            extensions: [
              context.nf.copyWith(colors: const NfColors(accent: blue)),
            ],
          ),
          child: const Center(child: NfSwitch(true)),
        ),
      ),
    );
    expect(find.byType(NfSwitch), paints..rrect(color: blue));
  });

  testWidgets(
    'on the white of a focused TV row it is black and white, on and off told apart by place and fill',
    (tester) async {
      await pumpKit(
        tester,
        const Center(child: NfSwitch(true, onWhite: true)),
        preset: FormFactorPreset.tv,
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(39, 24), color: const Color(0xFF000000))
          ..circle(x: 27, y: 12, radius: 9, color: const Color(0xFFF5F5F5)),
      );
      await pumpKit(
        tester,
        const Center(child: NfSwitch(false, onWhite: true)),
        preset: FormFactorPreset.tv,
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(rrect: _track(39, 24), color: const Color(0x14000000))
          ..drrect(color: const Color(0xFF5C5C5C))
          ..circle(x: 12, y: 12, radius: 6, color: const Color(0xFF5C5C5C)),
      );
    },
  );

  testWidgets(
    'of a disabled row it is drawn at 38 %, by its colours and not by a layer',
    (tester) async {
      Color faded(int rgb) => Color(0xFF000000 | rgb).withValues(alpha: .38);
      await pumpKit(
        tester,
        const Center(child: NfSwitch(true, enabled: false)),
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(color: faded(0xE6E6E6))
          // The card shows through the thumb, so it is the card's own colour.
          ..circle(x: 36, y: 16, radius: 12, color: _dark),
      );
      expect(find.byType(NfSwitch), _paintsNoLayer);
      await pumpKit(
        tester,
        const Center(child: NfSwitch(false, enabled: false)),
      );
      expect(
        find.byType(NfSwitch),
        paints
          ..rrect(color: faded(0x1A1A1A))
          ..drrect(color: faded(0x3D3D3D))
          ..circle(x: 16, y: 16, radius: 8, color: faded(0x808080)),
      );
      expect(find.byType(NfSwitch), _paintsNoLayer);
    },
  );

  testWidgets('in right-to-left on is at the left and off at the right', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const Center(child: NfSwitch(true)),
      direction: TextDirection.rtl,
    );
    expect(_thumb(tester).centre, const Offset(16, 16));
    expect(_thumb(tester).radius, 12);
    await pumpKit(
      tester,
      const Center(child: NfSwitch(false)),
      direction: TextDirection.rtl,
    );
    expect(_thumb(tester).centre, const Offset(36, 16));
    expect(_thumb(tester).radius, 8);
  });

  testWidgets(
    'a switch that is built on stands on: only a change slides it, in 240 ms',
    (tester) async {
      final on = ValueNotifier<bool>(true);
      addTearDown(on.dispose);
      await pumpKit(
        tester,
        Center(
          child: ValueListenableBuilder<bool>(
            valueListenable: on,
            builder: (_, value, _) => NfSwitch(value),
          ),
        ),
      );
      expect(_thumb(tester).centre.dx, 36);
      expect(tester.binding.hasScheduledFrame, isFalse);

      on.value = false;
      await tester.pump(); // the slide starts
      expect(_thumb(tester).centre.dx, 36);
      await tester.pump(const Duration(milliseconds: 40));
      final under = _thumb(tester);
      expect(under.centre.dx, inExclusiveRange(16, 36));
      expect(under.centre.dy, 16);
      expect(under.radius, inExclusiveRange(8, 12));
      await tester.pump(const Duration(milliseconds: 199));
      expect(_thumb(tester).centre.dx, greaterThan(16));
      await tester.pump(const Duration(milliseconds: 1));
      expect(_thumb(tester).centre.dx, 16);
      expect(_thumb(tester).radius, 8);
      // A controller stops in the first frame after its time, and then nothing
      // asks for another.
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'with Reduce Motion the thumb is at its new place in the next frame',
    (tester) async {
      controllersAtFullLength();
      final on = ValueNotifier<bool>(false);
      addTearDown(on.dispose);
      await pumpKit(
        tester,
        Center(
          child: ValueListenableBuilder<bool>(
            valueListenable: on,
            builder: (_, value, _) => NfSwitch(value),
          ),
        ),
        reduceMotion: true,
      );
      expect(_thumb(tester).centre.dx, 16);
      on.value = true;
      await tester.pump();
      expect(_thumb(tester).centre.dx, 36);
      expect(_thumb(tester).radius, 12);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'what is on the screen follows its value, the white under it and whether it is enabled',
    (tester) async {
      final frame = GlobalKey();
      final look = ValueNotifier<NfSwitch>(const NfSwitch(false));
      addTearDown(look.dispose);
      await pumpKit(
        tester,
        Center(
          child: RepaintBoundary(
            key: frame,
            child: ColoredBox(
              color: _dark,
              child: ValueListenableBuilder<NfSwitch>(
                valueListenable: look,
                builder: (_, look, _) => look,
              ),
            ),
          ),
        ),
      );
      // The grey of the track over its middle, read from the picture on the
      // screen and not from the painter.
      Future<int> track() async {
        final boundary =
            frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = (await image.toByteData())!;
          final grey = data.getUint8((3 * image.width + 26) * 4);
          image.dispose();
          return grey;
        }))!;
      }

      expect(await track(), 0x1A);
      look.value = const NfSwitch(true);
      await tester.pumpAndSettle();
      expect(await track(), 0xE6);
      look.value = const NfSwitch(true, onWhite: true);
      await tester.pump();
      expect(await track(), 0x00);
      look.value = const NfSwitch(true, enabled: false);
      await tester.pump();
      // The accent at 38 % over the card.
      expect(await track(), inInclusiveRange(0x5E, 0x61));
    },
  );

  testWidgets(
    'it is a drawing: a tap goes through it, focus passes it and nothing is read',
    (tester) async {
      var taps = 0;
      await pumpKit(
        tester,
        Center(
          child: GestureDetector(
            onTap: () => taps++,
            child: const NfSwitch(true),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.tap(find.byType(NfSwitch));
      expect(taps, 1);
      await press(tester, 'R');
      expect(focusedStopId(), isNull);
      expect(
        find.descendant(
          of: find.byType(NfSwitch),
          matching: find.byWidgetPredicate(
            (w) => w is Focus || w is Semantics || w is Listener,
          ),
        ),
        findsNothing,
      );
    },
  );
}
