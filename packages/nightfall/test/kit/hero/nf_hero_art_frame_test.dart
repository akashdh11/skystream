import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3F, Ruling 3F-72, and plan 3S, Tasks 3S-1a and 3S-1b: `NfHero.artFrameOf`,
// the art's frame, the one rule the hero lays its art out by and a screen's
// skeleton, holding the hero's place, draws its box by. It is full bleed with
// no corners on every window, and on a TV a card a gutter in from each side.
// Each branch is read at the hero's own context, where its art lies by it.

/// Two plain slides: no art, so no `NfArtworkScope` is needed.
const List<NfHeroSlide> _slides = [
  NfHeroSlide(key: 'glass-harbor', title: 'Glass Harbor'),
  NfHeroSlide(key: 'lumen', title: 'Lumen'),
];

String _position(int number, int count) => '$number of $count';

/// A hero at the top start of the page, as a screen's first band.
Widget _page() => const Align(
  alignment: AlignmentDirectional.topStart,
  child: NfHero(id: 'hero', slides: _slides, positionLabel: _position),
);

/// The art's box.
final Finder _art = find.byKey(const ValueKey<String>('nf.hero.art'));

void main() {
  testWidgets(
    "artFrameOf is full bleed with no corners on every window, and on a TV a card 48 dp in with corners of 16; the hero's art lies by it",
    (tester) async {
      // Each branch: its name, the preset, and the window when it isn't the
      // preset's own.
      const branches = <(String, FormFactorPreset, Size?)>[
        ('a TV', FormFactorPreset.tv, null),
        // 844 × 390 dp.
        ('a short window', FormFactorPreset.phoneLandscape, null),
        (
          'a large window under 480 dp tall',
          FormFactorPreset.desktop,
          Size(1440, 440),
        ),
        ('compact', FormFactorPreset.phonePortrait, null),
        ('medium', FormFactorPreset.tabletPortrait, null),
        ('expanded', FormFactorPreset.tabletLandscape, null),
        ('large', FormFactorPreset.desktop, null),
        (
          'a large window 480 dp tall',
          FormFactorPreset.desktop,
          Size(1440, 480),
        ),
      ];
      for (final (why, preset, window) in branches) {
        await pumpKit(tester, _page(), preset: preset);
        if (window != null) {
          tester.view.physicalSize = window * preset.devicePixelRatio;
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: why);
        final context = tester.element(find.byType(NfHero));
        final (inset, radius) = preset == FormFactorPreset.tv
            ? (48.0, 16.0)
            : (0.0, 0.0);
        final frame = NfHero.artFrameOf(context);
        expect([frame.inset, frame.radius], [inset, radius], reason: why);
        // The hero's art lies by it, in a hero as wide as the window.
        final hero = tester.getRect(find.byType(NfHero));
        final art = tester.getRect(_art);
        expect(
          [hero.left, hero.width, art.left, art.width],
          [
            0,
            (window ?? preset.logicalSize).width,
            inset,
            hero.width - 2 * inset,
          ],
          reason: why,
        );
        final clip = tester.widget<ClipRRect>(
          find.ancestor(of: _art, matching: find.byType(ClipRRect)).first,
        );
        expect(
          clip.borderRadius,
          BorderRadius.all(Radius.circular(radius)),
          reason: why,
        );
        // An art with no corners is drawn with no clip.
        expect(
          clip.clipBehavior,
          radius > 0 ? Clip.antiAlias : Clip.none,
          reason: why,
        );
      }
    },
  );
}
