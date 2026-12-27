import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/hero/hero_layout.dart'
    show HeroFrame, HeroLayout;
import 'package:nightfall/src/kit/hero/hero_scrim.dart'
    show
        HeroScrimStop,
        HeroSideShade,
        HeroWords,
        heroShadeOf,
        sideShadeOf,
        softShade;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The owner, 26 December 2026: "the carousel shade is also too much", and no black
// rim round what stands on it. So the shade is as high and as wide as the words of a
// slide, as dark as those need and no darker, and the picture is seen at its own
// brightness over the rest. This reads the shade as numbers, on every frame;
// `nf_hero_scrim_test.dart` measures off the screen how the words read over a plain
// white picture.

/// The frames, each with a window of it.
const List<FormFactorPreset> _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.desktopNarrow,
  FormFactorPreset.tv,
];

/// How dark [stops] are [at] a place, as a gradient draws them: a straight line
/// from one to the next, and the first and the last beyond them.
double _at(List<HeroScrimStop> stops, double at) {
  if (at <= stops.first.at) return stops.first.alpha;
  for (var i = 1; i < stops.length; i++) {
    final (from, to) = (stops[i - 1], stops[i]);
    if (at <= to.at) {
      return from.alpha +
          (to.alpha - from.alpha) * (at - from.at) / (to.at - from.at);
    }
  }
  return stops.last.alpha;
}

/// The words of a slide that take all the room they have on [layout].
HeroWords _all(HeroLayout layout) => (
  title: layout.titleTop,
  small: layout.metaTop ?? layout.wordsFoot,
  titleEnd: layout.start + layout.width,
  smallEnd: layout.start + layout.width,
);

/// Those of a slide as most are: one line of a title, and a few facts.
HeroWords _few(HeroLayout layout) {
  final small = layout.metaTop ?? layout.wordsFoot;
  return (
    title: small - layout.frame.metaGap - layout.title / layout.titleLines,
    small: small,
    titleEnd: layout.start + math.min(layout.width, 260),
    smallEnd: layout.start + math.min(layout.width, 300),
  );
}

/// The shade behind [words] on the art of [layout] under a system's bar [bar] high,
/// and under words of the page that end at [above], and small ones at [smallAbove].
final class _Shade {
  _Shade(
    HeroLayout layout,
    HeroWords words, {
    double bar = 0,
    double above = 0,
    double smallAbove = 0,
  }) : art = layout.art,
       down = heroShadeOf(
         layout: layout,
         words: words,
         bar: bar,
         above: above,
         smallAbove: smallAbove,
       ),
       side = sideShadeOf(layout: layout, words: words);

  final Size art;
  final List<HeroScrimStop> down;
  final HeroSideShade? side;

  /// How dark it is [x] in from the start and [y] down.
  double at(double x, double y) {
    final behind = switch (side) {
      null => 0.0,
      (:final down, :final across) =>
        _at(down, y / art.height) * _at(across, x / art.width),
    };
    return 1 - (1 - behind) * (1 - _at(down, y / art.height));
  }
}

Future<HeroLayout> _layoutOn(
  WidgetTester tester,
  FormFactorPreset preset, {
  double textScale = 1,
}) async {
  late HeroLayout layout;
  await pumpKit(
    tester,
    Builder(
      builder: (context) {
        layout = HeroLayout.of(context, meta: true);
        return const SizedBox.shrink();
      },
    ),
    preset: preset,
    textScale: textScale,
  );
  return layout;
}

void main() {
  testWidgets(
    'behind the words the shade is as dark as they need on white: 45 % down from the corner over the title, 56 % from the one over the small words, and 60 % at the most, but for the foot',
    (tester) async {
      for (final preset in _presets) {
        for (final textScale in [1.0, 2.0]) {
          final layout = await _layoutOn(tester, preset, textScale: textScale);
          for (final (what, words) in [
            ('all', _all(layout)),
            ('few', _few(layout)),
          ]) {
            final why = '${preset.name} at $textScale, $what';
            final shade = _Shade(layout, words);
            // All over the words' boxes, the title's down to the small ones'.
            for (var y = words.title; y <= layout.wordsFoot; y += 4) {
              final small = y >= words.small;
              final end = small ? words.smallEnd : words.titleEnd;
              for (var x = layout.start; x <= end; x += 8) {
                expect(
                  shade.at(x, y),
                  greaterThanOrEqualTo((small ? .56 : .45) - 1e-9),
                  reason: '$why, $x and $y dp in',
                );
              }
            }
            final foot = layout.art.height - layout.lift - layout.actionRow;
            for (var y = 0.0; y <= foot; y += 4) {
              for (var x = 0.0; x <= layout.art.width; x += 16) {
                expect(
                  shade.at(x, y),
                  lessThanOrEqualTo(NfOverArt.shade + .02),
                  reason: '$why, $x and $y dp in',
                );
              }
            }
          }
        }
      }
    },
  );

  testWidgets(
    'over the rest the picture keeps its own brightness, and no shade begins or ends with an edge',
    (tester) async {
      final short = <String>[];
      for (final preset in _presets) {
        for (final textScale in [1.0, 2.0]) {
          final why = '${preset.name} at $textScale';
          final layout = await _layoutOn(tester, preset, textScale: textScale);
          final Size(:width, :height) = layout.art;
          final shade = _Shade(layout, _few(layout));
          var clear = 0, all = 0;
          for (var y = 1.0; y < height; y += 4) {
            for (var x = 1.0; x < width; x += 8) {
              final dark = shade.at(x, y);
              all++;
              if (dark < .1) clear++;
              // An eye sees no edge in that, on a white picture either: an oval
              // behind the words ended in .05 a step, and looked like a cloud
              // with a rim. The foot of a low art goes to black in fewer; a TV's
              // card has none.
              if (preset == FormFactorPreset.tv || y + 4 <= height * 5 / 6) {
                expect(
                  (shade.at(x, y + 4) - dark).abs(),
                  lessThan(layout.frame == HeroFrame.compact ? .04 : .025),
                  reason: '$why at $x, $y',
                );
              }
            }
          }
          // Upright, in a low window and on a TV's low card the words take more of
          // the art, and more still in large text.
          final least = switch (preset) {
            FormFactorPreset.desktopNarrow => textScale > 1 ? .3 : .38,
            FormFactorPreset.phoneLandscape when textScale > 1 => .38,
            FormFactorPreset.phonePortrait ||
            FormFactorPreset.phoneLandscape => .45,
            FormFactorPreset.tv => .6,
            _ => .65,
          };
          if (clear / all < least) short.add('$why: ${clear / all} of $least');
        }
      }
      expect(short, isEmpty, reason: 'the share of the art that stays clear');
    },
  );

  testWidgets(
    "the shade comes over the title from 90 dp above it on a phone held upright, over the whole width, and from 140 dp on every other frame, where it is gone 200 dp past the words; the very foot is the page's black, but for a TV's card",
    (tester) async {
      for (final preset in _presets) {
        final why = preset.name;
        final layout = await _layoutOn(tester, preset);
        final words = _few(layout);
        final shade = _Shade(layout, words);
        final compact = layout.frame == HeroFrame.compact;
        expect(shade.side == null, compact, reason: why);
        if (compact) {
          double down(double y) => _at(shade.down, y / layout.art.height);
          expect(down(words.title - 90), closeTo(0, 1e-9));
          expect(down(words.title - 42), closeTo(.17, 1e-9));
          expect(down(words.title), closeTo(.45, 1e-9));
          expect(down(words.small), closeTo(.57, 1e-9));
        } else {
          final (:down, :across) = shade.side!;
          double over(double y) => _at(down, y / layout.art.height);
          expect(over(words.title - 140), closeTo(0, 1e-9), reason: why);
          expect(over(words.title), closeTo(.45, 1e-9), reason: why);
          expect(over(words.small), closeTo(.57, 1e-9), reason: why);
          expect(over(layout.art.height), closeTo(NfOverArt.shade, 1e-9));
          double past(double x) => _at(across, x / layout.art.width);
          final end = math.max(words.titleEnd, words.smallEnd);
          expect([past(0), past(end)], [1, 1], reason: why);
          expect(past(end + 200), closeTo(0, 1e-9), reason: why);
        }
        expect(
          _at(shade.down, 1),
          layout.frame == HeroFrame.tv ? 0 : 1,
          reason: why,
        );
      }
    },
  );

  testWidgets(
    "the shade goes by the slide's own words: fewer have a lower and a narrower one",
    (tester) async {
      for (final preset in _presets) {
        final why = preset.name;
        final layout = await _layoutOn(tester, preset);
        final (few, all) = (_few(layout), _all(layout));
        double dark(HeroWords words) {
          final shade = _Shade(layout, words);
          var sum = 0.0;
          for (var y = 0.0; y < layout.art.height; y += 8) {
            for (var x = 0.0; x < layout.art.width; x += 16) {
              sum += shade.at(x, y);
            }
          }
          return sum;
        }

        expect(dark(few), lessThan(dark(all)), reason: why);
      }
    },
  );

  testWidgets(
    "at the art's top it is 56 % dark down to the foot of the system's bar and of small words, 45 % to that of large ones, and gone 82 dp under those; a TV's card has none",
    (tester) async {
      for (final preset in _presets) {
        final layout = await _layoutOn(tester, preset);
        final height = layout.art.height;
        final words = _few(layout);
        final none = _Shade(layout, words).down;
        for (final (:bar, :above, :small) in [
          (bar: 0.0, above: 0.0, small: 0.0),
          (bar: 24.0, above: 0.0, small: 0.0),
          (bar: 47.0, above: 0.0, small: 0.0),
          (bar: 59.0, above: 106.0, small: 0.0),
          (bar: 47.0, above: 110.0, small: 80.0),
          (bar: 0.0, above: 56.0, small: 0.0),
        ]) {
          final why =
              '${preset.name}, a bar of $bar, words to $small and $above';
          final down = _Shade(
            layout,
            words,
            bar: bar,
            above: above,
            smallAbove: small,
          ).down;
          double at(double y) => _at(down, y / height);
          if (layout.frame == HeroFrame.tv) {
            expect(at(0), 0, reason: why);
            continue;
          }
          for (var y = 1.0; y <= math.max(bar, small); y++) {
            expect(at(y), greaterThanOrEqualTo(.56 - 1e-9), reason: why);
          }
          for (var y = 1.0; y <= above; y++) {
            expect(at(y), greaterThanOrEqualTo(.45 - 1e-9), reason: why);
          }
          final gone = [
            above,
            2 * bar,
            if (bar > 0 || small > 0) math.max(bar, small) + 24,
          ].reduce(math.max);
          for (var y = gone + (gone > 0 ? 82 : 0); y <= height; y++) {
            expect(
              at(y),
              closeTo(_at(none, y / height), 1e-3),
              reason: '$why, $y dp down',
            );
          }
        }
      }
    },
  );

  test(
    'a soft shade begins and ends slowly, and is half there in its middle',
    () {
      final stops = softShade((at: .2, alpha: 0), (at: .6, alpha: .6));
      expect(stops.first, (at: .2, alpha: 0.0));
      expect(stops.last.at, closeTo(.6, 1e-9));
      expect(stops.last.alpha, closeTo(.6, 1e-9));
      expect(_at(stops, .4), closeTo(.3, 1e-9));
      for (var i = 1; i < stops.length; i++) {
        expect(stops[i].at, greaterThan(stops[i - 1].at));
        expect(stops[i].alpha, greaterThan(stops[i - 1].alpha));
      }
      // Its first and last eighths together darken less than one in its middle.
      double step(int i) => stops[i].alpha - stops[i - 1].alpha;
      expect(step(1) + step(8), lessThan(step(4)));
    },
  );
}
