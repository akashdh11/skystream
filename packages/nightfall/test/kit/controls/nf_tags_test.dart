import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';

// Plan 4B, Task 4B-3: what a title is about, in read-only chips. The look is
// the boards': `Details` and `TV-details`.

const Color _surface3 = Color(0xFF1A1A1A);
const Color _text2 = Color(0xFFABABAB);

const List<String> _labels = [
  'Mystery',
  'Science fiction',
  'Slow burn',
  'Based on a book',
  'Small town',
];

final Finder _tags = find.byType(NfTags);

/// The box of each tag, in the order they were given.
List<Rect> _chips(WidgetTester tester) => [
  for (final element
      in find
          .descendant(
            of: _tags,
            matching: find.byKey(const ValueKey('nf.surface')),
          )
          .evaluate())
    tester.getRect(find.byElementPredicate((e) => e == element)),
];

/// The look of the one tag on the page.
BoxDecoration _look(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(find.byKey(const ValueKey('nf.surface')))
            .decoration
        as BoxDecoration;

/// Pumps the tags of [labels] at the top of the page, [width] wide.
Future<void> _pump(
  WidgetTester tester,
  List<String> labels, {
  double width = 280,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) => pumpKit(
  tester,
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: width, child: NfTags(labels)),
  ),
  preset: preset,
  direction: direction,
  textScale: textScale,
);

void main() {
  testWidgets(
    'a tag is a stadium of surface 3, 28 high, its label 12 from each end in '
    'text-2, the label style at 500; on a TV 21 high and 9 across',
    (tester) async {
      for (final (preset, height, across) in [
        (FormFactorPreset.phonePortrait, 28.0, 12.0),
        (FormFactorPreset.tabletLandscape, 28.0, 12.0),
        (FormFactorPreset.desktop, 28.0, 12.0),
        (FormFactorPreset.tv, 21.0, 9.0),
      ]) {
        final why = preset.name;
        await _pump(tester, ['Mystery'], preset: preset);
        final chip = _chips(tester).single;
        final words = tester.getRect(find.text('Mystery'));
        expect(chip.height, height, reason: why);
        expect(
          [words.left - chip.left, chip.right - words.right],
          [across, across],
          reason: why,
        );
        expect(words.center.dy, moreOrLessEquals(chip.center.dy), reason: why);
        final text = tester.widget<Text>(find.text('Mystery'));
        expect(
          text.style,
          NfType.forDevice(preset.device).label
              .copyWith(fontWeight: FontWeight.w500, color: _text2),
          reason: why,
        );
        final box = _look(tester);
        expect(
          [box.color, box.border, box.borderRadius],
          [_surface3, null, BorderRadius.circular(height / 2)],
          reason: why,
        );
      }
    },
  );

  testWidgets(
    'they wrap, and stand 8 apart in a line and from line to line, 6 on a TV; '
    'from the right where people read that way',
    (tester) async {
      for (final (preset, gap) in [
        (FormFactorPreset.phonePortrait, 8.0),
        (FormFactorPreset.desktop, 8.0),
        (FormFactorPreset.tv, 6.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name}, ${direction.name}';
          final rtl = direction == TextDirection.rtl;
          await _pump(
            tester,
            _labels,
            preset: preset,
            direction: direction,
            width: 240,
          );
          final chips = _chips(tester);
          final row = tester.getRect(_tags);
          expect(chips, hasLength(_labels.length), reason: why);
          final lines = <double, List<Rect>>{};
          for (final chip in chips) {
            (lines[chip.top] ??= []).add(chip);
            expect(row.expandToInclude(chip), row, reason: why);
          }
          expect(lines.length, greaterThan(1), reason: why);
          for (final line in lines.values) {
            // Each line begins at the row's start.
            expect(
              rtl ? line.first.right : line.first.left,
              rtl ? row.right : row.left,
              reason: why,
            );
            for (var i = 1; i < line.length; i++) {
              expect(
                rtl
                    ? line[i - 1].left - line[i].right
                    : line[i].left - line[i - 1].right,
                moreOrLessEquals(gap),
                reason: why,
              );
            }
          }
          final tops = lines.keys.toList();
          for (var i = 1; i < tops.length; i++) {
            expect(
              tops[i] - lines[tops[i - 1]]!.first.bottom,
              gap,
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'one longer than the row ends in an ellipsis inside it, on one line, and '
    'cuts no other',
    (tester) async {
      const long = 'Based on the novel that nobody in the village talks about';
      for (final textScale in [1.0, 2.0]) {
        await _pump(
          tester,
          ['Mystery', long, 'Slow burn'],
          width: 200,
          textScale: textScale,
        );
        final why = 'at $textScale';
        final row = tester.getRect(_tags);
        final chips = _chips(tester);
        expect(row.width, 200, reason: why);
        expect([chips[1].left, chips[1].right], [0, 200], reason: why);
        expect(
          chips.map((chip) => chip.height).toSet(),
          hasLength(1),
          reason: why,
        );
        for (final (label, cut) in [
          ('Mystery', false),
          (long, true),
          ('Slow burn', false),
        ]) {
          final words = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          );
          expect(words.didExceedMaxLines, cut, reason: '$label $why');
          expect(words.overflow, TextOverflow.ellipsis, reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    },
  );

  testWidgets(
    'a tag grows with large text: no line of it is cut, and it stays a stadium',
    (tester) async {
      await _pump(tester, ['Mystery'], textScale: 2);
      final chip = _chips(tester).single;
      // The label's 18 dp line, twice.
      expect(chip.height, 36);
      expect(tester.getSize(find.text('Mystery')).height, 36);
      expect(_look(tester).borderRadius, BorderRadius.circular(18));
    },
  );

  test('a tag reads on its chip', () {
    const colors = NfColors();
    expect(
      contrastRatio(colors.text2, colors.surface3),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
    'they are for reading: no stop, no button, and each is read as it is '
    'written',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _labels, preset: FormFactorPreset.desktop);
      expect(
        find.descendant(of: _tags, matching: find.byType(FocusStop)),
        findsNothing,
      );
      expect(
        find.descendant(of: _tags, matching: find.byType(NfInteractive)),
        findsNothing,
      );
      final read = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      expect(read, _labels);
      handle.dispose();
    },
  );

  kitGolden(
    'nf_tags',
    () => const _Specimen(),
  ); // two lines of tags, and one that is cut
}

/// Two lines of tags, and one longer than the row.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 300,
    child: NfTags([
      ..._labels,
      'Based on the novel that nobody in the village talks about',
    ]),
  );
}
