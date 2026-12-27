import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show PaintingContext, RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_fact_gaps.dart' show nfFactDotOf;
import 'package:nightfall/src/kit/text/nf_label_line.dart'
    show nfLabelLineWidth;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 4B, Task 4B-3: a title's line of facts, plain words with dots between them since
// 29 December 2026. Its dots, glyph and colours are those of the hero's line under a
// title (plan 3S), so the two read as one.

const Color _text1 = Color(0xFFF5F5F5);

final Finder _row = find.byType(NfFactsRow);

/// Every fact a title can have, in the order a page shows them: its year, whether it
/// still runs, how many episodes it has, its length, its content rating, its score, and
/// where it comes from.
const List<Widget> _facts = [
  NfFact('2026'),
  NfFact('Ongoing'),
  NfFact('24 episodes'),
  NfFact('48 min', semanticLabel: '48 minutes'),
  NfFact('TV-14'),
  NfFact('7.8', icon: NfIcons.star, strong: true),
  NfFact('Nimbus', aside: true),
];

/// Pumps [facts] in a row [width] wide, at the top of the page.
Future<void> _pump(
  WidgetTester tester,
  List<Widget> facts, {
  double width = 280,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  bool isLastBelow = false,
}) => pumpKit(
  tester,
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width,
      child: NfFactsRow(isLastBelow: isLastBelow, children: facts),
    ),
  ),
  preset: preset,
  direction: direction,
  textScale: textScale,
);

/// The box of each part, in the order they were given.
List<Rect> _parts(WidgetTester tester, List<Widget> facts) => [
  for (final fact in facts)
    tester.getRect(find.byWidget(fact, skipOffstage: false)),
];

/// [parts] by the line they stand on, the lines from the top.
List<List<Rect>> _lines(List<Rect> parts) {
  final lines = <List<Rect>>[];
  for (final part in parts) {
    if (lines.isEmpty || part.top >= lines.last.first.bottom) {
      lines.add([part]);
    } else {
      lines.last.add(part);
    }
  }
  return lines;
}

/// The glyph and the text of the fact that says [text].
(Rect, Rect) _glyphAndText(WidgetTester tester, String text) => (
  tester.getRect(
    find.descendant(
      of: find.widgetWithText(NfFact, text),
      matching: find.byType(Icon),
    ),
  ),
  tester.getRect(find.text(text)),
);

/// The text of [text]'s paragraph.
RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );

/// Where the row draws its dots, by the left end of each and its line's top.
List<Offset> _dots(WidgetTester tester) {
  final seen = <Offset>[];
  final row = tester.renderObject<RenderBox>(
    find
        .descendant(
          of: _row,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is MultiChildRenderObjectWidget && widget is! Flex,
          ),
        )
        .first,
  );
  final at = row.localToGlobal(Offset.zero);
  row.paint(_Dots(seen), Offset.zero);
  return [for (final dot in seen) dot + at];
}

/// Notes where a paragraph is drawn on it itself, and paints no child.
class _Dots extends Fake implements PaintingContext {
  _Dots(List<Offset> seen) : canvas = _Paper(seen);

  @override
  final Canvas canvas;

  @override
  void paintChild(RenderObject child, Offset offset) {}
}

class _Paper extends Fake implements Canvas {
  _Paper(this._seen);

  final List<Offset> _seen;

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) =>
      _seen.add(offset);
}

/// How far two facts on a line stand apart: a dot and a space at each side.
double _apart(WidgetTester tester) =>
    nfLabelLineWidth(nfFactDotOf(tester.element(_row)));

void main() {
  testWidgets(
    'on a 320 wide phone every fact shows whole, at 100 % and at 200 % text: '
    'none is lost, none is cut, none runs over the edge, and each line has one '
    'middle',
    (tester) async {
      for (final textScale in [1.0, 2.0]) {
        for (final direction in TextDirection.values) {
          final why = 'at $textScale, ${direction.name}';
          await _pump(
            tester,
            _facts,
            direction: direction,
            textScale: textScale,
          );
          expect(tester.takeException(), isNull, reason: why);
          final row = tester.getRect(_row);
          final parts = _parts(tester, _facts);
          for (final (i, part) in parts.indexed) {
            expect(row.expandToInclude(part), row, reason: '$i $why');
            expect(part.width, greaterThan(0), reason: '$i $why');
          }
          for (final element
              in find
                  .descendant(of: _row, matching: find.byType(RichText))
                  .evaluate()) {
            expect(
              (element.renderObject! as RenderParagraph).didExceedMaxLines,
              isFalse,
              reason: '${element.widget} $why',
            );
          }
          final lines = _lines(parts);
          expect(lines.length, greaterThan(1), reason: why);
          for (final line in lines) {
            for (final part in line) {
              expect(
                part.center.dy,
                moreOrLessEquals(line.first.center.dy),
                reason: why,
              );
            }
          }
        }
      }
    },
  );

  testWidgets('a dot stands between two parts of a line and none at its ends; the lines begin at '
      'the start of the row and lie right under each other', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final direction in TextDirection.values) {
        final why = '${preset.name}, ${direction.name}';
        final rtl = direction == TextDirection.rtl;
        await _pump(
          tester,
          _facts,
          width: 200,
          preset: preset,
          direction: direction,
        );
        final row = tester.getRect(_row);
        final lines = _lines(_parts(tester, _facts));
        final high = NfFactsRow.lineHeightOf(tester.element(_row));
        final apart = _apart(tester);
        expect(apart, inInclusiveRange(5, 14), reason: why);
        expect(lines.length, greaterThan(1), reason: why);
        expect(row.height, high * lines.length, reason: why);
        expect(
          NfFactsRow.heightOf(tester.element(_row), lines.length),
          row.height,
          reason: why,
        );
        final gaps = <double>[];
        for (final (i, line) in lines.indexed) {
          expect(
            rtl ? line.first.right : line.first.left,
            rtl ? row.right : row.left,
            reason: why,
          );
          expect(
            line.first.center.dy,
            moreOrLessEquals(row.top + (i + .5) * high),
            reason: why,
          );
          for (var i = 1; i < line.length; i++) {
            final (before, after) = rtl
                ? (line[i], line[i - 1])
                : (line[i - 1], line[i]);
            expect(after.left - before.right, moreOrLessEquals(apart));
            gaps.add(before.right);
          }
        }
        // One dot in each gap, and no other.
        final dots = [for (final dot in _dots(tester)) dot.dx]..sort();
        gaps.sort();
        expect(dots, hasLength(gaps.length), reason: why);
        for (final (i, left) in gaps.indexed) {
          expect(dots[i], moreOrLessEquals(left, epsilon: .5), reason: why);
        }
      }
    }
  });

  testWidgets(
    'the last may have a line of its own, and there is no dot before it',
    (tester) async {
      const few = [NfFact('2026'), NfFact('Nimbus', aside: true)];
      for (final isLastBelow in [false, true]) {
        await _pump(tester, few, isLastBelow: isLastBelow);
        final [year, source] = _parts(tester, few);
        expect(source.top == year.top, !isLastBelow);
        expect(source.left == year.left, isLastBelow);
        expect(_dots(tester), hasLength(isLastBelow ? 0 : 1));
      }
      // Alone it has the first.
      await _pump(tester, few.sublist(1), isLastBelow: true);
      expect(
        tester.getSize(_row).height,
        NfFactsRow.lineHeightOf(tester.element(_row)),
      );
    },
  );

  testWidgets(
    'the score is a star and a number, 4 apart (3 on a TV), the star as high as '
    'the text at the text scale, and on its right where people read that way',
    (tester) async {
      for (final (preset, textScale, glyph, gap) in [
        (FormFactorPreset.phonePortrait, 1.0, 13.0, 4.0),
        (FormFactorPreset.phonePortrait, 2.0, 26.0, 4.0),
        (FormFactorPreset.tabletLandscape, 1.0, 14.0, 4.0),
        (FormFactorPreset.desktop, 1.0, 14.0, 4.0),
        (FormFactorPreset.tv, 1.0, 11.0, 3.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} at $textScale, ${direction.name}';
          await _pump(
            tester,
            const [NfFact('7.8', icon: NfIcons.star, strong: true)],
            preset: preset,
            textScale: textScale,
            direction: direction,
          );
          final (icon, text) = _glyphAndText(tester, '7.8');
          expect(icon.size, Size(glyph, glyph), reason: why);
          expect(
            direction == TextDirection.ltr
                ? text.left - icon.right
                : icon.left - text.right,
            gap,
            reason: why,
          );
          expect(icon.center.dy, moreOrLessEquals(text.center.dy), reason: why);
        }
      }
    },
  );

  testWidgets(
    'a fact is the label style at 500 in the quiet ink of a picture; the score stands '
    'out as the label style in text-1, its star too; where the title comes from is '
    'quieter by its weight, for a darker ink would not read on a white picture',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final label = NfType.forDevice(preset.device).label;
        await _pump(tester, _facts, preset: preset);
        for (final (text, style) in [
          (
            '2026',
            label.copyWith(fontWeight: FontWeight.w500, color: NfOverArt.quiet),
          ),
          ('7.8', label.copyWith(color: _text1)),
          (
            'Nimbus',
            label.copyWith(fontWeight: FontWeight.w400, color: NfOverArt.quiet),
          ),
        ]) {
          expect(
            tester.widget<Text>(find.text(text)).style,
            style,
            reason: '$text, ${preset.name}',
          );
        }
        expect(tester.widget<Icon>(find.byType(Icon)).color, _text1);
      }
    },
  );

  testWidgets(
    'in large text a part wider than the row is set smaller, and cut only '
    'where it has no room at its usual size either',
    (tester) async {
      const name = 'com.example.plugin';
      Future<(Rect, bool)> at(double width, double textScale) async {
        await _pump(
          tester,
          const [NfFact('2026'), NfFact(name, aside: true)],
          width: width,
          textScale: textScale,
        );
        return (
          tester.getRect(find.widgetWithText(NfFact, name)),
          _paragraph(tester, name).didExceedMaxLines,
        );
      }

      final (usual, _) = await at(600, 1);
      final (large, _) = await at(600, 2);
      expect(large.width, greaterThan(1.8 * usual.width));
      final (fitted, isCut) = await at(1.4 * usual.width, 2);
      expect(isCut, isFalse);
      expect(fitted.width, moreOrLessEquals(1.4 * usual.width, epsilon: .1));
      expect(fitted.height, large.height);
      expect((await at(.9 * usual.width, 2)).$2, isTrue);
    },
  );

  testWidgets(
    'one part wider than the row is cut to it with an ellipsis, its glyph '
    'whole, and the others keep their words',
    (tester) async {
      const long = 'A provider with a name that no phone has the room for';
      await _pump(tester, const [
        NfFact(long),
        NfFact('$long.', icon: NfIcons.star),
        NfFact('2026'),
      ], width: 200);
      expect(tester.takeException(), isNull);
      for (final text in [long, '$long.']) {
        final part = tester.getRect(find.widgetWithText(NfFact, text));
        expect([part.left, part.right], [0, 200], reason: text);
        expect(_paragraph(tester, text).didExceedMaxLines, isTrue);
        expect(_paragraph(tester, text).overflow, TextOverflow.ellipsis);
      }
      final (star, text) = _glyphAndText(tester, '$long.');
      expect(star.width, 13);
      expect(star.right, lessThan(text.left));
      expect(_paragraph(tester, '2026').didExceedMaxLines, isFalse);
    },
  );

  testWidgets(
    'a screen reader hears the facts in their order, each by its own words or '
    'the name it was given, and no star and no dot',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _facts, width: 700, preset: FormFactorPreset.desktop);
      final read = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      expect(read, [
        '2026',
        'Ongoing',
        '24 episodes',
        '48 minutes',
        'TV-14',
        '7.8',
        'Nimbus',
      ]);
      handle.dispose();
    },
  );

  testWidgets('it is no stop and no button', (tester) async {
    await _pump(tester, _facts);
    expect(
      find.descendant(of: _row, matching: find.byType(FocusStop)),
      findsNothing,
    );
    expect(
      find.descendant(of: _row, matching: find.byType(NfInteractive)),
      findsNothing,
    );
  });

  kitGolden(
    'nf_facts_row',
    () => const _Specimen(),
  ); // every fact on one line, and wrapped on a narrow page
}

/// Every fact in a row as wide as a phone's page, and as wide as a pane.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 24,
    children: [
      SizedBox(width: 350, child: NfFactsRow(children: _facts)),
      SizedBox(
        width: 200,
        child: NfFactsRow(isLastBelow: true, children: _facts),
      ),
    ],
  );
}
