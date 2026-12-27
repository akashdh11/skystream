import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 4A: the line that says how far something has come: what was watched of
// a title, a download, a search that asks many add-ons. The boards draw it
// 4 dp high under the title page's Play (`Details`) and in the sources sheets
// (`Source-sheets-on-tablet-amp-desktop`), and 6 px on a TV.

const Color _track = Color(0x29FFFFFF);
const Color _trackOnArt = Color(0xCC646464);
const Color _accent = Color(0xFFE6E6E6);

final Finder _bar = find.byType(NfProgressBar);

/// Pumps [bar] in a box 200 dp wide.
Future<void> _pump(
  WidgetTester tester,
  NfProgressBar bar, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
}) => pumpKit(
  tester,
  Directionality(
    textDirection: direction,
    child: Center(child: SizedBox(width: 200, child: bar)),
  ),
  preset: preset,
);

/// A bar whose track is [track] over the whole 200 dp, filled from [from] to
/// [to], or not at all.
PaintPattern _drawn({
  Color track = _track,
  double height = 4,
  (double, double)? fill,
}) {
  final ends = Radius.circular(height / 2);
  final pattern = paints
    ..rrect(rrect: RRect.fromLTRBR(0, 0, 200, height, ends), color: track);
  if (fill case (final from, final to)) {
    pattern.rrect(
      rrect: RRect.fromLTRBR(from, 0, to, height, ends),
      color: _accent,
    );
  }
  return pattern;
}

void main() {
  testWidgets(
    'it fills with the accent from its start, over a track as wide as '
    'its box',
    (tester) async {
      await _pump(tester, const NfProgressBar(value: 0.25));
      expect(tester.getSize(_bar), const Size(200, 4));
      expect(_bar, _drawn(fill: (0, 50)));
    },
  );

  testWidgets(
    'on artwork it lies along the edge: 4 dp and square on every device, never '
    'less than the corner hides, from the right in right to left, in no layer '
    'of its own',
    (tester) async {
      for (final (preset, corner) in [
        (FormFactorPreset.phonePortrait, 12.0),
        (FormFactorPreset.desktop, 12.0),
        (FormFactorPreset.tv, 9.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final (value, long) in [
            (0.25, 50.0),
            (0.01, corner),
            (1.0, 200.0),
            (1.4, 200.0),
            (0.0, 0.0),
            (-0.2, 0.0),
            (double.nan, 0.0),
          ]) {
            await _pump(
              tester,
              NfProgressBar(value: value, onArt: true),
              preset: preset,
              direction: direction,
            );
            final why = '${preset.name}, ${direction.name}, $value';
            expect(tester.getSize(_bar), const Size(200, 4), reason: why);
            final from = direction == TextDirection.ltr ? 0.0 : 200 - long;
            final drawn = paints
              ..rect(
                rect: const Rect.fromLTWH(0, 0, 200, 4),
                color: _trackOnArt,
              );
            if (long > 0) {
              drawn.rect(
                rect: Rect.fromLTWH(from, 0, long, 4),
                color: const Color(0xFFE6E6E6),
              );
            }
            expect(_bar, drawn, reason: why);
            expect(
              _bar,
              paintsExactlyCountTimes(#drawRect, long > 0 ? 2 : 1),
              reason: why,
            );
          }
        }
        expect(
          find.descendant(of: _bar, matching: find.byType(RepaintBoundary)),
          findsNothing,
        );
      }
    },
  );

  test('the bar on artwork stands out from its track on any picture', () {
    const fill = Color(0xFFE6E6E6);
    for (var grey = 0; grey <= 255; grey += 15) {
      final track = Color.alphaBlend(
        _trackOnArt,
        Color.fromARGB(255, grey, grey, grey),
      );
      expect(
        (fill.computeLuminance() + 0.05) / (track.computeLuminance() + 0.05),
        greaterThanOrEqualTo(3),
        reason: 'on a picture of $grey',
      );
    }
  });

  testWidgets('right to left it fills from the right', (tester) async {
    await _pump(
      tester,
      const NfProgressBar(value: 0.25),
      direction: TextDirection.rtl,
    );
    expect(_bar, _drawn(fill: (150, 200)));
  });

  testWidgets('it is 3 dp high on a TV, the board\'s 6 px', (tester) async {
    await _pump(
      tester,
      const NfProgressBar(value: 0.5),
      preset: FormFactorPreset.tv,
    );
    expect(tester.getSize(_bar), const Size(200, 3));
    expect(_bar, _drawn(height: 3, fill: (0, 100)));
  });

  testWidgets(
    'what has barely begun shows as a dot, nothing shows nothing, and '
    'a value past its ends stops there',
    (tester) async {
      await _pump(tester, const NfProgressBar(value: 0.001));
      expect(_bar, _drawn(fill: (0, 4)), reason: 'as wide as it is high');
      for (final nothing in [0.0, -1.0, double.nan]) {
        await _pump(tester, NfProgressBar(value: nothing));
        expect(
          _bar,
          paintsExactlyCountTimes(#drawRRect, 1),
          reason: '$nothing',
        );
      }
      for (final whole in [1.0, 1.7, double.infinity]) {
        await _pump(tester, NfProgressBar(value: whole));
        expect(_bar, _drawn(fill: (0, 200)), reason: '$whole');
      }
    },
  );

  testWidgets(
    'with no end in sight it is dashes from one end to the other, and '
    'stands still',
    (tester) async {
      Future<List<double>> dashes(double width) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: width,
              child: const NfProgressBar(value: null),
            ),
          ),
        );
        expect(
          _bar,
          paintsExactlyCountTimes(#drawRRect, 1),
          reason: 'its track',
        );
        late List<Offset> points;
        late Paint paint;
        expect(
          _bar,
          paints..something((method, arguments) {
            if (method != #drawPoints) return false;
            points = (arguments[1] as List<Offset>);
            paint = arguments[2] as Paint;
            return true;
          }),
        );
        expect(paint.color, isSameColorAs(_accent));
        expect(paint.strokeWidth, 4);
        expect(tester.binding.hasScheduledFrame, isFalse);
        return [
          for (final (index, point) in points.indexed)
            point.dx + (index.isEven ? -2 : 2),
        ];
      }

      final ends = await dashes(200);
      expect(ends, hasLength(2 * 13));
      expect((ends.first, ends.last), (0, 200));
      for (var i = 0; i < ends.length; i += 2) {
        expect(ends[i + 1] - ends[i], moreOrLessEquals(8));
        if (i > 0) expect(ends[i] - ends[i - 1], moreOrLessEquals(8));
      }
      // A width no whole number of dashes fits: the gaps take up the rest.
      final other = await dashes(155);
      expect((other.first, other.last), (0, 155));
      expect(other[2] - other[1], inExclusiveRange(8, 10));
    },
  );

  testWidgets('a new value draws the bar once more, and nothing round it', (
    tester,
  ) async {
    final value = ValueNotifier(0.2);
    addTearDown(value.dispose);
    var beside = 0;
    await pumpKit(
      tester,
      Column(
        children: [
          SizedBox(
            width: 200,
            child: ValueListenableBuilder(
              valueListenable: value,
              builder: (context, value, _) => NfProgressBar(value: value),
            ),
          ),
          // In the same layer as the bar's place: it is the bar that keeps its
          // own drawing to itself.
          CustomPaint(
            size: const Size(10, 10),
            painter: _Counting(() => beside++),
          ),
        ],
      ),
    );
    // `paints` draws the bar by itself, so whether the frame drew it again is
    // asked of its painter.
    CustomPainter painter() => tester
        .widget<CustomPaint>(
          find.descendant(of: _bar, matching: find.byType(CustomPaint)),
        )
        .painter!;
    final before = painter();
    beside = 0;
    value.value = 0.6;
    await tester.pump();
    expect(_bar, _drawn(fill: (0, 120)));
    expect(painter().shouldRepaint(before), isTrue);
    expect(painter().shouldRepaint(painter()), isFalse);
    expect(beside, 0);
    // Nothing moves by itself: a bar that eased from value to value would ask
    // a weak TV for frames for as long as a download runs.
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'a screen reader hears its name and how far it is, and a bar beside '
    'a text that says it is silent',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        const NfProgressBar(
          value: 0.37,
          label: 'Search for links',
          valueLabel: '3 of 8',
        ),
      );
      expect(
        tester.getSemantics(_bar),
        isSemantics(label: 'Search for links', value: '3 of 8'),
      );
      await _pump(tester, const NfProgressBar(value: 0.37));
      expect(find.semantics.byValue(RegExp('.')), findsNothing);
      // With no end in sight there is only the name to say.
      await _pump(
        tester,
        const NfProgressBar(value: null, label: 'Downloading'),
      );
      expect(
        tester.getSemantics(_bar),
        isSemantics(label: 'Downloading', value: ''),
      );
      expect(
        () => NfProgressBar(value: 0.37, label: 'Downloading'),
        throwsAssertionError,
      );
      expect(
        () => NfProgressBar(value: 0.37, valueLabel: '37%'),
        throwsAssertionError,
      );
      handle.dispose();
    },
  );

  kitGolden(
    'nf_progress_bar',
    () => const _Specimen(),
  ); // from nothing to whole, on a surface and on art
}

/// Bars from nothing to whole on a surface, and the same on a light picture.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final onArt in [false, true])
        ColoredBox(
          color: onArt ? const Color(0xFF7A6A58) : context.nf.colors.sheet,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 12,
              children: [
                for (final value in [0.0, 0.01, 0.37, 1.0, null])
                  SizedBox(
                    width: 240,
                    child: NfProgressBar(value: value, onArt: onArt),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _Counting extends CustomPainter {
  _Counting(this.painted);

  final VoidCallback painted;

  @override
  void paint(Canvas canvas, Size size) => painted();

  @override
  bool shouldRepaint(_Counting oldDelegate) => false;
}
