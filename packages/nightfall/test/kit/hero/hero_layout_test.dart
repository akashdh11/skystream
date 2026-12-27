import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/hero/hero_layout.dart'
    show HeroFrame, HeroLayout;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Tasks 3S-1a and 3S-1b, decisions 1 to 3 and 6: the hero's height on
// every window, the card it is on a TV, where its words lie, and what they give
// up when they don't fit. All of it is arithmetic on the window, the tokens and
// the text scale, so these tests read the numbers and draw nothing;
// `nf_hero_test.dart` reads them off the hero.

/// What [HeroLayout.of] gives on [window] of [preset]'s device, at [textScale].
Future<HeroLayout> _layoutOn(
  WidgetTester tester,
  FormFactorPreset preset, {
  Size? window,
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
  FakeViewPadding cutout = FakeViewPadding.zero,
  double topInset = 0,
  bool logo = false,
  bool meta = true,
}) async {
  late HeroLayout layout;
  tester.view.viewPadding = cutout;
  addTearDown(tester.view.resetViewPadding);
  await pumpKit(
    tester,
    Builder(
      builder: (context) {
        layout = HeroLayout.of(
          context,
          topInset: topInset,
          logo: logo,
          meta: meta,
        );
        expect(
          NfHero.heightOf(context, contentTopInset: topInset),
          layout.size.height,
        );
        // What a header over the hero takes its colour by: no slide's first
        // line starts above it, whatever the slide holds.
        expect(
          NfHero.wordsTopOf(context, contentTopInset: topInset),
          lessThanOrEqualTo(layout.titleTop),
        );
        if (logo && meta) {
          expect(
            NfHero.wordsTopOf(context, contentTopInset: topInset),
            layout.titleTop,
          );
        }
        return const SizedBox.shrink();
      },
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
  );
  if (window != null) {
    tester.view.physicalSize = window * preset.devicePixelRatio;
    await tester.pump();
  }
  return layout;
}

void main() {
  testWidgets(
    'the height: 60 % of a phone\'s window and 500 at most, 70 % of a short one, 65 % and 620 on medium and expanded, 72 % and 640 on large and up to 60 % of a window larger than the board\'s, full bleed on all of them; a TV\'s 280, a card a gutter in from each side with corners of 16',
    (tester) async {
      for (final (preset, window, frame, height) in const [
        // The boards' windows.
        (FormFactorPreset.phonePortrait, null, HeroFrame.compact, 500.0),
        (FormFactorPreset.phoneLandscape, null, HeroFrame.short, 273.0),
        (FormFactorPreset.tabletLandscape, null, HeroFrame.medium, 542.1),
        (FormFactorPreset.tabletPortrait, null, HeroFrame.medium, 620.0),
        (FormFactorPreset.desktop, null, HeroFrame.large, 640.0),
        // The smaller ones the plan names.
        (
          FormFactorPreset.phonePortrait,
          Size(360, 640),
          HeroFrame.compact,
          384.0,
        ),
        (
          FormFactorPreset.phonePortrait,
          Size(320, 568),
          HeroFrame.compact,
          340.8,
        ),
        (
          FormFactorPreset.phoneLandscape,
          Size(640, 360),
          HeroFrame.short,
          252.0,
        ),
        (
          FormFactorPreset.tabletLandscape,
          Size(1024, 768),
          HeroFrame.medium,
          499.2,
        ),
        (FormFactorPreset.desktop, Size(1280, 720), HeroFrame.large, 518.4),
        // Larger monitors, and wider ones: as high as a third of the width, and
        // the first row is seen under it.
        (FormFactorPreset.desktop, Size(1920, 1080), HeroFrame.large, 640.0),
        (FormFactorPreset.desktop, Size(2560, 1440), HeroFrame.large, 800.0),
        (FormFactorPreset.desktop, Size(3840, 2160), HeroFrame.large, 1200.0),
        (FormFactorPreset.desktop, Size(2560, 1080), HeroFrame.large, 648.0),
        (FormFactorPreset.desktop, Size(3440, 1440), HeroFrame.large, 864.0),
        (FormFactorPreset.desktop, Size(3840, 1080), HeroFrame.large, 648.0),
        (FormFactorPreset.desktop, Size(5120, 1440), HeroFrame.large, 864.0),
        (FormFactorPreset.desktop, Size(1300, 1920), HeroFrame.large, 640.0),
        (FormFactorPreset.desktopNarrow, null, HeroFrame.compact, 420.0),
        // The window's height picks the frame at 480, whatever its width.
        (FormFactorPreset.desktop, Size(1440, 479), HeroFrame.short, 335.3),
        (FormFactorPreset.desktop, Size(1440, 480), HeroFrame.large, 345.6),
        (
          FormFactorPreset.phoneLandscape,
          Size(844, 480),
          HeroFrame.medium,
          312.0,
        ),
        (FormFactorPreset.tv, null, HeroFrame.tv, 280.0),
      ]) {
        final why = '${preset.name} ${window ?? preset.logicalSize}';
        final layout = await _layoutOn(tester, preset, window: window);
        expect(layout.frame, frame, reason: why);
        final Size(:width) = window ?? preset.logicalSize;
        expect(
          [layout.size.width, layout.size.height],
          [width, moreOrLessEquals(height)],
          reason: why,
        );
        final (inset, radius) = frame == HeroFrame.tv ? (48, 16) : (0, 0);
        expect(
          [layout.art.width, layout.art.height],
          [width - 2 * inset, layout.size.height],
          reason: why,
        );
        expect([layout.artStart, layout.radius], [inset, radius], reason: why);
      }
    },
  );

  testWidgets(
    'the hero is never lower than what lies over its top, one title line, the buttons and the dashes at the text scale',
    (tester) async {
      // A sideways phone's words need a title line of 38 (49 at 200 %), 10,
      // the 48 dp buttons, 10, the 4 dp dashes and 24 under them: 134, and 145
      // at 200 %, or 194 with the title's second line.
      for (final (window, textScale, topInset, height) in const [
        (Size(844, 390), 1.0, 0.0, 273.0),
        // Explore's toolbar and chips on a sideways phone: its board's words
        // start 132 dp down.
        (Size(844, 390), 1.0, 132.0, 273.0),
        (Size(844, 390), 2.0, 132.0, 326.0),
        (Size(640, 360), 1.0, 0.0, 252.0),
        (Size(640, 360), 1.0, 132.0, 266.0),
        (Size(640, 360), 2.0, 132.0, 326.0),
        // A window with room for nothing: the words alone.
        (Size(640, 150), 1.0, 0.0, 134.0),
        (Size(640, 150), 2.0, 0.0, 145.0),
      ]) {
        final layout = await _layoutOn(
          tester,
          FormFactorPreset.phoneLandscape,
          window: window,
          textScale: textScale,
          topInset: topInset,
        );
        expect(
          layout.size.height,
          moreOrLessEquals(height),
          reason: '$window at $textScale under $topInset',
        );
      }
      // Upright, 38 or 49, then 16, 48, 18, 4 and 24: 148 and 159. No phone's
      // window comes near it without a header of its own.
      for (final (window, textScale, topInset, height) in const [
        (Size(320, 568), 2.0, 300.0, 459.0),
        (Size(360, 640), 1.0, 180.0, 384.0),
      ]) {
        final layout = await _layoutOn(
          tester,
          FormFactorPreset.phonePortrait,
          window: window,
          textScale: textScale,
          topInset: topInset,
        );
        expect(
          layout.size.height,
          moreOrLessEquals(height),
          reason: '$window at $textScale under $topInset',
        );
      }
      // A TV's card holds no buttons: a title line of 33, 9, the 3 dp dashes
      // and 26, 71 in all, leave 209 of its 280 dp.
      final tv = await _layoutOn(tester, FormFactorPreset.tv, topInset: 209);
      expect(tv.size.height, 280);
    },
  );

  testWidgets(
    'the words lie in from the sides by the page\'s gutter, as its rows do, and clear of a cutout by it, on the side it is on; on a TV\'s card 32 dp in from its own',
    (tester) async {
      // A cutout is 59 dp at most on a phone held sideways, on one side or on
      // both, as an iPhone reports it.
      const none = FakeViewPadding.zero;
      const both = FakeViewPadding(left: 59 * 3, right: 59 * 3);
      const left = FakeViewPadding(left: 59 * 3);
      for (final (preset, cutout, start, end, width) in const [
        (FormFactorPreset.phonePortrait, none, 20.0, 20.0, 350.0),
        (FormFactorPreset.phoneLandscape, none, 20.0, 20.0, 420.0),
        (FormFactorPreset.phoneLandscape, both, 79.0, 79.0, 420.0),
        (FormFactorPreset.phoneLandscape, left, 79.0, 20.0, 420.0),
        (FormFactorPreset.tabletLandscape, none, 32.0, 32.0, 520.0),
        (FormFactorPreset.tabletPortrait, none, 32.0, 32.0, 520.0),
        (FormFactorPreset.desktop, none, 48.0, 48.0, 580.0),
        (FormFactorPreset.desktopNarrow, none, 48.0, 48.0, 404.0),
        (FormFactorPreset.tv, none, 32.0, 32.0, 550.0),
      ]) {
        for (final direction in TextDirection.values) {
          final rtl = direction == TextDirection.rtl;
          final layout = await _layoutOn(
            tester,
            preset,
            cutout: cutout,
            direction: direction,
          );
          expect(
            [layout.start, layout.end, layout.width],
            // The start is the right in right-to-left text.
            [rtl ? end : start, rtl ? start : end, width],
            reason: '${preset.name} ${direction.name}',
          );
        }
      }
      // A window too narrow for the board's width: what the insets leave.
      final narrow = await _layoutOn(
        tester,
        FormFactorPreset.phoneLandscape,
        window: const Size(480, 320),
        cutout: both,
      );
      expect([narrow.start, narrow.width], [79, 480 - 2 * 79]);
    },
  );

  testWidgets(
    'a short hero is as high as its meta row needs, where three quarters of the window hold it',
    (tester) async {
      // The 134 above, the meta row's 20 and the 10 over it: 164. Explore's
      // toolbar under the navigation pill ends 124 dp down (Task 3S-6), so 288.
      for (final (window, topInset, height, meta) in const [
        (Size(844, 390), 124.0, 288.0, true),
        (Size(915, 412), 124.0, 288.4, true),
        // Three quarters of 384 are the 288 to the dp.
        (Size(854, 384), 124.0, 288.0, true),
        // Of 360 they are 270: the row goes, and the rest takes 258.
        (Size(800, 360), 124.0, 258.0, false),
        // Where it fits, the height is the frame's own: Home's.
        (Size(844, 390), 76.0, 273.0, true),
        (Size(800, 360), 76.0, 252.0, true),
      ]) {
        final layout = await _layoutOn(
          tester,
          FormFactorPreset.phoneLandscape,
          window: window,
          topInset: topInset,
        );
        expect(
          [layout.size.height, layout.meta],
          [moreOrLessEquals(height), meta],
          reason: '$window under $topInset',
        );
      }
    },
  );

  testWidgets(
    'in a low window that is narrow too the pause\'s distance comes on top of the three quarters, and costs no line',
    (tester) async {
      // The 164 above and 8 more. Three quarters of 400 are 300, and 8 more.
      for (final (width, topInset, height, meta) in const [
        (520.0, 136.0, 300.0, true),
        (520.0, 137.0, 280.0, false),
        (390.0, 136.0, 308.0, true),
        (390.0, 137.0, 280.0, false),
      ]) {
        final layout = await _layoutOn(
          tester,
          FormFactorPreset.phoneLandscape,
          window: Size(width, 400),
          topInset: topInset,
        );
        expect(
          [layout.size.height, layout.meta],
          [moreOrLessEquals(height), meta],
          reason: '$width under $topInset',
        );
      }
    },
  );

  testWidgets(
    'what doesn\'t fit goes in order: the logo\'s box to two title lines, the meta row, the title\'s second line; a short window gives up that line first, and the logo\'s box goes on to one line before any other goes',
    (tester) async {
      /// The parts left as the room over the words shrinks, one line for each
      /// step: the title's lines, the logo's height, whether the meta row is
      /// there.
      Future<List<(int, double, bool)>> steps(
        FormFactorPreset preset, {
        required bool logo,
        double textScale = 1,
        Size? window,
      }) async {
        final seen = <(int, double, bool)>[];
        for (var topInset = 0.0; topInset < 600; topInset += 20) {
          final layout = await _layoutOn(
            tester,
            preset,
            window: window,
            textScale: textScale,
            topInset: topInset,
            logo: logo,
          );
          final step = (layout.titleLines, layout.logo.height, layout.meta);
          if (seen.isEmpty || seen.last != step) seen.add(step);
          // It fits, whatever it gave up.
          expect(
            layout.titleTop,
            greaterThanOrEqualTo(topInset),
            reason: '${preset.name} under $topInset',
          );
        }
        return seen;
      }

      expect(await steps(FormFactorPreset.phonePortrait, logo: true), [
        (2, 140, true),
        (2, 76, true),
        (2, 76, false),
        (1, 38, false),
      ]);
      expect(await steps(FormFactorPreset.phonePortrait, logo: false), [
        (2, 0, true),
        (2, 0, false),
        (1, 0, false),
      ]);
      expect(await steps(FormFactorPreset.desktop, logo: true), [
        (2, 140, true),
        (2, 98, true),
        (2, 98, false),
        (1, 49, false),
      ]);
      // A TV's card, in the one order (Task 3S-1b).
      expect(await steps(FormFactorPreset.tv, logo: true), [
        (2, 140, true),
        (2, 66, true),
        (2, 66, false),
        (1, 33, false),
      ]);
      // At 200 % the title has three lines, 147 dp: taller than the logo's box,
      // which has nothing to give up before the title does. It loses its third
      // line before the meta row goes, and its second one last.
      expect(
        await steps(FormFactorPreset.phonePortrait, logo: true, textScale: 2),
        [(3, 140, true), (2, 98, true), (2, 98, false), (1, 49, false)],
      );
      // Under 480 dp the title's second line is the first to go. The logo of one
      // slide costs no slide a line that its title would leave: its box goes down
      // to the title's one.
      for (final window in const [Size(844, 390), Size(640, 360)]) {
        expect(
          await steps(
            FormFactorPreset.phoneLandscape,
            logo: true,
            window: window,
          ),
          [
            if (window.height == 390) (2, 140, true),
            (1, 76, true),
            (1, 38, true),
            (1, 38, false),
          ],
          reason: '$window',
        );
      }
      expect(
        await steps(FormFactorPreset.phoneLandscape, logo: true, textScale: 2),
        [(2, 98, true), (2, 98, false), (1, 49, false)],
      );
      expect(await steps(FormFactorPreset.phoneLandscape, logo: false), [
        (2, 0, true),
        (1, 0, true),
        (1, 0, false),
      ]);
    },
  );

  testWidgets(
    'in large text the title grows by 30 % at the most and has a line more, and the hero gets as high as that needs, up to three quarters of the window (plan 7C)',
    (tester) async {
      /// The height, the title's lines and one line's height, whether the meta row
      /// shows.
      Future<(double, int, double, bool)> on(
        FormFactorPreset preset,
        double textScale, {
        Size? window,
        double topInset = 0,
      }) async {
        final layout = await _layoutOn(
          tester,
          preset,
          window: window,
          textScale: textScale,
          topInset: topInset,
        );
        return (
          layout.size.height,
          layout.titleLines,
          layout.title / layout.titleLines,
          layout.meta,
        );
      }

      // An upright phone, from a small one on, under Home's header: at 100 and
      // 130 % as ever.
      const phone = FormFactorPreset.phonePortrait;
      expect(await on(phone, 1), (500.0, 2, 38.0, true));
      expect(await on(phone, 1.3), (500.0, 2, 49.0, true));
      // Three lines take 305 dp with the meta row, two 256, and 208 without it.
      for (final (window, topInset, scale, expected) in const [
        (Size(390, 844), 0.0, 1.5, (500.0, 3, 49.0, true)),
        (Size(390, 844), 0.0, 2.0, (500.0, 3, 49.0, true)),
        (Size(390, 844), 200.0, 2.0, (505.0, 3, 49.0, true)),
        (Size(360, 640), 0.0, 2.0, (384.0, 3, 49.0, true)),
        (Size(360, 640), 128.0, 2.0, (433.0, 3, 49.0, true)),
        (Size(360, 640), 182.0, 2.0, (438.0, 2, 49.0, true)),
        (Size(320, 600), 0.0, 2.0, (360.0, 3, 49.0, true)),
        (Size(320, 568), 100.0, 2.0, (405.0, 3, 49.0, true)),
        (Size(320, 568), 180.0, 2.0, (388.0, 2, 49.0, false)),
      ]) {
        expect(
          await on(phone, scale, window: window, topInset: topInset),
          expected,
          reason: '$window at $scale under $topInset',
        );
      }
      // Held sideways the title keeps two lines, and the hero may fill the
      // window but for 24 dp.
      const sideways = FormFactorPreset.phoneLandscape;
      for (final (window, topInset, expected) in const [
        (Size(844, 390), 76.0, (316.0, 2, 49.0, true)),
        (Size(640, 360), 76.0, (316.0, 2, 49.0, true)),
        (Size(844, 390), 132.0, (326.0, 2, 49.0, false)),
        (Size(568, 320), 132.0, (277.0, 1, 49.0, false)),
      ]) {
        expect(
          await on(sideways, 2, window: window, topInset: topInset),
          expected,
          reason: '$window under $topInset',
        );
      }
      // Larger windows hold it as they are. A TV takes no text size.
      expect(
        (await on(FormFactorPreset.tabletPortrait, 2, topInset: 88)).$2,
        3,
      );
      expect((await on(FormFactorPreset.desktop, 2, topInset: 88)).$2, 3);
      expect(
        await on(FormFactorPreset.tv, 2),
        await on(FormFactorPreset.tv, 1),
      );
    },
  );

  testWidgets(
    'the lines\' tops, from the bottom up: what the scrim is made of',
    (tester) async {
      // A desktop's 640 dp: 40 under the 4 dp dashes, 20, the 52 dp buttons, 18,
      // a meta row of 22, 14 and two title lines of 49.
      final desktop = await _layoutOn(tester, FormFactorPreset.desktop);
      expect(desktop.lift, 40 + 4 + 20);
      expect(desktop.metaTop, 640 - 64 - 52 - 18 - 22);
      expect(desktop.titleTop, desktop.metaTop! - 14 - 98);
      // A line no slide has takes no room.
      final bare = await _layoutOn(
        tester,
        FormFactorPreset.desktop,
        meta: false,
      );
      expect(bare.metaTop, isNull);
      expect(bare.titleTop, 640 - 64 - 52 - 18 - 98);
      // A logo's box is the title's place, as tall as the taller of the two.
      final logo = await _layoutOn(
        tester,
        FormFactorPreset.desktop,
        logo: true,
      );
      expect(logo.titleTop, logo.metaTop! - 14 - 140);
      expect(logo.logo, const Size(300, 140));
      // A TV's card, whose foot is the dashes' alone: 26 under the 3 dp dashes,
      // 9, a meta row of 17, 9 and two title lines of 33.
      final tv = await _layoutOn(tester, FormFactorPreset.tv);
      expect([tv.lift, tv.actionRow], [26 + 3 + 9, 0]);
      expect(tv.metaTop, 280 - 38 - 17);
      expect(tv.titleTop, tv.metaTop! - 9 - 66);
      final tvLogo = await _layoutOn(tester, FormFactorPreset.tv, logo: true);
      expect(tvLogo.titleTop, tvLogo.metaTop! - 9 - 140);
      expect(tvLogo.logo, const Size(300, 140));
    },
  );

  testWidgets(
    'the room at the end that a page may put a line in, NfHero.clearEndOf: beside the words, whatever a slide holds, and above the queue where a large window has them',
    (tester) async {
      for (final (preset, window) in const [
        (FormFactorPreset.tabletLandscape, Size(960, 600)),
        (FormFactorPreset.tabletPortrait, Size(600, 960)),
        (FormFactorPreset.tabletLandscape, Size(1366, 688)),
        (FormFactorPreset.tabletLandscape, Size(1280, 720)),
        (FormFactorPreset.tabletLandscape, Size(1280, 752)),
        (FormFactorPreset.tabletLandscape, Size(1280, 900)),
        (FormFactorPreset.desktop, Size(1200, 520)),
        (FormFactorPreset.desktop, Size(1440, 900)),
        (FormFactorPreset.phonePortrait, Size(390, 844)),
      ]) {
        for (final scale in [1.0, 1.3, 1.5, 2.0]) {
          late ({double width, double foot}) clear;
          late HeroLayout layout;
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                clear = NfHero.clearEndOf(context, contentTopInset: 88);
                layout = HeroLayout.of(
                  context,
                  logo: true,
                  meta: true,
                  topInset: 88,
                  next: 4,
                );
                return const SizedBox.shrink();
              },
            ),
            preset: preset,
            textScale: scale,
          );
          tester.view.physicalSize = window * preset.devicePixelRatio;
          await tester.pump();
          final why = '$window $scale×';
          final beside = window.width - layout.end - clear.width;
          expect(
            clear.width == 0 || beside > layout.start + layout.width,
            isTrue,
            reason: why,
          );
          expect(
            clear.foot,
            lessThanOrEqualTo(layout.queueTop ?? layout.size.height),
            reason: why,
          );
          expect(clear.foot, greaterThanOrEqualTo(0), reason: why);
        }
      }
      // A small tablet on its side has 352 dp of it, and an upright phone none.
      late double tablet;
      await pumpKit(
        tester,
        Builder(
          builder: (context) {
            tablet = NfHero.clearEndOf(context).width;
            return const SizedBox.shrink();
          },
        ),
        preset: FormFactorPreset.tabletLandscape,
      );
      tester.view.physicalSize =
          const Size(960, 600) *
          FormFactorPreset.tabletLandscape.devicePixelRatio;
      await tester.pump();
      expect(tablet, inInclusiveRange(330, 370));
      await pumpKit(
        tester,
        Builder(
          builder: (context) {
            tablet = NfHero.clearEndOf(context).width;
            return const SizedBox.shrink();
          },
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(tablet, 0);
    },
  );
}
