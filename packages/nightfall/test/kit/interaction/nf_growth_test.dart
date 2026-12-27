// How far a focused button grows on a TV: by a tenth, but past its box by no more than
// 8 dp at each end, so that however wide it is it lies over nothing beside it (the title
// page's Resume, 29 December 2026).
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/interaction/nf_growth.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

final _surface = find.byKey(const ValueKey<String>('nf.surface'));

/// The button as it is drawn, and its box.
(Rect drawn, Rect box) _button(WidgetTester tester) => (
  tester.getRect(
    find.descendant(of: find.byType(NfButton), matching: _surface).first,
  ),
  tester.getRect(find.byType(NfButton)),
);

void main() {
  Widget button({double? width, String label = 'Go', bool autofocus = true}) =>
      Center(
        child: SizedBox(
          width: width,
          child: NfButton(
            label: label,
            onPressed: () {},
            size: NfButtonSize.l,
            autofocus: autofocus,
          ),
        ),
      );

  testWidgets(
    'it grows by a tenth up to 160 dp of width, and past that by 8 dp at '
    'each end, about its middle and as much in its height',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final (width, reach) in [
          (80.0, 4.0),
          (160.0, 8.0),
          (161.0, 8.0),
          (252.0, 8.0),
          (420.0, 8.0),
        ]) {
          final why = '$width ${direction.name}';
          await pumpKit(
            tester,
            button(width: width),
            preset: FormFactorPreset.tv,
            direction: direction,
          );
          await tester.pumpAndSettle();
          final (drawn, box) = _button(tester);
          expect(box.width, width, reason: why);
          expect(box.left - drawn.left, closeTo(reach, .01), reason: why);
          expect(drawn.right - box.right, closeTo(reach, .01), reason: why);
          expect(drawn.center.dy, closeTo(box.center.dy, .01), reason: why);
          expect(
            drawn.height / box.height,
            closeTo(drawn.width / box.width, .001),
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'it keeps to that while its words change under the focus, and OK held '
    'settles it to its own size',
    (tester) async {
      for (final label in [
        'Play',
        'Resume S10 E12 and a good deal more than that',
        'Go',
      ]) {
        await pumpKit(
          tester,
          button(label: label),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        final (drawn, box) = _button(tester);
        expect(
          box.left - drawn.left,
          closeTo((box.width * .05).clamp(0, 8), .01),
          reason: label,
        );
      }
      await pumpKit(tester, button(width: 300), preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      final (held, box) = _button(tester);
      expect(held, box);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(_button(tester).$1.width, closeTo(316, .01));
    },
  );

  testWidgets('a wide one takes as long as a narrow one, and builds nothing on '
      'its way', (tester) async {
    /// How much of its growth is there after each 50 ms.
    Future<List<double>> way(double width) async {
      await pumpKit(tester, button(width: width), preset: FormFactorPreset.tv);
      final shares = <double>[];
      for (var i = 0; i < 4; i++) {
        final (drawn, box) = _button(tester);
        shares.add((drawn.width - box.width) / 2 / (width * .05).clamp(0, 8));
        final built = <Type>[];
        debugOnRebuildDirtyWidget = (element, _) =>
            built.add(element.widget.runtimeType);
        await tester.pump(const Duration(milliseconds: 50));
        debugOnRebuildDirtyWidget = null;
        if (i > 0) expect(built, isEmpty, reason: '$width');
      }
      final (drawn, box) = _button(tester);
      shares.add((drawn.width - box.width) / 2 / (width * .05).clamp(0, 8));
      return shares;
    }

    final narrow = await way(100);
    final wide = await way(400);
    expect(narrow.last, closeTo(1, .001));
    expect(narrow.toSet().length, greaterThan(2));
    for (final (index, share) in narrow.indexed) {
      expect(wide[index], closeTo(share, .001));
    }
  });

  testWidgets('off a TV it stays as it is', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      await pumpKit(tester, button(width: 300), preset: preset);
      await tester.pumpAndSettle();
      expect(find.byType(NfGrowth), findsNothing, reason: preset.name);
      expect(_button(tester).$1.width, 300, reason: preset.name);
    }
  });
}
