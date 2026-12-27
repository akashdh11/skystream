import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 4A, Task 4A-2a: the badge that stands beside text, with its three
// tones, each on a surface and on the white of a focused TV control. Its
// looks are the boards': `Source-sheets-on-tablet-amp-desktop` and
// `Dialogs-on-TV-every-state`.

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);
const Color _onWhite2 = Color(0xFF3D3D3D);

final Finder _badge = find.byType(NfBadge);

/// The one label's style and box.
TextStyle _style(WidgetTester tester) => tester
    .widget<Text>(find.descendant(of: _badge, matching: find.byType(Text)))
    .style!;

Rect _label(WidgetTester tester) =>
    tester.getRect(find.descendant(of: _badge, matching: find.byType(Text)));

/// The glyph before the label, where the badge has one.
final Finder _icon = find.descendant(of: _badge, matching: find.byType(Icon));

/// The dot of [color] before the label.
Finder _dotOf(Color color) => find.descendant(
  of: _badge,
  matching: find.byWidgetPredicate(
    (widget) => switch (widget) {
      DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: final fill),
      ) =>
        fill == color,
      _ => false,
    },
  ),
);

/// Pumps [badge] in the middle of the page, at its own size.
Future<void> _pump(
  WidgetTester tester,
  NfBadge badge, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  TextDirection direction = TextDirection.ltr,
}) => pumpKit(
  tester,
  Center(child: badge),
  preset: preset,
  textScale: textScale,
  direction: direction,
);

void main() {
  testWidgets(
    'an outlined badge says what a thing is: a line of white at 32 % round '
    'text-1, and no fill; on white, black at 28 % round its second ink',
    (tester) async {
      for (final (onWhite, line, ink) in [
        (false, const Color(0x52FFFFFF), _text1),
        (true, const Color(0x47000000), _onWhite2),
      ]) {
        await _pump(
          tester,
          NfBadge(label: '4K', tone: NfBadgeTone.outlined, onWhite: onWhite),
        );
        expect(surfaceColor(tester, _badge), isNull, reason: '$onWhite');
        expect(
          surfaceBorder(tester, _badge),
          Border.all(color: line, width: 1),
          reason: '$onWhite',
        );
        expect(_style(tester).color, ink, reason: '$onWhite');
      }
    },
  );

  testWidgets(
    'a filled badge says a fact beside it, surface 3 under text-2, a current '
    'one the fact that stands out, under text-1, and a danger badge what is '
    'wrong, red on red, or on white red in a red line',
    (tester) async {
      for (final (tone, onWhite, fill, line, ink) in [
        (NfBadgeTone.filled, false, const Color(0xFF1A1A1A), null, _text2),
        (NfBadgeTone.filled, true, const Color(0x14000000), null, _onWhite2),
        (NfBadgeTone.current, false, const Color(0xFF1A1A1A), null, _text1),
        (
          NfBadgeTone.current,
          true,
          const Color(0x14000000),
          null,
          const Color(0xFF000000),
        ),
        (
          NfBadgeTone.danger,
          false,
          const Color(0x24FF5D5D),
          null,
          const Color(0xFFFF8A8A),
        ),
        (
          NfBadgeTone.danger,
          true,
          null,
          const Color(0x66B3261E),
          const Color(0xFFB3261E),
        ),
      ]) {
        final why = '$tone, on white: $onWhite';
        await _pump(
          tester,
          NfBadge(label: 'Cached', tone: tone, onWhite: onWhite),
        );
        expect(surfaceColor(tester, _badge), fill, reason: why);
        expect(
          surfaceBorder(tester, _badge),
          line == null ? isNull : Border.all(color: line, width: 1),
          reason: why,
        );
        expect(_style(tester).color, ink, reason: why);
      }
    },
  );

  test('every tone reads on every surface a badge lies on, and on white', () {
    const colors = NfColors();
    for (final tone in NfBadgeTone.values) {
      for (final surface in [
        colors.base,
        colors.surface1,
        colors.sheet,
        colors.surface2,
        // The best link's card.
        Color.alphaBlend(colors.accentTint, colors.sheet),
      ]) {
        final look = tone.look(colors, onWhite: false);
        final fill = Color.alphaBlend(look.fill ?? Colors.transparent, surface);
        expect(
          contrastRatio(look.ink, fill),
          greaterThanOrEqualTo(4.5),
          reason: '$tone on $surface',
        );
      }
      for (final white in [
        colors.text1,
        colors.whiteHover,
        colors.whitePressed,
      ]) {
        final look = tone.look(colors, onWhite: true);
        final fill = Color.alphaBlend(look.fill ?? Colors.transparent, white);
        expect(
          contrastRatio(look.ink, fill),
          greaterThanOrEqualTo(4.5),
          reason: '$tone on $white',
        );
      }
    }
  });

  testWidgets(
    'it is 20 high, its label 8 from each end, in the caption style at 700; '
    'half the TV board on a TV: 15 high and 6 across',
    (tester) async {
      for (final (preset, height, radius, across, size) in [
        (FormFactorPreset.phonePortrait, 20.0, 8.0, 8.0, 12.0),
        (FormFactorPreset.desktop, 20.0, 8.0, 8.0, 13.0),
        (FormFactorPreset.tv, 15.0, 6.0, 6.0, 10.0),
      ]) {
        for (final tone in NfBadgeTone.values) {
          final why = '${preset.name}, $tone';
          await _pump(
            tester,
            NfBadge(label: 'HDR', tone: tone),
            preset: preset,
          );
          final box = tester.getRect(_badge);
          final label = _label(tester);
          expect(box.height, height, reason: why);
          expect(NfBadge.heightOf(tester.element(_badge)), height, reason: why);
          expect(
            [label.left - box.left, box.right - label.right],
            [across, across],
            reason: why,
          );
          expect(label.center.dy, moreOrLessEquals(box.center.dy), reason: why);
          final style = _style(tester);
          expect(
            [style.fontSize, style.fontWeight],
            [size, FontWeight.w700],
            reason: why,
          );
          expect(
            (tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: _badge,
                            matching: find.byKey(const ValueKey('nf.surface')),
                          ),
                        )
                        .decoration
                    as BoxDecoration)
                .borderRadius,
            BorderRadius.circular(radius),
            reason: why,
          );
        }
      }
    },
  );

  testWidgets('what it says of its width is what it takes', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final caps in [true, false]) {
          await _pump(
            tester,
            NfBadge(label: 'Filler', caps: caps),
            preset: preset,
            textScale: scale,
          );
          expect(
            NfBadge.widthOf(tester.element(_badge), 'Filler', caps: caps),
            moreOrLessEquals(tester.getSize(_badge).width, epsilon: 1),
            reason: '${preset.name}, x$scale, caps: $caps',
          );
        }
      }
    }
  });

  testWidgets(
    'large text makes it as high as its line, and never cuts it; what it says '
    'of its height is what it takes',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        await _pump(
          tester,
          const NfBadge(label: '1080p', caps: false),
          preset: preset,
          textScale: 2,
        );
        final box = tester.getRect(_badge);
        expect(box.height, greaterThan(20), reason: preset.name);
        expect(
          box.height,
          greaterThanOrEqualTo(_label(tester).height),
          reason: preset.name,
        );
        expect(
          NfBadge.heightOf(tester.element(_badge)),
          box.height,
          reason: preset.name,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'its capitals are for the eye: a screen reader hears the word as it is '
    'written, and "1080p" is never "1080P"',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const NfBadge(label: 'Cached'));
      expect(find.text('CACHED'), findsOneWidget);
      expect(find.bySemanticsLabel('Cached'), findsOneWidget);
      await _pump(tester, const NfBadge(label: '1080p', caps: false));
      expect(find.text('1080p'), findsOneWidget);
      expect(find.bySemanticsLabel('1080p'), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets(
    'with too little room its label is cut on one line, with an ellipsis',
    (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: SizedBox(
            width: 80,
            child: Row(
              children: [Flexible(child: NfBadge(label: 'A very long name'))],
            ),
          ),
        ),
      );
      expect(tester.getSize(_badge).width, lessThanOrEqualTo(80));
      expect(tester.getSize(_badge).height, 20);
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: _badge, matching: find.byType(RichText)),
      );
      expect(words.didExceedMaxLines, isTrue);
      expect(words.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    },
  );

  // Plan 4B, Task 4B-3: a glyph before the label, as the provider's puzzle on
  // a title's page.

  testWidgets(
    'in large text a label without room is drawn smaller before it is '
    'cut, in a badge as high as before',
    (tester) async {
      for (final icon in [null, NfIcons.puzzle]) {
        Future<Size> sizeOf(String label, double width) async {
          await pumpKit(
            tester,
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: NfBadge(label: label, icon: icon),
              ),
            ),
            textScale: 2,
          );
          return tester.getSize(_badge);
        }

        final whole = await sizeOf('Walk Two', 600);
        final tight = await sizeOf('Walk Two', whole.width * .75);
        expect(tight.height, whole.height);
        expect(tight.width, moreOrLessEquals(whole.width * .75));
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: _badge, matching: find.byType(RichText)).last,
        );
        expect(text.didExceedMaxLines, isFalse);
        final box = tester.getRect(_badge);
        expect(_label(tester).right, lessThanOrEqualTo(box.right - 7.9));
        await sizeOf('Walk Two', whole.width * .4);
        expect(
          tester
              .renderObject<RenderParagraph>(
                find
                    .descendant(of: _badge, matching: find.byType(RichText))
                    .last,
              )
              .didExceedMaxLines,
          isTrue,
        );
      }
    },
  );

  testWidgets(
    'a glyph stands before the label in its ink, 12 high and 4 before it (9 '
    'and 3 on a TV), on the right of it where people read that way',
    (tester) async {
      for (final (preset, height, glyph, gap, across) in [
        (FormFactorPreset.phonePortrait, 20.0, 12.0, 4.0, 8.0),
        (FormFactorPreset.desktop, 20.0, 12.0, 4.0, 8.0),
        (FormFactorPreset.tv, 15.0, 9.0, 3.0, 6.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final (tone, onWhite) in [
            for (final tone in NfBadgeTone.values)
              for (final onWhite in [false, true]) (tone, onWhite),
          ]) {
            final why = '${preset.name}, ${direction.name}, $tone, $onWhite';
            await _pump(
              tester,
              NfBadge(
                label: 'Nimbus',
                icon: NfIcons.puzzle,
                tone: tone,
                onWhite: onWhite,
              ),
              preset: preset,
              direction: direction,
            );
            final box = tester.getRect(_badge);
            final icon = tester.getRect(_icon);
            final label = _label(tester);
            expect(
              direction == TextDirection.ltr
                  ? [
                      icon.left - box.left,
                      label.left - icon.right,
                      box.right - label.right,
                    ]
                  : [
                      box.right - icon.right,
                      icon.left - label.right,
                      label.left - box.left,
                    ],
              [across, gap, across],
              reason: why,
            );
            expect(
              [box.height, icon.height, icon.width],
              [height, glyph, glyph],
              reason: why,
            );
            expect(
              [icon.center.dy, label.center.dy],
              everyElement(moreOrLessEquals(box.center.dy)),
              reason: why,
            );
            expect(
              tester.widget<Icon>(_icon).color,
              _style(tester).color,
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'a glyph never changes how high a badge is, and grows with the text: with '
    'one and without, the badge is as high as it says, at 100 % and at 200 %',
    (tester) async {
      for (final preset in FormFactorPreset.values) {
        for (final textScale in [1.0, 2.0]) {
          final heights = <double>[];
          for (final icon in [null, NfIcons.puzzle]) {
            final why = '${preset.name} at $textScale, glyph: ${icon != null}';
            await _pump(
              tester,
              NfBadge(label: 'Nimbus', icon: icon),
              preset: preset,
              textScale: textScale,
            );
            final height = tester.getSize(_badge).height;
            expect(
              NfBadge.heightOf(tester.element(_badge)),
              height,
              reason: why,
            );
            heights.add(height);
          }
          expect(heights[1], heights[0], reason: '${preset.name} $textScale');
          // A TV keeps its text size.
          final tv = preset == FormFactorPreset.tv;
          expect(
            tester.getSize(_icon).height,
            tv ? 9 : 12 * textScale,
            reason: '${preset.name} $textScale',
          );
        }
      }
    },
  );

  testWidgets(
    'with too little room the label is cut and the glyph stays whole; a '
    'screen reader hears the label alone',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        const Center(
          child: SizedBox(
            width: 80,
            child: Row(
              children: [
                Flexible(
                  child: NfBadge(
                    label: 'A very long name',
                    icon: NfIcons.puzzle,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      final box = tester.getRect(_badge);
      expect(box.width, lessThanOrEqualTo(80));
      expect(tester.getSize(_icon), const Size(12, 12));
      expect(box.right - _label(tester).right, greaterThanOrEqualTo(8));
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(Text), matching: find.byType(RichText)),
      );
      expect(words.didExceedMaxLines, isTrue);
      expect(find.bySemanticsLabel('A very long name'), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    },
  );

  // Plan 4A, Task 4A-3: a dot says how a check of a link went, and a mark of the
  // caller's that it is on its way.

  testWidgets(
    'a dot stands before the label, 6 across and 4 before it (4.5 and 3 on a '
    'TV), on the right of it where people read that way',
    (tester) async {
      const green = Color(0xFF3DD68C);
      for (final (preset, height, size, gap, across) in [
        (FormFactorPreset.phonePortrait, 20.0, 6.0, 4.0, 8.0),
        (FormFactorPreset.desktop, 20.0, 6.0, 4.0, 8.0),
        (FormFactorPreset.tv, 15.0, 4.5, 3.0, 6.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final onWhite in [false, true]) {
            final why = '${preset.name}, ${direction.name}, $onWhite';
            await _pump(
              tester,
              NfBadge(label: 'Reachable', dot: green, onWhite: onWhite),
              preset: preset,
              direction: direction,
            );
            final box = tester.getRect(_badge);
            final dot = tester.getRect(_dotOf(green));
            final label = _label(tester);
            expect(
              direction == TextDirection.ltr
                  ? [dot.left - box.left, label.left - dot.right]
                  : [box.right - dot.right, dot.left - label.right],
              [across, gap],
              reason: why,
            );
            expect(
              [box.height, dot.height, dot.width],
              [height, size, size],
              reason: why,
            );
            expect(dot.center.dy, moreOrLessEquals(box.center.dy), reason: why);
          }
        }
      }
    },
  );

  testWidgets(
    "a mark of the caller's stands where a glyph does, in a box as big",
    (tester) async {
      const mark = ValueKey('mark');
      for (final (preset, size, gap) in [
        (FormFactorPreset.phonePortrait, 12.0, 4.0),
        (FormFactorPreset.tv, 9.0, 3.0),
      ]) {
        await _pump(
          tester,
          const NfBadge(
            label: 'Checking…',
            mark: SizedBox.expand(key: mark),
          ),
          preset: preset,
        );
        final at = tester.getRect(find.byKey(mark));
        expect(at.size, Size.square(size), reason: preset.name);
        expect(_label(tester).left - at.right, gap, reason: preset.name);
      }
    },
  );

  testWidgets('neither makes a badge higher, and both grow with the text', (
    tester,
  ) async {
    const mark = ValueKey('mark');
    const amber = Color(0xFFFFC107);
    for (final textScale in [1.0, 2.0]) {
      await _pump(
        tester,
        const NfBadge(label: 'Unknown'),
        textScale: textScale,
      );
      final plain = tester.getSize(_badge).height;
      await _pump(
        tester,
        const NfBadge(label: 'Unknown', dot: amber),
        textScale: textScale,
      );
      expect(tester.getSize(_badge).height, plain, reason: '$textScale');
      expect(
        tester.getSize(_dotOf(amber)),
        Size.square(6 * textScale),
        reason: '$textScale',
      );
      await _pump(
        tester,
        const NfBadge(
          label: 'Unknown',
          mark: SizedBox.expand(key: mark),
        ),
        textScale: textScale,
      );
      expect(tester.getSize(_badge).height, plain, reason: '$textScale');
      expect(
        tester.getSize(find.byKey(mark)),
        Size.square(12 * textScale),
        reason: '$textScale',
      );
    }
  });

  test('one thing stands before a label, not two', () {
    expect(
      () => NfBadge(
        label: 'Unknown',
        icon: NfIcons.puzzle,
        dot: const NfColors().success,
      ),
      throwsAssertionError,
    );
  });

  testWidgets('it is no stop and no button', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, const NfBadge(label: 'Beta'));
    expect(
      find.descendant(of: _badge, matching: find.byType(FocusStop)),
      findsNothing,
    );
    expect(tester.getSemantics(_badge), isNot(isSemantics(isButton: true)));
    handle.dispose();
  });

  kitGolden(
    'nf_badge',
    () => const _Specimen(),
  ); // the three tones on a card, and on the white of a focused TV control

  kitGolden(
    'nf_badge_glyph',
    () => const _GlyphSpecimen(),
  ); // a glyph before the label, in each tone, and dots
}

/// The three tones in a row on a card, and under it on white.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) {
    final colors = context.nf.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final onWhite in [false, true])
          ColoredBox(
            color: onWhite ? colors.text1 : colors.surface2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  NfBadge(
                    label: '1080p',
                    tone: NfBadgeTone.outlined,
                    caps: false,
                    onWhite: onWhite,
                  ),
                  NfBadge(
                    label: 'HDR',
                    tone: NfBadgeTone.outlined,
                    onWhite: onWhite,
                  ),
                  NfBadge(label: 'Cached', onWhite: onWhite),
                  NfBadge(
                    label: 'Down',
                    tone: NfBadgeTone.danger,
                    onWhite: onWhite,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// What stands before a label: a glyph in each tone, and dots, on a card and on
/// the white of a focused TV control.
class _GlyphSpecimen extends StatelessWidget {
  const _GlyphSpecimen();

  @override
  Widget build(BuildContext context) {
    final colors = context.nf.colors;
    Widget row(List<Widget> badges) => Padding(
      padding: const EdgeInsets.all(8),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: badges),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([
          for (final tone in [
            NfBadgeTone.filled,
            NfBadgeTone.outlined,
            NfBadgeTone.danger,
          ])
            NfBadge(label: 'Nimbus', icon: NfIcons.puzzle, tone: tone),
        ]),
        for (final onWhite in [false, true])
          ColoredBox(
            color: onWhite ? colors.text1 : colors.surface2,
            child: row([
              NfBadge(
                label: 'Now playing',
                dot: onWhite ? colors.onWhite1 : colors.accent,
                tone: NfBadgeTone.current,
                onWhite: onWhite,
              ),
              NfBadge(
                label: 'Reachable',
                dot: colors.success,
                onWhite: onWhite,
              ),
              NfBadge(label: 'Unknown', dot: colors.skip, onWhite: onWhite),
            ]),
          ),
      ],
    );
  }
}
