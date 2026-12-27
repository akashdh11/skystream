import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-9 (CARD-02): the grid of landscape cards. Whole columns of
// 16:9 cells, at most 220 dp wide on a phone and 340 on a larger device, and
// four on a TV, in rows of a fixed extent. Everything else is the poster
// grid's (nf_poster_grid_test.dart).

/// A landscape grid `grid` of [count] cards, card i titled `Card i` and stop
/// `grid.<i>`, on a page that scrolls. [autofocus] is the card that takes
/// focus at first, and [widths] hears each cell width passed.
Widget _page({
  int count = 12,
  int captionLines = 2,
  int? autofocus,
  List<double>? widths,
  ScrollController? controller,
}) => CustomScrollView(
  controller: controller,
  slivers: [
    NfPosterGrid(
      id: 'grid',
      itemCount: count,
      landscape: true,
      captionLines: captionLines,
      itemBuilder: (context, i, width) {
        widths?.add(width);
        return NfWideCard(
          width: width,
          artwork: const ColoredBox(color: Color(0xFF223344)),
          title: 'Card $i',
          subtitle: 'Series · 2026',
          stopId: 'grid.$i',
          order: i,
          autofocus: i == autofocus,
          onTap: () {},
        );
      },
    ),
  ],
);

/// Card [i] of the grid.
Finder _card(int i) => find.byWidgetPredicate(
  (w) => w is NfWideCard && w.stopId == 'grid.$i',
  description: 'card $i',
  skipOffstage: false,
);

/// The art of card [i].
Finder _art(int i) => find.descendant(
  of: _card(i),
  matching: find.byKey(const ValueKey('nf.art')),
  skipOffstage: false,
);

/// A context of the page, under its theme and its form factor.
BuildContext _context(WidgetTester tester) =>
    tester.element(find.byType(CustomScrollView));

/// A list of doubles as matchers that allow for rounding.
List<Matcher> _near(List<double> values) => [
  for (final value in values) moreOrLessEquals(value, epsilon: 1e-6),
];

void main() {
  testWidgets(
    'landscape cells are at most 220 dp wide on a phone and 340 on a larger '
    'device, as few as fill the row, and four on a TV',
    (tester) async {
      for (final (preset, extent, columns, cellWidth) in [
        // 390 less two gutters of 20 is 350, less one gap of 12.
        (FormFactorPreset.phonePortrait, 390.0, 2, 169.0),
        (FormFactorPreset.phonePortrait, 320.0, 2, 134.0),
        (FormFactorPreset.phoneLandscape, 844.0, 4, 192.0),
        (FormFactorPreset.tabletPortrait, 834.0, 3, 742 / 3),
        (FormFactorPreset.tabletLandscape, 1194.0, 4, 272.0),
        (FormFactorPreset.desktop, 1440.0, 4, 324.0),
        (FormFactorPreset.desktop, 1920.0, 6, 1744 / 6),
        (FormFactorPreset.desktopNarrow, 500.0, 2, 194.0),
        (FormFactorPreset.tv, 960.0, 4, 204.0),
      ]) {
        await pumpKit(tester, _page(), preset: preset);
        final layout = NfPosterGrid.layoutOf(
          _context(tester),
          extent,
          landscape: true,
        );
        expect(
          [layout.columns, layout.cellWidth],
          [columns, moreOrLessEquals(cellWidth, epsilon: 1e-6)],
          reason: '${preset.name} at $extent dp',
        );
      }

      // Never wider than that, and never a column more than it takes.
      for (final (preset, most, gutter, gap) in [
        (FormFactorPreset.phonePortrait, 220.0, 20.0, 12.0),
        (FormFactorPreset.desktop, 340.0, 48.0, 16.0),
      ]) {
        await pumpKit(tester, _page(), preset: preset);
        final context = _context(tester);
        for (var extent = 200.0; extent <= 3000; extent += 7) {
          final (:columns, :cellWidth, rowExtent: _) = NfPosterGrid.layoutOf(
            context,
            extent,
            landscape: true,
          );
          final inner = extent - 2 * gutter;
          final wider = columns == 1
              ? double.infinity
              : (inner - (columns - 2) * gap) / (columns - 1);
          expect(
            [cellWidth <= most, wider > most],
            [true, true],
            reason: '${preset.name} at $extent dp: $columns of $cellWidth',
          );
        }
        // Too narrow for its gutters: no cell, and nothing fails.
        expect(
          NfPosterGrid.layoutOf(context, 10, landscape: true).cellWidth,
          0,
        );
      }
    },
  );

  testWidgets(
    'every cell holds 16:9 art as wide as it and its captions, a wide rail\'s '
    'gap from the next',
    (tester) async {
      for (final (preset, textScale, captionLines, rowExtent) in [
        (
          FormFactorPreset.phonePortrait,
          1.0,
          2,
          169.0 * 9 / 16 + 8 + 2 * 18 + 16,
        ),
        (
          FormFactorPreset.phonePortrait,
          2.0,
          2,
          169.0 * 9 / 16 + 8 + 2 * 36 + 32,
        ),
        (FormFactorPreset.desktop, 1.0, 1, 324.0 * 9 / 16 + 8 + 2 * 20),
        (FormFactorPreset.tv, 1.0, 2, 204.0 * 9 / 16 + 6 + 15 + 14),
      ]) {
        final why = '${preset.name} at ${textScale * 100} %';
        final widths = <double>[];
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpKit(
          tester,
          _page(
            count: 30,
            captionLines: captionLines,
            widths: widths,
            controller: controller,
          ),
          preset: preset,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull, reason: why);
        final (:columns, :cellWidth, rowExtent: extent) = NfPosterGrid.layoutOf(
          _context(tester),
          preset.logicalSize.width,
          captionLines: captionLines,
          landscape: true,
        );
        expect(extent, moreOrLessEquals(rowExtent), reason: why);
        expect(widths.toSet(), {cellWidth}, reason: why);
        final rows = (30 / columns).ceil();
        expect(
          controller.position.maxScrollExtent,
          moreOrLessEquals(
            rows * rowExtent + (rows - 1) * 16 - preset.logicalSize.height,
          ),
          reason: why,
        );
        final gutter = NfSpacing.forDevice(preset.device).gutter;
        final sizes = NfSizes.forDevice(preset.device);
        for (var i = 0; i < 2 * columns; i++) {
          final cell = tester.getRect(_card(i));
          final art = tester.getRect(_art(i));
          expect(
            [
              cell.left,
              cell.top,
              cell.width,
              cell.height,
              art.top,
              art.width,
              art.height,
              tester.getRect(find.text('Card $i')).top,
            ],
            _near([
              gutter + (i % columns) * (cellWidth + sizes.railGapWide),
              (i ~/ columns) * (rowExtent + 16),
              cellWidth,
              rowExtent,
              cell.top,
              cellWidth,
              cellWidth * 9 / 16,
              art.bottom + sizes.captionGap,
            ]),
            reason: '$why, card $i',
          );
        }
      }
    },
  );

  testWidgets('focus moves over it as over posters, four a row on a TV', (
    tester,
  ) async {
    await pumpKit(
      tester,
      _page(count: 10, autofocus: 1),
      preset: FormFactorPreset.tv,
    );
    expectFocus('grid.1');
    await press(tester, 'D');
    expectFocus('grid.5');
    // The row ends at its fourth card, and the last row at its second.
    await press(tester, 'RRR');
    expectFocus('grid.7');
    await press(tester, 'D');
    expectFocus('grid.9');
  });

  testWidgets('a grid that turns landscape lays its cells out anew', (
    tester,
  ) async {
    Widget grid({required bool landscape}) => CustomScrollView(
      slivers: [
        NfPosterGrid(
          id: 'grid',
          itemCount: 8,
          landscape: landscape,
          generation: 1,
          itemBuilder: (context, i, width) =>
              SizedBox(key: ValueKey(i), width: width),
        ),
      ],
    );
    await pumpKit(tester, grid(landscape: false), preset: FormFactorPreset.tv);
    final posters = tester.getRect(find.byKey(const ValueKey(1)));
    await pumpKit(tester, grid(landscape: true), preset: FormFactorPreset.tv);
    final wide = tester.getRect(find.byKey(const ValueKey(1)));
    expect([
      posters.left,
      posters.width,
      wide.left,
      wide.width,
    ], _near([48 + 784 / 6 + 16, 784 / 6, 48 + 204 + 16, 204]));
  });

  kitGolden(
    'nf_poster_grid_landscape',
    () => const _GridSpecimen(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ],
  ); // 2 + 2 + 1 on a phone, 3 + 2 on a tablet, 4 + 1 on a desktop and a TV
}

/// The golden's specimen: five landscape cards, the last row short.
class _GridSpecimen extends StatelessWidget {
  const _GridSpecimen();

  static const List<(String, Color)> _cards = [
    ('Low Orbit', Color(0xFF335577)),
    ('Glass Harbor', Color(0xFF5B3A29)),
    ('Iron Choir', Color(0xFF2E4A3B)),
    ('Tidewater', Color(0xFF4A2E4F)),
    ('Midnight Ferry', Color(0xFF5C4B2B)),
  ];

  @override
  Widget build(BuildContext context) => CustomScrollView(
    shrinkWrap: true,
    slivers: [
      NfPosterGrid(
        id: 'specimen',
        itemCount: _cards.length,
        landscape: true,
        itemBuilder: (context, i, width) => NfWideCard(
          width: width,
          artwork: ColoredBox(color: _cards[i].$2),
          title: _cards[i].$1,
          subtitle: i.isEven ? '2026' : '2021–2024',
          stopId: 'specimen.$i',
          order: i,
          onTap: () {},
        ),
      ),
    ],
  );
}
