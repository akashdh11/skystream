import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/hero/hero_layout.dart' show HeroLayout;
import 'package:nightfall/src/kit/hero/hero_scrim.dart' show HeroWords;
import 'package:nightfall/src/kit/hero/hero_shade.dart' show HeroShade;
import 'package:sky_test/drawn_contrast.dart' show DrawnWindow;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The shade goes by the words of the slide that shows, a logo's own height
// included, and from one's to the next's without a jump (the program lead, 26
// December 2026). `hero_scrim_test.dart` reads it as numbers, and
// `nf_hero_scrim_test.dart` measures the words on it.

const List<FormFactorPreset> _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// Words over the meta row of the hero's layout, [high] dp of them.
HeroWords _words(HeroLayout layout, double high) => (
  title: layout.metaTop! - layout.frame.metaGap - high,
  small: layout.metaTop!,
  titleEnd: layout.start + math.min(layout.width, 200),
  smallEnd: layout.start + math.min(layout.width, 240),
);

/// Shows the shade behind words as many dp high as [high] says on a white art, and
/// answers a place over the words that a logo's height darkens.
Future<Offset> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
  ValueNotifier<double> high,
) async {
  late HeroLayout layout;
  await pumpKit(
    tester,
    ValueListenableBuilder<double>(
      valueListenable: high,
      builder: (context, high, _) {
        layout = HeroLayout.of(context, meta: true);
        return Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: layout.art,
            child: ColoredBox(
              color: const Color(0xFFFFFFFF),
              child: HeroShade(layout: layout, words: _words(layout, high)),
            ),
          ),
        );
      },
    ),
    preset: preset,
  );
  return Offset(layout.start, _words(layout, 40).title - 30);
}

void main() {
  testWidgets(
    'from one slide to the next, or as a logo turns out higher, the shade goes over softly, without a jump, and asks for no frame after that',
    (tester) async {
      for (final preset in _presets) {
        final high = ValueNotifier<double>(40);
        addTearDown(high.dispose);
        final place = await _pump(tester, preset, high);
        Future<double> light() async =>
            (await DrawnWindow.of(tester)).luminanceAt(place);
        final before = await light();
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);

        high.value = 100;
        await tester.pump();
        final seen = [before, await light()];
        // The change's own frame shows it as it was.
        expect(seen.last, closeTo(before, .01), reason: preset.name);
        for (var at = 0; at < 260; at += 20) {
          await tester.pump(const Duration(milliseconds: 20));
          seen.add(await light());
        }
        expect(seen.last, lessThan(before - .1), reason: preset.name);
        for (var i = 1; i < seen.length; i++) {
          expect(
            seen[i],
            lessThanOrEqualTo(seen[i - 1] + .005),
            reason: '${preset.name}: it only gets darker, $seen',
          );
          expect(
            seen[i - 1] - seen[i],
            lessThan(.3 * (before - seen.last)),
            reason: '${preset.name}: in no jump, $seen',
          );
        }
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);
      }
    },
  );

  testWidgets(
    'a change in the middle of another begins where that one is, and a new window has its shade at once',
    (tester) async {
      final high = ValueNotifier<double>(40);
      addTearDown(high.dispose);
      final place = await _pump(tester, FormFactorPreset.phonePortrait, high);
      Future<double> light() async =>
          (await DrawnWindow.of(tester)).luminanceAt(place);
      final low = await light();
      high.value = 100;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final middle = await light();
      expect(middle, lessThan(low));
      high.value = 40;
      await tester.pump();
      expect(await light(), closeTo(middle, .01));
      await tester.pump(const Duration(milliseconds: 260));
      expect(await light(), closeTo(low, .01));

      // In the middle of a change, too.
      high.value = 100;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      tester.view.physicalSize = tester.view.physicalSize * .9;
      await tester.pump();
      final resized = await light();
      await tester.pump(const Duration(milliseconds: 20));
      expect(await light(), closeTo(resized, .001));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
}
