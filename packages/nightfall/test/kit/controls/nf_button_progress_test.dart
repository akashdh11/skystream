// How far what a button goes on with has come (the owner, 29 December 2026): a ring round
// its sign, and how much is left after its label.
import 'package:flutter/rendering.dart'
    show RenderCustomPaint, RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/feedback/nf_ring_painter.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/tokens/nf_colors.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const _label = 'Resume S1 E3';
const _spoken = 'Resume S1 E3, 40% watched, 36 minutes left';
const _words = '36 min left';
final _ring = find.byKey(const ValueKey<String>('nf.button.progress'));
final _surface = find.byKey(const ValueKey<String>('nf.surface'));

/// What the ring is painted with.
NfRingPainter _painted(WidgetTester tester) =>
    tester
            .renderObject<RenderCustomPaint>(
              find.descendant(
                of: _ring,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is CustomPaint && widget.painter is NfRingPainter,
                ),
              ),
            )
            .painter!
        as NfRingPainter;

Color _inkOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color!;

void main() {
  Widget button({
    double value = .4,
    String? left = _words,
    double? width,
    bool autofocus = false,
    NfButtonStyle style = NfButtonStyle.filled,
  }) => Center(
    child: SizedBox(
      width: width,
      child: NfButton(
        label: _label,
        semanticLabel: _spoken,
        onPressed: () {},
        icon: NfIcons.play,
        style: style,
        size: NfButtonSize.l,
        autofocus: autofocus,
        progress: NfButtonProgress(value: value, left: left),
      ),
    ),
  );

  testWidgets(
    "the ring stands round the sign at the button's round end, as far from "
    'its side as from over and under it, then the label and the words, and widthOf '
    'says how wide all of it is',
    (tester) async {
      for (final (preset, size, gap, end) in [
        (FormFactorPreset.phonePortrait, 28.0, 8.0, 13.0),
        (FormFactorPreset.tabletPortrait, 30.0, 10.0, 20.0),
        (FormFactorPreset.desktop, 30.0, 10.0, 20.0),
        (FormFactorPreset.tv, 24.0, 8.0, 18.0),
      ]) {
        for (final left in [_words, null]) {
          final why = '${preset.name} $left';
          await pumpKit(tester, button(left: left), preset: preset);
          final face = tester.getRect(_surface);
          final ring = tester.getRect(_ring);
          expect(ring.size, Size.square(size), reason: why);
          for (final room in [
            ring.left - face.left,
            ring.top - face.top,
            face.bottom - ring.bottom,
          ]) {
            expect(room, closeTo((face.height - size) / 2, .01), reason: why);
          }
          final sign = tester.getRect(find.byIcon(NfIcons.play));
          expect(sign.width, closeTo(size * 4 / 7, .01), reason: why);
          expect(sign.center.dx, closeTo(ring.center.dx, .01), reason: why);
          expect(sign.center.dy, closeTo(ring.center.dy, .01), reason: why);
          final label = tester.getRect(find.text(_label));
          expect(label.left - ring.right, closeTo(gap, .1), reason: why);
          var last = label.right;
          if (left == null) {
            expect(find.textContaining('36 min'), findsNothing, reason: why);
          } else {
            final words = tester.getRect(find.text(left));
            expect(words.left - label.right, closeTo(gap, .1), reason: why);
            // One line for both, so their letters stand on one foot.
            expect(words.top, closeTo(label.top, .01), reason: why);
            expect(words.bottom, closeTo(label.bottom, .01), reason: why);
            final [labelLine, wordsLine] = [
              for (final text in [_label, left])
                tester.widget<Text>(find.text(text)).strutStyle,
            ];
            expect(wordsLine, labelLine, reason: why);
            last = words.right;
          }
          expect(face.right - last, closeTo(end, .1), reason: why);
          final width = NfButton.widthOf(
            tester.element(find.byType(NfButton)),
            _label,
            style: NfButtonStyle.filled,
            size: NfButtonSize.l,
            icon: true,
            progress: NfButtonProgress(value: .4, left: left),
          );
          expect(face.width, closeTo(width, .5), reason: why);
        }
      }
    },
  );

  testWidgets(
    'in a wider button they stay together, evenly apart, and stand in the '
    'middle',
    (tester) async {
      for (final (preset, gap) in [
        (FormFactorPreset.phonePortrait, 8.0),
        (FormFactorPreset.desktop, 10.0),
        (FormFactorPreset.tv, 8.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final left in [_words, null]) {
            final why = '${preset.name} ${direction.name} $left';
            await pumpKit(
              tester,
              button(width: 340, left: left),
              preset: preset,
              direction: direction,
            );
            final face = tester.getRect(_surface);
            final parts = [
              tester.getRect(_ring),
              tester.getRect(find.text(_label)),
              if (left != null) tester.getRect(find.text(left)),
            ];
            final ordered = direction == TextDirection.ltr
                ? parts
                : parts.reversed.toList();
            for (var i = 1; i < ordered.length; i++) {
              expect(
                ordered[i].left - ordered[i - 1].right,
                closeTo(gap, .1),
                reason: why,
              );
            }
            expect(
              ordered.first.left - face.left,
              closeTo(face.right - ordered.last.right, .1),
              reason: why,
            );
            expect(parts.first.center.dy, closeTo(face.center.dy, .1));
          }
        }
      }
    },
  );

  testWidgets(
    'it takes the room of its two ends only where it needs it: the ring '
    'reaches the round end last',
    (tester) async {
      await pumpKit(tester, button());
      final own = tester.getSize(_surface).width;
      for (final (more, start, end) in [
        (0.0, 10.0, 13.0),
        (2.0, 12.0, 13.0),
        (3.0, 13.0, 13.0),
        (9.0, 16.0, 16.0),
      ]) {
        await pumpKit(tester, button(width: own + more));
        final face = tester.getRect(_surface);
        expect(
          tester.getRect(_ring).left - face.left,
          closeTo(start, .1),
          reason: '$more',
        );
        expect(
          face.right - tester.getRect(find.text(_words)).right,
          closeTo(end, .1),
          reason: '$more',
        );
      }
    },
  );

  testWidgets(
    'the ring is as full as was seen: a dot at the least, and closed only '
    'at the end',
    (tester) async {
      for (final (value, share) in [
        (0.4, closeTo(.4, .0001)),
        (0.0, inExclusiveRange(0, .02)),
        (0.001, inExclusiveRange(0, .02)),
        (0.85, closeTo(.85, .0001)),
        (0.999, inInclusiveRange(.9, .95)),
        (1.0, equals(1)),
        (1.4, equals(1)),
      ]) {
        await pumpKit(tester, button(value: value));
        expect(_painted(tester).progress, share, reason: '$value');
      }
    },
  );

  testWidgets(
    'it fills clockwise from the top, whichever way people read, and has '
    'no layer of its own',
    (tester) async {
      for (final direction in TextDirection.values) {
        const drawn = ValueKey<String>('drawn');
        await pumpKit(
          tester,
          RepaintBoundary(key: drawn, child: button(value: .4)),
          direction: direction,
        );
        final ring = tester.getRect(_ring);
        final edge = ring.width / 2 - 1.25;
        final picture = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(drawn),
        );
        final (wide, bytes) = (await tester.runAsync(() async {
          final image = await picture.toImage();
          return (image.width, (await image.toByteData())!);
        }))!;
        // How light the ring is there: 0 is the ink of a white button.
        int at(Offset by) {
          final point = picture.globalToLocal(ring.center + by * edge);
          return bytes.getUint8(
            (point.dy.floor() * wide + point.dx.floor()) * 4,
          );
        }

        // Four tenths of the way round it is past three and not yet at nine.
        expect(at(const Offset(1, 0)), lessThan(20), reason: direction.name);
        expect(
          at(const Offset(-1, 0)),
          greaterThan(150),
          reason: direction.name,
        );
        expect(
          find.descendant(
            of: find.byType(NfButton),
            matching: find.byType(RepaintBoundary),
          ),
          findsNothing,
        );
      }
    },
  );

  testWidgets("all of it is in the content's colour, on a white face and on a "
      "TV's dark one", (tester) async {
    const colors = NfColors();
    for (final (preset, style, autofocus, ink, words) in [
      (
        FormFactorPreset.phonePortrait,
        NfButtonStyle.filled,
        false,
        colors.onWhite1,
        colors.onWhite2,
      ),
      (
        FormFactorPreset.tv,
        NfButtonStyle.tonal,
        true,
        colors.onWhite1,
        colors.onWhite2,
      ),
      (
        FormFactorPreset.tv,
        NfButtonStyle.tonal,
        false,
        colors.text1,
        colors.text1,
      ),
    ]) {
      await pumpKit(
        tester,
        button(style: style, autofocus: autofocus),
        preset: preset,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final why = '${preset.name} focused $autofocus';
      final painted = _painted(tester);
      expect(painted.arc, ink, reason: why);
      expect(painted.track.withValues(alpha: 1), ink, reason: why);
      expect(painted.track.a, closeTo(.16, .005), reason: why);
      expect(tester.widget<Icon>(find.byIcon(NfIcons.play)).color, ink);
      expect(_inkOf(tester, _words), words, reason: why);
    }
  });

  testWidgets('a screen reader hears it once, with the name', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final left in [_words, null]) {
      await pumpKit(tester, button(left: left));
      expect(
        [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.label,
        ],
        [_spoken],
        reason: '$left',
      );
    }
    semantics.dispose();
  });
}
