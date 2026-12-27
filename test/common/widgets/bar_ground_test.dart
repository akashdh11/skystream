// What is behind a page's name and its buttons as the page scrolls under them (the
// owner, 27 December 2026): the page's own colour, so that nothing shows between them.
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/widgets/bar_ground.dart';

import '../../support/app_golden.dart';

/// How light a white page still is under the ground, line by line, 0 to 255, in a
/// window of [preset] with a status bar of [bar].
Future<List<int>> _whiteUnder(
  WidgetTester tester,
  FormFactorPreset preset, {
  double bar = 0,
}) async {
  const boundary = ValueKey<String>('under');
  late double foot;
  await pumpNf(
    tester,
    preset: preset,
    theme: NfTheme.build(device: preset.device),
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: boundary,
        child: ColoredBox(
          color: const Color(0xFFFFFFFF),
          child: Builder(
            builder: (context) {
              foot =
                  bar +
                  context.nf.sizes.barFoot(FormFactor.of(context).navChrome);
              return CustomPaint(
                painter: BarGround.of(context),
                size: Size(4, foot),
              );
            },
          ),
        ),
      ),
    ),
  );
  final data = await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(boundary))
        .toImage();
    final data = await image.toByteData();
    image.dispose();
    return data;
  });
  return [for (var y = 0; y < foot; y++) data!.getUint8(4 * 4 * y)];
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('over the bottom pill it is whole down to a line at its foot', (
    tester,
  ) async {
    for (final bar in [0.0, 44.0]) {
      final under = await _whiteUnder(
        tester,
        FormFactorPreset.phonePortrait,
        bar: bar,
      );
      expect(under, hasLength(bar + 56));
      expect(under.take(under.length - 1), everyElement(0));
      expect(under.last, inExclusiveRange(0, 80), reason: 'a line');
    }
  });

  testWidgets(
    'in every other window it is whole down to 64 of its 80, and runs '
    'out in the rest, with no step in it',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
      ]) {
        final under = await _whiteUnder(tester, preset, bar: 24);
        expect(under, hasLength(104), reason: preset.name);
        expect(under.take(88), everyElement(0), reason: preset.name);
        expect(under.last, greaterThan(235), reason: preset.name);
        for (var y = 88; y < 104; y++) {
          expect(
            under[y] - under[y - 1],
            inInclusiveRange(0, 30),
            reason: '${preset.name}, line $y',
          );
        }
        // A name's line ends at 74 in the largest text (`title_bar_test.dart`):
        // white on what is left of a white page there still reads 4.5 : 1.
        expect(under[24 + 73], lessThan(0x76), reason: preset.name);
      }
    },
  );
}
