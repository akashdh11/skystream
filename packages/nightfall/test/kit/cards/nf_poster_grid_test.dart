import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/focus_group.dart' show BandReveal;
import 'package:nightfall/src/kit/cards/nf_caption_lines.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-6 (Rulings 3C-21 and 3C-34; R3-50, TVN-06): the poster
// grid. Whole columns by window class, each cell's width from the width inside
// the gutters, rows of a fixed extent from the first build, and 2-D focus.

/// Every card's subtitle, which a one-line grid does not draw.
const String _subtitle = 'Movie · 2026';

/// Every card's hover line, which a one-line grid does not draw either.
const String _hoverLine = 'Movie · 2026 · ★ 7.4';

/// The grid's cards: card i titled `Card i` and stop `grid.<i>`. [built] hears
/// each index built and [widths] each cell width passed; [autofocus] is the
/// index of the card that takes focus at first.
Widget Function(BuildContext context, int index, double cellWidth) _cards({
  List<int>? built,
  List<double>? widths,
  int? autofocus,
}) => (context, i, width) {
  built?.add(i);
  widths?.add(width);
  return NfPosterCard(
    width: width,
    artwork: const ColoredBox(color: Color(0xFF223344)),
    title: 'Card $i',
    subtitle: _subtitle,
    hoverLine: _hoverLine,
    stopId: 'grid.$i',
    order: i,
    autofocus: i == autofocus,
    onTap: () {},
  );
};

/// A pushed page's header with a subtitle: 70 dp high on a TV, its title's
/// top 28 dp down (the review's probes K, K2 and K3).
const Widget _header = NfPageHeader(
  title: 'Popular movies',
  subtitle: 'Cinemeta',
);

/// A page that scrolls: [above], when given, over the grid `grid` of [count]
/// posters, card i titled `Card i` and stop `grid.<i>`.
///
/// [built] hears each index the grid builds and [widths] each cell width it
/// passes; [autofocus] is the index of the card that takes focus at first.
/// [captionLines], when given, is passed on; null leaves the grid's default.
/// [generation] is the grid's.
Widget _page({
  int count = 12,
  int? captionLines,
  int? generation,
  ScrollController? controller,
  List<int>? built,
  List<double>? widths,
  Widget? above,
  int? autofocus,
}) {
  final card = _cards(built: built, widths: widths, autofocus: autofocus);
  return CustomScrollView(
    controller: controller,
    slivers: [
      if (above != null) SliverToBoxAdapter(child: above),
      if (captionLines == null)
        NfPosterGrid(
          id: 'grid',
          itemCount: count,
          itemBuilder: card,
          generation: generation,
        )
      else
        NfPosterGrid(
          id: 'grid',
          itemCount: count,
          itemBuilder: card,
          captionLines: captionLines,
          generation: generation,
        ),
    ],
  );
}

/// A TV library of two tabs in a horizontal pager, which only code turns
/// (the review's probe T): tab 1 a stop `t0`, and tab 2, shown at first, a
/// page of its own, [page], holding the 70 dp header over a grid of 36 posters
/// with card 1 focused. With [contentGroup] a group `tab2` holds the page, as
/// a tab's content group does.
Widget _pager(
  PageController pager,
  ScrollController page, {
  required bool contentGroup,
}) {
  final Widget content = CustomScrollView(
    controller: page,
    slivers: [
      const SliverToBoxAdapter(child: _header),
      NfPosterGrid(
        id: 'grid',
        itemCount: 36,
        itemBuilder: _cards(autofocus: 0),
      ),
    ],
  );
  return FocusGroup(
    id: 'library',
    kind: FocusGroupKind.panel,
    child: PageView(
      controller: pager,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const FocusGroup(
          id: 'tab1',
          kind: FocusGroupKind.panel,
          child: Center(child: TestStop('t0', size: Size(100, 40))),
        ),
        if (contentGroup)
          FocusGroup(id: 'tab2', kind: FocusGroupKind.panel, child: content)
        else
          content,
      ],
    ),
  );
}

/// Card [i] of the grid, built in view or in the scroll view's cache.
Finder _card(int i) => find.byWidgetPredicate(
  (w) => w is NfPosterCard && w.stopId == 'grid.$i',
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

/// The indices of the cards the grid has built, in order.
List<int> _mounted(WidgetTester tester) => [
  for (final card in tester.widgetList<NfPosterCard>(
    find.byType(NfPosterCard, skipOffstage: false),
  ))
    card.order!,
]..sort();

/// The cards level with card 1 (index 0): the grid's first row.
List<int> _firstRow(WidgetTester tester) {
  final top = tester.getRect(_card(0)).top;
  return [
    for (final i in _mounted(tester))
      if (tester.getRect(_card(i)).top == top) i,
  ];
}

/// A list of doubles as matchers that allow for rounding.
List<Matcher> _near(List<double> values) => [
  for (final value in values) moreOrLessEquals(value, epsilon: 1e-6),
];

/// [page] under a stop `above` that its scroll never moves, as a filter row
/// pinned over a grid is; `above` takes focus at first.
Widget _pinnedAbove(Widget page) => Column(
  children: [
    const TestStop('above', autofocus: true, size: Size(120, 40)),
    Expanded(child: page),
  ],
);

/// Focuses `above` as the app does, so the grid keeps the card focused last
/// in it.
Future<void> _focusAbove(WidgetTester tester) async {
  final context = tester.element(find.byKey(TestStop.boxKey('above')));
  expect(
    FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), 'above'),
    isTrue,
  );
  await tester.pump();
  expectFocus('above');
}

void main() {
  testWidgets(
    'the columns follow the window class: 3 on phonePortrait, 4 on tabletPortrait, 5 on tabletLandscape, 7 on desktop and 6 on tv',
    (tester) async {
      for (final (preset, columns) in [
        (FormFactorPreset.phonePortrait, 3),
        (FormFactorPreset.tabletPortrait, 4),
        (FormFactorPreset.tabletLandscape, 5),
        (FormFactorPreset.desktop, 7),
        (FormFactorPreset.tv, 6),
      ]) {
        await pumpKit(tester, _page(count: 30), preset: preset);
        final layout = NfPosterGrid.layoutOf(
          _context(tester),
          preset.logicalSize.width,
        );
        expect(
          [layout.columns, _firstRow(tester)],
          [
            columns,
            [for (var i = 0; i < columns; i++) i],
          ],
          reason: preset.name,
        );
      }
      // A large window takes as many 160 dp cells as fit: 1,920 dp less the
      // gutters is 1,824, and (1,824 + 16) ÷ (160 + 16) is 10.45.
      await pumpKit(tester, _page(), preset: FormFactorPreset.desktop);
      expect(NfPosterGrid.layoutOf(_context(tester), 1920).columns, 10);
    },
  );

  testWidgets(
    'layoutOf takes the whole extent and the grid pads itself by the gutter at each side',
    (tester) async {
      for (final (preset, extent, columns, cellWidth, gutter) in [
        // 390 less two gutters of 20 is 350, less two gaps of 10 is 330.
        (FormFactorPreset.phonePortrait, 390.0, 3, 110.0, 20.0),
        (FormFactorPreset.phonePortrait, 300.0, 3, 80.0, 20.0),
        // 1,440 less two gutters of 48 is 1,344, less six gaps of 16.
        (FormFactorPreset.desktop, 1440.0, 7, 1248 / 7, 48.0),
        // A large window, the grid narrower: the window's class counts, not
        // the grid's (800 dp would be medium, 4). (704 + 16) ÷ 176 is 4.09,
        // and a large window never has fewer than 5.
        (FormFactorPreset.desktop, 800.0, 5, 128.0, 48.0),
        (FormFactorPreset.tv, 960.0, 6, 784 / 6, 48.0),
        // Beside a search's letter grid: 648 dp on a page of its own, 608
        // beside the rail. Six would be 78 and 72 dp wide.
        (FormFactorPreset.tv, 648.0, 4, 126.0, 48.0),
        (FormFactorPreset.tv, 608.0, 4, 116.0, 48.0),
        // The narrowest box that holds six of 96 dp, and one under it.
        (FormFactorPreset.tv, 752.0, 6, 96.0, 48.0),
        (FormFactorPreset.tv, 751.0, 4, 151.75, 48.0),
      ]) {
        final why = '${preset.name} at $extent dp';
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(width: extent, child: _page(count: 12)),
          ),
          preset: preset,
        );
        final layout = NfPosterGrid.layoutOf(_context(tester), extent);
        expect(layout.columns, columns, reason: why);
        final first = tester.getRect(_card(0));
        final last = tester.getRect(_card(columns - 1));
        expect(
          [layout.cellWidth, first.width, first.left, last.right],
          _near([cellWidth, cellWidth, gutter, extent - gutter]),
          reason: why,
        );
      }
    },
  );

  testWidgets(
    "every cell is layoutOf's width with 2:3 art and its captions, and the row's extent is final at the first build",
    (tester) async {
      for (final (preset, textScale, rowExtent) in [
        // 110 × 1.5, the caption gap, two label lines and a caption line.
        (FormFactorPreset.phonePortrait, 1.0, 165.0 + 8 + 2 * 18 + 16),
        // At 200 % each line is twice as high.
        (FormFactorPreset.phonePortrait, 2.0, 165.0 + 8 + 2 * 36 + 32),
        (FormFactorPreset.desktop, 1.0, 1248 / 7 * 1.5 + 8 + 2 * 20 + 18),
        // A TV keeps its text at 100 %, and a title on one line.
        (FormFactorPreset.tv, 2.0, 784 / 6 * 1.5 + 6 + 15 + 14),
      ]) {
        final why = '${preset.name} at ${textScale * 100} %';
        final built = <int>[];
        final widths = <double>[];
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await pumpKit(
          tester,
          _page(
            count: 30,
            built: built,
            widths: widths,
            controller: controller,
          ),
          preset: preset,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull, reason: why);
        final layout = NfPosterGrid.layoutOf(
          _context(tester),
          preset.logicalSize.width,
        );
        final columns = layout.columns;
        final cellWidth = layout.cellWidth;
        final sizes = NfSizes.forDevice(preset.device);
        final gutter = NfSpacing.forDevice(preset.device).gutter;
        expect(layout.rowExtent, moreOrLessEquals(rowExtent), reason: why);
        // Each card was built once, at layoutOf's width: the grid never laid
        // a cell out at another width and built it again.
        expect(
          [built.length, widths.toSet()],
          [
            built.toSet().length,
            {cellWidth},
          ],
          reason: why,
        );
        // The rows are 16 dp apart, and the scroll's extent is theirs before
        // any scroll: the grid never measures a cell.
        final rows = (30 / columns).ceil();
        expect(
          controller.position.maxScrollExtent,
          moreOrLessEquals(
            rows * rowExtent + (rows - 1) * 16 - preset.logicalSize.height,
          ),
          reason: why,
        );
        // The first two rows: each cell in its place, its art 2:3 at its top,
        // the title the caption gap under the art and the subtitle under it.
        for (var i = 0; i < 2 * columns; i++) {
          final cell = tester.getRect(_card(i));
          final art = tester.getRect(_art(i));
          final title = tester.getRect(find.text('Card $i'));
          // In large text the subtitle is drawn smaller, in the middle of a
          // line that stands where it stood: the line is measured.
          final line = find.descendant(
            of: _card(i),
            matching: textScale > 1 && preset.device != DeviceClass.tv
                ? find.byType(NfFitLine)
                : find.text(_subtitle),
          );
          final subtitle = tester.getRect(line);
          final left =
              gutter + (i % columns) * (cellWidth + sizes.railGapPoster);
          final top = (i ~/ columns) * (rowExtent + 16);
          expect(
            [
              cell.left,
              cell.top,
              cell.width,
              cell.height,
              art.left,
              art.top,
              art.width,
              art.height,
              title.left,
              title.top,
              subtitle.top,
            ],
            _near([
              left,
              top,
              cellWidth,
              rowExtent,
              left,
              top,
              cellWidth,
              cellWidth * 1.5,
              left,
              top + cellWidth * 1.5 + sizes.captionGap,
              title.bottom,
            ]),
            reason: '$why, card $i',
          );
        }
      }
    },
  );

  testWidgets('Down keeps the column, nearest by centre', (tester) async {
    // Three rows of six on a TV, of seven on a desktop's keyboard.
    for (final (preset, columns) in [
      (FormFactorPreset.tv, 6),
      (FormFactorPreset.desktop, 7),
    ]) {
      final why = preset.name;
      await pumpKit(
        tester,
        _page(count: 3 * columns, autofocus: 2),
        preset: preset,
      );
      expect(focusedStopId(), 'grid.2', reason: why);
      await press(tester, 'D');
      expect(focusedStopId(), 'grid.${2 + columns}', reason: '$why: Down');
      await press(tester, 'D');
      expect(
        focusedStopId(),
        'grid.${2 + 2 * columns}',
        reason: '$why: Down again',
      );
      await press(tester, 'D');
      expect(
        focusedStopId(),
        'grid.${2 + 2 * columns}',
        reason: '$why: Down on the last row, with nothing below, stays',
      );
      await press(tester, 'RU');
      expect(focusedStopId(), 'grid.${3 + columns}', reason: '$why: Up');
      await press(tester, 'LLLU');
      expect(focusedStopId(), 'grid.0', reason: '$why: Up from column 1');
    }
  });

  testWidgets(
    'Down from a full row onto a short last row takes its last card',
    (tester) async {
      // Six, then two: the short row's cards are under columns 1 and 2.
      await pumpKit(
        tester,
        _page(count: 8, autofocus: 5),
        preset: FormFactorPreset.tv,
      );
      expectFocus('grid.5');
      await press(tester, 'D');
      expectFocus('grid.7');
      // Up keeps the column it came down in.
      await press(tester, 'U');
      expectFocus('grid.1');
      // From column 5 too, the nearest by centre is the short row's last card.
      await press(tester, 'RRRD');
      expectFocus('grid.7');
      // And from column 1, the card under it.
      await press(tester, 'U');
      await press(tester, 'L');
      await press(tester, 'D');
      expectFocus('grid.6');
    },
  );

  testWidgets(
    'the start direction from column 1 hands the press to the edge rule',
    (tester) async {
      final edges = <TraversalDirection>[];
      await pumpKit(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.panel,
          onEdge: (direction) {
            edges.add(direction);
            return false;
          },
          child: _page(count: 12, autofocus: 6),
        ),
        preset: FormFactorPreset.tv,
      );
      expectFocus('grid.6');
      // Left from column 1 is the edge rule's: the page hears it, and with
      // nothing taking it, focus stays.
      await press(tester, 'L');
      expect(
        [focusedStopId(), edges],
        [
          'grid.6',
          [TraversalDirection.left],
        ],
      );
      // Right walks the row, and on its last card stays, asking no edge rule.
      await press(tester, 'RRRRR');
      expectFocus('grid.11');
      await press(tester, 'R');
      expect(
        [focusedStopId(), edges],
        [
          'grid.11',
          [TraversalDirection.left],
        ],
      );
    },
  );

  testWidgets('entering the grid lands on the remembered card, else card 1', (
    tester,
  ) async {
    // A stop over the grid's last column, so geometry alone would enter there.
    await pumpKit(
      tester,
      _page(
        count: 12,
        above: const Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TestStop('above', autofocus: true, size: Size(120, 40)),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    expectFocus('above');
    await press(tester, 'D');
    expectFocus('grid.0');
    await press(tester, 'RRR');
    expectFocus('grid.3');
    // Up from the first row leaves the grid, and Down comes back to card 4.
    await press(tester, 'U');
    expectFocus('above');
    await press(tester, 'D');
    expectFocus('grid.3');
  });

  testWidgets(
    "the grid builds its cells lazily, keeps none alive, and a one-line grid drops the caption line and its cards' subtitles",
    (tester) async {
      final built = <int>[];
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        _page(count: 1000, built: built, controller: controller),
      );
      // Rows of 225 dp, 16 apart: the view's 844 dp and the 250 dp the scroll
      // view lays out past it reach 1,094 dp, into row 5 and not row 6.
      expect(built, [for (var i = 0; i < 15; i++) i]);
      expect(
        find.descendant(
          of: find.byType(SliverGrid),
          matching: find.byType(AutomaticKeepAlive, skipOffstage: false),
        ),
        findsNothing,
      );
      // Twenty rows down, the first cards are let go: what is laid out is the
      // view and 250 dp at each side of it, rows 19 to 25.
      controller.jumpTo(20 * 241.0);
      await tester.pump();
      expect(_mounted(tester), [for (var i = 54; i <= 74; i++) i]);

      // One caption line: the title alone, and the row that much shorter.
      for (final (preset, rowExtent) in [
        (FormFactorPreset.phonePortrait, 165.0 + 8 + 2 * 18),
        (FormFactorPreset.tv, 784 / 6 * 1.5 + 6 + 15),
      ]) {
        final why = preset.name;
        // Two rows wherever there are six columns or fewer.
        await pumpKit(
          tester,
          _page(count: 12, captionLines: 1),
          preset: preset,
        );
        final layout = NfPosterGrid.layoutOf(
          _context(tester),
          preset.logicalSize.width,
          captionLines: 1,
        );
        expect(
          [
            layout.rowExtent,
            tester.getRect(_card(0)).height,
            tester.getRect(_card(layout.columns)).top,
          ],
          _near([rowExtent, rowExtent, rowExtent + 16]),
          reason: why,
        );
        expect(
          [
            find.text('Card 0').evaluate().length,
            find.text(_subtitle).evaluate().length,
            NfCaptionLines.of(tester.element(_card(0))),
          ],
          [1, 0, 1],
          reason: why,
        );
      }
      // Two, the default, draw every subtitle.
      await pumpKit(tester, _page(count: 6));
      expect(
        [
          find.text(_subtitle).evaluate().length,
          NfCaptionLines.of(tester.element(_card(0))),
        ],
        [6, 2],
      );
      // Nor a hover line under a pointer.
      await pumpKit(
        tester,
        _page(count: 6, captionLines: 1),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, _card(1));
      await tester.pumpAndSettle();
      expect(
        [
          visualScale(
            tester,
            find.descendant(
              of: _card(1),
              matching: find.byKey(const ValueKey('nf.art')),
            ),
          ),
          find.text(_hoverLine).evaluate().length,
        ],
        [1.05, 0],
      );
    },
  );

  testWidgets(
    'column 1 is at the right in RTL, and the start direction from it hands the press to the edge rule',
    (tester) async {
      final edges = <TraversalDirection>[];
      await pumpKit(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.panel,
          onEdge: (direction) {
            edges.add(direction);
            return false;
          },
          child: _page(count: 8, autofocus: 0),
        ),
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
      );
      // Card 1 on the gutter at the right, card 2 to its left, card 6 on the
      // gutter at the left, and the short row's first card under card 1.
      final first = tester.getRect(_card(0));
      expect([
        first.right,
        tester.getRect(_card(1)).right,
        tester.getRect(_card(5)).left,
        tester.getRect(_card(6)).right,
      ], _near([960 - 48, first.left - 16, 48, 960 - 48]));
      // Right, the start direction in RTL, from column 1 is the edge rule's.
      await press(tester, 'R');
      expect(
        [focusedStopId(), edges],
        [
          'grid.0',
          [TraversalDirection.right],
        ],
      );
      await press(tester, 'L');
      expectFocus('grid.1');
      // The short row's first card is column 1 too.
      await press(tester, 'DR');
      expectFocus('grid.6');
      await press(tester, 'R');
      expect(
        [focusedStopId(), edges],
        [
          'grid.6',
          [TraversalDirection.right, TraversalDirection.right],
        ],
      );
    },
  );

  testWidgets('under Reduce Motion a reveal in the grid jumps', (tester) async {
    controllersAtFullLength();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKit(
      tester,
      _page(count: 36, controller: controller, autofocus: 0),
      preset: FormFactorPreset.tv,
      reduceMotion: true,
    );
    expectFocus('grid.0');
    // One press on its own, as a run of presses jumps anyway.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.sendKeyEvent(
      LogicalKeyboardKey.arrowDown,
      platform: 'android',
    );
    await tester.pump();
    expectFocus('grid.6');
    // Row 2 starts at 231 + 16 dp, and goes to the keyline 48 dp down in the
    // frame of the press, with no glide left running.
    expect(
      [controller.offset, controller.position.activity],
      [moreOrLessEquals(247.0 - 48), isA<IdleScrollActivity>()],
    );
    expect(await movingBoxes(tester), isEmpty);
  });

  kitGolden(
    'nf_poster_grid',
    () => const _GridSpecimen(cells: 8),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
    ],
  ); // 3 + 3 + 2 on a phone, 5 + 3 on a tablet: the last row short
  kitGolden(
    'nf_poster_grid',
    () => const _GridSpecimen(cells: 11),
    presets: const [FormFactorPreset.desktop, FormFactorPreset.tv],
  ); // 7 + 4 on a desktop, 6 + 5 on a TV: the last row short

  // Beyond the brief: where a reveal puts the row, which the grid's own band
  // policy decides whatever the page round it says, and what a scroll costs.

  testWidgets(
    'a reveal puts rows 2 on 48 dp from the top on a TV and row 1 at the top of the page, and centres a clipped row elsewhere, whatever the page round the grid says',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      // A page that would centre every band it reveals.
      Widget page(Widget grid) => FocusGroup(
        id: 'page',
        kind: FocusGroupKind.list,
        reveal: const RevealPolicy.centre(),
        child: grid,
      );
      await pumpKit(
        tester,
        page(_page(count: 36, controller: controller, autofocus: 0)),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      // Rows of 231 dp, 16 apart: each row's top goes to the 48 dp keyline.
      await press(tester, 'D');
      expect(controller.offset, moreOrLessEquals(247.0 - 48), reason: 'row 2');
      await press(tester, 'D');
      expect(
        controller.offset,
        moreOrLessEquals(2 * 247.0 - 48),
        reason: 'row 3',
      );
      // Row 1 keeps the page at its top (Ruling 3C-49).
      await press(tester, 'UU');
      expectFocus('grid.0');
      expect(controller.offset, 0, reason: 'row 1');
      // Off a TV a row in view stays, and a clipped one is centred.
      await pumpKit(
        tester,
        page(_page(count: 36, controller: controller, autofocus: 0)),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      final layout = NfPosterGrid.layoutOf(_context(tester), 1440);
      final pitch = layout.rowExtent + 16;
      await press(tester, 'D');
      expectFocus('grid.7');
      expect(controller.offset, 0, reason: 'row 2 is in view');
      await press(tester, 'D');
      expectFocus('grid.14');
      // Row 3 runs from 2 pitches down to a row's extent below that, past the
      // 900 dp view: its middle goes to the view's.
      expect(
        controller.offset,
        moreOrLessEquals(2 * pitch + layout.rowExtent / 2 - 900 / 2),
        reason: 'row 3 is clipped',
      );
    },
  );

  // Fix round 1 (Ruling 3C-49): on a TV, focus in row 1 keeps the page at its
  // top (AA §4.2); and the grid lays out again when its layout changes under
  // the same widget.

  testWidgets(
    'on a TV, entering row 1 under a header keeps the page at its top, row 2 goes to the 48 dp keyline, and Up comes back to the top',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      // The route's first focus, as a TV page takes it: placed after the
      // first frame, and revealed (the review's probe K2).
      await pumpKit(
        tester,
        InitialFocus(
          stopId: 'grid.0',
          child: _page(count: 36, controller: controller, above: _header),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await tester.pump();
      expectFocus('grid.0');
      // The page at its top: the whole header, its title 28 dp down.
      expect(
        [controller.offset, tester.getRect(find.text('Popular movies')).top],
        [0, 28],
      );
      // Row 2 leads at 70 + 247 dp, and its top goes to the keyline (probe
      // K); Up comes back to the top.
      await press(tester, 'D');
      expectFocus('grid.6');
      expect(controller.offset, moreOrLessEquals(70 + 247.0 - 48));
      await press(tester, 'U');
      expectFocus('grid.0');
      expect(controller.offset, 0);
    },
  );

  testWidgets(
    'on a TV, Down from a stop over the grid into row 1 keeps the page at its top',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      // A 40 dp stop between the header and the grid, as a catalog's genre
      // chips are (probe K3): row 1 leads at 110, which the keyline would
      // put at 48 by scrolling 62.
      await pumpKit(
        tester,
        _page(
          count: 36,
          controller: controller,
          above: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header,
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TestStop('chips', autofocus: true, size: Size(120, 40)),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      expectFocus('chips');
      await press(tester, 'D');
      expectFocus('grid.0');
      expect(
        [controller.offset, tester.getRect(find.text('Popular movies')).top],
        [0, 28],
      );
    },
  );

  // Search's list of site checks, open over its grid (plan 3I, Task 3I-7c).
  testWidgets(
    'on a TV, under more than a header the page gives way by the least that shows row 1 whole, 27 dp over the foot',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        _page(
          count: 36,
          controller: controller,
          above: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header,
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TestStop('list', autofocus: true, size: Size(120, 300)),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      expectFocus('list');
      await press(tester, 'D');
      expectFocus('grid.0');
      final row = tester.getRect(_card(0));
      expect(controller.offset, greaterThan(0));
      expect(row.bottom, moreOrLessEquals(540 - 27));
      final offset = controller.offset;
      // From the row below, row 1 has the same place.
      await press(tester, 'D');
      expectFocus('grid.6');
      await press(tester, 'U');
      expectFocus('grid.0');
      expect(controller.offset, moreOrLessEquals(offset));
      // And Up shows the page's top again.
      await press(tester, 'U');
      expectFocus('list');
      expect(controller.offset, lessThan(offset));
    },
  );

  // The page of a list of eight, which its second row scrolls by a little
  // (plan 3I).
  testWidgets(
    'on a TV, Up to row 1 brings the top of a short page back, though the row was whole in view',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        _page(count: 8, controller: controller, above: _header, autofocus: 0),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      expectFocus('grid.0');
      await press(tester, 'D');
      expectFocus('grid.6');
      final row = tester.getRect(_card(0));
      expect(controller.offset, greaterThan(0));
      expect(row.top, greaterThanOrEqualTo(27));
      expect(row.bottom, lessThanOrEqualTo(540 - 27));
      await press(tester, 'U');
      expectFocus('grid.0');
      expect(controller.offset, 0);
    },
  );

  testWidgets(
    'on a TV, row 1 is the first row by index: after a scroll far down the grid, Up row by row comes back to the top',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        _page(count: 120, controller: controller, above: _header, autofocus: 0),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      // Row r + 1 leads at 70 + 247 r dp; rows 2 on go to the keyline.
      double keyline(int r) => 70 + 247.0 * r - 48;
      for (var r = 1; r <= 9; r++) {
        await press(tester, 'D');
        expectFocus('grid.${6 * r}');
        expect(
          controller.offset,
          moreOrLessEquals(keyline(r)),
          reason: 'Down to row ${r + 1}',
        );
      }
      // Row 10 at the keyline: the first card the grid still holds is row
      // 8's, which a rule by the first card built would take for row 1.
      expect(_mounted(tester).first, 42);
      for (var r = 8; r >= 0; r--) {
        await press(tester, 'U');
        expectFocus('grid.${6 * r}');
        expect(
          controller.offset,
          r == 0 ? 0 : moreOrLessEquals(keyline(r)),
          reason: 'Up to row ${r + 1}',
        );
      }
    },
  );

  testWidgets(
    'on a TV the cards of row 1 alone declare a place near the page start, and off a TV no card gains an element',
    (tester) async {
      for (final preset in [
        FormFactorPreset.tv,
        FormFactorPreset.desktop,
        FormFactorPreset.phonePortrait,
      ]) {
        await pumpKit(tester, _page(count: 12), preset: preset);
        final columns = NfPosterGrid.layoutOf(
          _context(tester),
          preset.logicalSize.width,
        ).columns;
        final tv = preset == FormFactorPreset.tv;
        // Each card of the first two rows, and the policy declared over it.
        expect(
          [
            for (var i = 0; i < 2 * columns && i < 12; i++)
              [
                for (final declared in tester.widgetList<BandReveal>(
                  find.ancestor(
                    of: _card(i),
                    matching: find.byType(BandReveal),
                  ),
                ))
                  declared.policy,
              ],
          ],
          [
            for (var i = 0; i < 2 * columns && i < 12; i++)
              tv && i < columns
                  ? const [RevealPolicy.nearPageStart(27, stays: false)]
                  : const <RevealPolicy>[],
          ],
          reason: preset.name,
        );
      }
    },
  );

  // Fix round 2 (Ruling 3C-51): the grid's policies act only in the scroll
  // view that holds it, so a pager round a tab's page is never moved by them.

  for (final contentGroup in [true, false]) {
    testWidgets(
      'on a TV, a grid on page 2 of a pager${contentGroup ? ' in a content group' : ', with no group between them,'} leaves the pager on page 2: Down to row 2, then Up to row 1',
      (tester) async {
        final pager = PageController(initialPage: 1);
        final page = ScrollController();
        addTearDown(pager.dispose);
        addTearDown(page.dispose);
        await pumpKit(
          tester,
          _pager(pager, page, contentGroup: contentGroup),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        expectFocus('grid.0');
        expect([pager.offset, page.offset], [960, 0], reason: 'at rest');
        // The page puts row 2 on its keyline, 70 + 247 − 48, and back at
        // row 1 goes to its top; the pager stays on page 2 throughout.
        await press(tester, 'D');
        expectFocus('grid.6');
        expect(
          [pager.offset, page.offset],
          [960, moreOrLessEquals(70 + 247.0 - 48)],
          reason: 'row 2',
        );
        await press(tester, 'U');
        expectFocus('grid.0');
        expect([pager.offset, page.offset], [960, 0], reason: 'row 1');
        // And the focused card is on the screen.
        final card = tester.getRect(_card(0));
        expect(
          card.left >= 0 &&
              card.top >= 0 &&
              card.right <= 960 &&
              card.bottom <= 540,
          isTrue,
          reason: '$card',
        );
      },
    );
  }

  testWidgets(
    'a resize that keeps the grid widget lays it out again: at 1,000 dp the 7 columns become 5, and the cards are built at the new width',
    (tester) async {
      final widths = <double>[];
      // One grid widget, so its own build never runs again: only its layout
      // builder sees the new width (the review's probe L).
      final grid = NfPosterGrid(
        id: 'grid',
        itemCount: 30,
        itemBuilder: _cards(widths: widths),
      );
      late StateSetter resize;
      var width = 1440.0;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            resize = setState;
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: width,
                child: CustomScrollView(slivers: [grid]),
              ),
            );
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [_firstRow(tester).length, widths.last],
        [7, moreOrLessEquals(1248 / 7)],
      );
      resize(() => width = 1000);
      await tester.pump();
      // A large window: (904 + 16) ÷ 176 is 5.2, so 5 columns of
      // (904 − 64) ÷ 5.
      expect(
        [
          tester.takeException(),
          _firstRow(tester).length,
          widths.last,
          tester.getSize(_card(0)).width,
        ],
        [null, 5, 168, 168],
      );
    },
  );

  testWidgets(
    'a text-scale change that keeps the grid widget lays its rows out again',
    (tester) async {
      // One grid widget, whose own build reads no text scale.
      final grid = NfPosterGrid(
        id: 'grid',
        itemCount: 12,
        itemBuilder: _cards(),
      );
      await pumpKit(tester, CustomScrollView(slivers: [grid]));
      expect(
        [tester.getRect(_card(0)).height, tester.getRect(_card(3)).top],
        [225, 241],
      );
      // At 200 % each caption line is twice as high: rows of 277 dp.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pump();
      expect(
        [
          tester.takeException(),
          tester.getRect(_card(0)).height,
          tester.getRect(_card(3)).top,
        ],
        [null, 277, 293],
      );
    },
  );

  testWidgets('a scroll builds the cells it brings in, and no cell again', (
    tester,
  ) async {
    final built = <int>[];
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKit(
      tester,
      _page(count: 60, built: built, controller: controller),
    );
    expect(built, [for (var i = 0; i < 15; i++) i]);
    // 10 dp: no row comes into what is laid out, so nothing is built.
    controller.jumpTo(10);
    await tester.pump();
    expect(built, [for (var i = 0; i < 15; i++) i]);
    // 120 dp: row 6 comes in, and its three cards alone are built.
    controller.jumpTo(120);
    await tester.pump();
    expect(built, [for (var i = 0; i < 18; i++) i]);
  });

  testWidgets('a sliver too narrow for its gutters builds no card', (
    tester,
  ) async {
    final built = <int>[];
    // 30 dp, less than a phone's two gutters of 20.
    await pumpKit(
      tester,
      Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(width: 30, child: _page(built: built)),
      ),
    );
    expect(
      [
        tester.takeException(),
        NfPosterGrid.layoutOf(_context(tester), 30).cellWidth,
        built,
      ],
      [null, 0, isEmpty],
    );
  });

  // d20 (Ruling 3B-31): a card the grid has let go of is brought back by a
  // jump of the page that holds it, and entry lands on it.

  testWidgets(
    "a stop above the grid, a pointer scroll that unmounts the grid's remembered card, then Down into the grid, brings its row back and lands on it",
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        _pinnedAbove(_page(count: 60, controller: controller, above: _header)),
        preset: FormFactorPreset.tv,
      );
      // Under the 70 dp header, rows of 231 dp, 16 apart: row 5 goes to the
      // 48 dp keyline, and focus walks it to card 28, in column 4.
      await press(tester, 'DDDDDRRR');
      expect(
        [focusedStopId(), controller.offset],
        ['grid.27', moreOrLessEquals(70 + 4 * 247.0 - 48)],
      );
      await _focusAbove(tester);
      // A pointer drags the page back to its top, which lets row 5 go.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect([controller.offset, _mounted(tester).contains(27)], [0, false]);
      final offsets = recordOffsets(controller.position);
      await press(tester, 'D');
      // Six cards a row put card 28 in row 5, and the grid jumps the page so
      // that row 5 is the first it lays out: the grid's start, under the
      // header, and 4 rows of 247 dp. Once that frame has built card 28,
      // focus lands on it, and its row goes to the keyline with a jump.
      expect(
        [focusedStopId(), offsets],
        [
          'grid.27',
          _near([70 + 4 * 247.0, 70 + 4 * 247.0 - 48]),
        ],
      );
    },
  );

  testWidgets('under Reduce Motion the scroll back jumps', (tester) async {
    controllersAtFullLength();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpKit(
      tester,
      _pinnedAbove(_page(count: 70, controller: controller)),
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    final layout = NfPosterGrid.layoutOf(_context(tester), 1440);
    final pitch = layout.rowExtent + 16;
    // Seven columns, ten rows: card 64 starts the last row.
    await press(tester, 'D' * 10);
    expectFocus('grid.63');
    await _focusAbove(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect([controller.offset, _mounted(tester).contains(63)], [0, false]);
    // The last row cannot be the first the page lays out: its top lies past
    // the page's end, which the jump stops at.
    final end = controller.position.maxScrollExtent;
    expect(9 * pitch, greaterThan(end));
    final offsets = recordOffsets(controller.position);
    await press(tester, 'D');
    // The page comes to its end in one jump, with nothing left running;
    // whole in view there, the row stays when card 64 takes focus.
    expect(
      [focusedStopId(), offsets, controller.position.activity],
      [
        'grid.63',
        _near([end]),
        isA<IdleScrollActivity>(),
      ],
    );
    expect(await movingBoxes(tester), isEmpty);
  });

  // Fix round 1 (Ruling 3B-38, M4): the jump comes from the layout the grid
  // was laid out with, not from its window (the review's probe K6).
  testWidgets(
    'a grid narrower than its window brings its row back by its own layout',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      // The grid has 560 dp of the TV's 960, beside a panel.
      await pumpKit(
        tester,
        Row(
          children: [
            const SizedBox(width: 400),
            Expanded(
              child: _pinnedAbove(
                _page(count: 90, controller: controller, above: _header),
              ),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      // Four columns of 104 dp, since six would be of 64 (plan 3S, Q6), so
      // rows of 191 dp, 16 apart, under the 70 dp header; a window-wide grid's
      // would be six columns and 231 dp.
      final layout = NfPosterGrid.layoutOf(_context(tester), 560);
      expect([layout.columns, layout.rowExtent], [4, 191]);
      await press(tester, '${'D' * 10}RRR');
      expectFocus('grid.39');
      await _focusAbove(tester);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 5000));
      await tester.pumpAndSettle();
      expect([controller.offset, _mounted(tester).contains(39)], [0, false]);
      final offsets = recordOffsets(controller.position);
      await press(tester, 'D');
      // Card 40's row, row 10, is the first the page lays out, 70 + 9 × 207
      // dp down; then it goes to the keyline.
      expect(
        [focusedStopId(), offsets],
        [
          'grid.39',
          _near([1933, 1885]),
        ],
      );
    },
  );

  // Fix round 1 (Ruling 3B-38, M2): a remembered card at or past the grid's
  // count brings nothing back, and entry falls back to the first card.
  testWidgets(
    "a card remembered past the grid's end brings nothing back: entry lands on card 1, with no scroll",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(60);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      await pumpKit(
        tester,
        _pinnedAbove(
          ValueListenableBuilder<int>(
            valueListenable: count,
            builder: (_, n, _) =>
                _page(count: n, controller: controller, above: _header),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DDDDDRRR');
      expectFocus('grid.27');
      await _focusAbove(tester);
      // Twenty cards are left, and a pointer drags the page to its top.
      count.value = 20;
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      final offsets = recordOffsets(controller.position);
      await press(tester, 'D');
      expect([focusedStopId(), offsets], ['grid.0', isEmpty]);
    },
  );

  // The 3B-3 re-review's K11 (N2; Ruling 3B-42): the bound at its edge. A grid
  // cut to 27 cards holds 0 to 26, so card 27 is past its end: `order >=
  // count` brings nothing back. Read as `>`, the page would jump and entry
  // land on a later row.
  testWidgets(
    "a card remembered just past the grid's end, card 27 of a grid cut to 27, brings nothing back: entry lands on card 1, with no scroll",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(60);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      await pumpKit(
        tester,
        _pinnedAbove(
          ValueListenableBuilder<int>(
            valueListenable: count,
            builder: (_, n, _) =>
                _page(count: n, controller: controller, above: _header),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'DDDDDRRR');
      expectFocus('grid.27');
      await _focusAbove(tester);
      count.value = 27;
      await tester.pump();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
      final offsets = recordOffsets(controller.position);
      await press(tester, 'D');
      expect([focusedStopId(), offsets], ['grid.0', isEmpty]);
    },
  );

  // Plan 3B, Task 3B-5: the grid page's pager reads the scroll extent after
  // each page lands. Flutter lays a lazy grid out again only when a card it
  // has built changes, or it has built up to its last cell, so a count that
  // grows past the cards built would leave the extent where it was.
  testWidgets(
    "a grid whose count changes lays out again: its scroll extent follows the count, past the cards it has built",
    (tester) async {
      final controller = ScrollController();
      final count = ValueNotifier<int>(36);
      addTearDown(controller.dispose);
      addTearDown(count.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder<int>(
          valueListenable: count,
          builder: (_, n, _) => _page(count: n, controller: controller),
        ),
        preset: FormFactorPreset.tv,
      );
      final layout = NfPosterGrid.layoutOf(_context(tester), 960);
      final gap = tvPx(32);
      // The page's extent past its 540 dp view, for n cards in rows of six.
      double past(int n) =>
          (n / 6).ceil() * (layout.rowExtent + gap) - gap - 540;
      final position = controller.position;
      expect(position.maxScrollExtent, moreOrLessEquals(past(36)));
      // Rows 1 to 4 are built, in the view and its cache; rows 5 and 6 not.
      expect(_mounted(tester).last, lessThan(30));
      for (final n in [42, 54, 60, 30]) {
        count.value = n;
        await tester.pump();
        expect(
          position.maxScrollExtent,
          moreOrLessEquals(past(n)),
          reason: '$n',
        );
      }
    },
  );

  // Plan 3E, Task 3E-2a (Ruling 3E-9; I2; the 3B-5 review's M6): a grid given
  // a generation keeps the cells it built while it stays the same and its
  // count only grows, as when a page lands; a new one, a count that shrinks
  // or a layout of another width builds them again. A grid given none builds
  // them again at each build, as before.
  testWidgets(
    'a grid given a generation keeps the cells it built while it stays the same and its count only grows; one given none builds them again',
    (tester) async {
      final built = <int>[];
      final widths = <double>[];
      late StateSetter rebuild;
      int? generation = 1;
      var count = 12;
      var width = 390.0;
      await pumpKit(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: width,
                child: _page(
                  count: count,
                  generation: generation,
                  built: built,
                  widths: widths,
                ),
              ),
            );
          },
        ),
      );
      // The cells the grid builds as it is built again after [change].
      Future<List<int>> again([void Function()? change]) async {
        built.clear();
        widths.clear();
        rebuild(change ?? () {});
        await tester.pump();
        return [...built]..sort();
      }

      // All twelve: four rows of three, in the view and its cache.
      expect(built, [for (var i = 0; i < 12; i++) i]);
      // The same generation and count: no cell is built again.
      expect(await again(), isEmpty);
      // The count grows, as a page lands: the cells it adds in what the
      // scroll view lays out are built, and no other.
      expect(await again(() => count = 30), [12, 13, 14]);
      final fifteen = [for (var i = 0; i < 15; i++) i];
      // A new generation builds every cell again.
      expect(await again(() => generation = 2), fifteen);
      // So does a count that shrinks, under the same generation.
      expect(await again(() => count = 24), fifteen);
      expect(await again(), isEmpty);
      // A layout of another width builds them again at its cell's width.
      final narrow = await again(() => width = 330);
      expect(narrow, containsAll(fifteen));
      expect(widths.toSet(), {
        NfPosterGrid.layoutOf(_context(tester), 330).cellWidth,
      });
      // With none, every build builds every cell again.
      expect(await again(() => generation = null), narrow);
      expect(await again(), narrow);
      expect(tester.takeException(), isNull);
    },
  );

  // Plan 3B, Ruling 3B-44: Down from the last row leaves the grid for what
  // lies below. A lazy grid's next row has to be built for a press to reach
  // it, and at Android's cadence, a layout between key events, it is.
  testWidgets(
    "a hold of Down at Android's cadence visits every row of a lazy grid, then leaves it for the stop after it",
    (tester) async {
      await pumpKit(
        tester,
        CustomScrollView(
          slivers: [
            NfPosterGrid(
              id: 'grid',
              itemCount: 60,
              itemBuilder: _cards(autofocus: 0),
            ),
            const SliverToBoxAdapter(
              child: TestStop('after', size: Size(200, 40)),
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      expectFocus('grid.0');
      // Ten rows of six, so the cards below card 1 are grid.6 to grid.54.
      expect(_mounted(tester).last, lessThan(59), reason: 'a lazy grid');
      final seen = <String?>[];
      // The first repeat 400 ms after the key goes down, then one each 50 ms,
      // each event followed by a frame.
      await hold(
        tester,
        'D',
        repeats: 12,
        initialDelay: const Duration(milliseconds: 400),
        wait: (time) async {
          await tester.pump();
          seen.add(focusedStopId());
          await tester.pump(time);
        },
      );
      expect(seen, [
        for (var row = 1; row < 10; row++) 'grid.${row * 6}',
        for (var i = 0; i < 4; i++) 'after',
      ]);
    },
  );

  test('a grid draws one caption line or two', () {
    for (final lines in [0, 3]) {
      expect(
        () => NfPosterGrid(
          id: 'grid',
          itemCount: 1,
          itemBuilder: (context, index, width) => const SizedBox(),
          captionLines: lines,
        ),
        throwsAssertionError,
        reason: '$lines',
      );
    }
  });
}

/// The golden's specimen (Ruling 3C-21): a grid of [cells] posters that ends
/// on a short row, in a scroll view of its own as high as its rows.
///
/// Every preset's grid fits its window, its top in the picture: eight posters
/// on a phone (3 + 3 + 2, 653 dp of 844) and on a landscape tablet (5 + 3,
/// 752.4 dp of 834), as M15 has it, and eleven on a desktop (7 + 4, 642.9 dp
/// of 900) and on a TV (6 + 5, 478 dp of 540).
class _GridSpecimen extends StatelessWidget {
  const _GridSpecimen({required this.cells});

  /// How many posters there are.
  final int cells;

  static const List<String> _titles = [
    'Low Orbit',
    'Glass Harbor',
    'Kettle & Crow',
    'Iron Choir',
    'Tidewater',
    'Midnight Ferry',
    'Hollow Peak',
    'Neon Ronin',
  ];

  static const List<Color> _arts = [
    Color(0xFF335577),
    Color(0xFF5B3A29),
    Color(0xFF2E4A3B),
    Color(0xFF4A2E4F),
    Color(0xFF2B3F5C),
    Color(0xFF5C4B2B),
  ];

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      shrinkWrap: true,
      slivers: [
        NfPosterGrid(
          id: 'specimen',
          itemCount: cells,
          itemBuilder: (context, i, width) => NfPosterCard(
            width: width,
            artwork: ColoredBox(color: _arts[i % _arts.length]),
            title: _titles[i % _titles.length],
            subtitle: i.isEven ? 'Movie · 2026' : 'Series · Stremio',
            stopId: 'specimen.$i',
            order: i,
            onTap: _none,
          ),
        ),
      ],
    );
  }
}

void _none() {}
