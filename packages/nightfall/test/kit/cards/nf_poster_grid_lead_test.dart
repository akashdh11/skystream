import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The owner's feedback of 27 December: a grid whose cells are about as large as a
// row's posters, and whose first card may lie over three columns.

const Widget _art = ColoredBox(color: Color(0xFF223344));

Finder _cell(int i) => findStop('grid.$i');

Future<ScrollController> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  Size size = const Size(1280, 720),
  TextDirection textDirection = TextDirection.ltr,
  int count = 60,
  bool lead = true,
  double? leastCell = 176,
  double above = 40,
}) async {
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  addTearDown(tester.view.reset);
  await pumpKit(
    tester,
    preset: preset,
    direction: textDirection,
    CustomScrollView(
      controller: scroll,
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: above)),
        NfPosterGrid(
          id: 'grid',
          itemCount: count,
          generation: 0,
          leastCell: leastCell,
          lead: !lead
              ? null
              : (context, width, height) => Align(
                  alignment: AlignmentDirectional.topStart,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: NfInteractive(
                      kind: NfInteractionKind.artwork,
                      stopId: 'grid.0',
                      order: 0,
                      onTap: () {},
                      builder: (_, _) => const SizedBox.expand(child: _art),
                    ),
                  ),
                ),
          itemBuilder: (context, i, width) => NfPosterCard(
            width: width,
            artwork: _art,
            title: 'Card $i',
            stopId: 'grid.$i',
            order: i,
            onTap: () {},
          ),
        ),
      ],
    ),
  );
  await _resize(tester, size);
  return scroll;
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pump();
  expect(tester.takeException(), isNull, reason: '$size');
}

Future<void> _focus(WidgetTester tester, String stop) async {
  final grid = tester.element(find.byType(CustomScrollView));
  FocusEngine.of(grid).focusStop(FocusMemory.routeKeyOf(grid), stop);
  await tester.pumpAndSettle();
  expect(focusedStopId(), stop);
}

void main() {
  testWidgets(
    'has as many columns as fit with no cell under the least, and four at '
    'the least',
    (tester) async {
      for (final (width, columns) in const [
        (400.0, 4),
        (760.0, 4),
        (1280.0, 6),
        (1728.0, 8),
        (1920.0, 9),
        (3440.0, 17),
      ]) {
        for (final lead in [false, true]) {
          await _pump(tester, size: Size(width, 720), lead: lead);
          final cell = tester.getSize(_cell(1)).width;
          final row = tester.getTopLeft(_cell(1)).dy;
          final onRow = [
            for (var i = 0; i < 20; i++)
              if (_cell(i).evaluate().isNotEmpty &&
                  tester.getTopLeft(_cell(i)).dy == row)
                i,
          ];
          final why = '$width, $lead';
          expect(onRow, hasLength(lead ? columns - 2 : columns), reason: why);
          if (width >= 1280) {
            expect(cell, inInclusiveRange(176, 2 * 176), reason: why);
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    },
  );

  testWidgets('a TV keeps its own columns', (tester) async {
    await _pump(
      tester,
      preset: FormFactorPreset.tv,
      size: const Size(960, 540),
      lead: false,
    );
    final top = tester.getTopLeft(_cell(0)).dy;
    expect(tester.getTopLeft(_cell(5)).dy, top);
    expect(tester.getTopLeft(_cell(6)).dy, greaterThan(top));
  });

  testWidgets('the first card lies over three columns with their gaps, and the others '
      'follow, in both directions', (tester) async {
    for (final direction in TextDirection.values) {
      await _pump(tester, textDirection: direction);
      final ltr = direction == TextDirection.ltr;
      final first = tester.getRect(_cell(0));
      final second = tester.getRect(_cell(1));
      const gap = 16.0;
      expect(first.width, closeTo(3 * second.width + 2 * gap, .01));
      expect(first.height, closeTo(1.5 * second.width, .01));
      expect(first.top, second.top);
      expect(
        ltr ? second.left - first.right : first.left - second.right,
        closeTo(gap, .01),
      );
      // Six columns: three cards beside it, and the fifth starts the next row.
      final below = tester.getRect(_cell(4));
      expect(ltr ? below.left : below.right, ltr ? first.left : first.right);
      expect(below.top, greaterThan(first.bottom));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a grid ends under its last card, whatever its number', (
    tester,
  ) async {
    for (final (count, rows) in const [
      (1, 1),
      (4, 1),
      (5, 2),
      (10, 2),
      (11, 3),
    ]) {
      await _pump(tester, count: count);
      final grid = tester.renderObject<RenderSliver>(
        find.descendant(
          of: find.byType(NfPosterGrid),
          matching: find.byType(SliverLayoutBuilder),
        ),
      );
      final layout = NfPosterGrid.layoutOf(
        tester.element(find.byType(CustomScrollView)),
        1280,
        leastCell: 176,
      );
      expect(
        grid.geometry!.scrollExtent,
        closeTo(rows * (layout.rowExtent + 16) - 16, .01),
        reason: '$count',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the arrows go by where the cards lie', (tester) async {
    await _pump(tester);
    await _focus(tester, 'grid.0');
    await press(tester, 'R');
    expectFocus('grid.1');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    // Column four: the seventh card, as the first takes three places.
    expectFocus('grid.7');
    await press(tester, 'L');
    await press(tester, 'L');
    await tester.pumpAndSettle();
    expectFocus('grid.5');
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expectFocus('grid.0');
  });

  testWidgets(
    'a window of another shape keeps the first whole card in its place',
    (tester) async {
      final scroll = await _pump(tester, count: 400);
      scroll.jumpTo(3000);
      await tester.pump();
      (int, double) firstWhole() {
        final tops = [
          for (final element in find.byType(NfPosterCard).evaluate())
            if (element.widget case NfPosterCard(:final order?))
              (order, tester.getRect(find.byWidget(element.widget)).top),
        ]..sort((a, b) => a.$1 - b.$1);
        return tops.firstWhere((card) => card.$2 >= -.001);
      }

      final (card, top) = firstWhole();
      for (final size in const [
        Size(1728, 1000),
        Size(3440, 1440),
        Size(760, 900),
        Size(1280, 720),
      ]) {
        await _resize(tester, size);
        expect(
          tester.getTopLeft(_cell(card)).dy,
          moreOrLessEquals(top, epsilon: .01),
          reason: '$size',
        );
      }
      expect(scroll.offset, moreOrLessEquals(3000, epsilon: .01));
    },
  );

  testWidgets('a card that the grid has let go of is brought back to its row', (
    tester,
  ) async {
    final scroll = await _pump(tester, count: 400);
    await _focus(tester, 'grid.2');
    for (var i = 0; i < 12; i++) {
      await press(tester, 'D');
      await tester.pumpAndSettle();
    }
    final stop = focusedStopId();
    final far = scroll.offset;
    expect(far, greaterThan(2000));
    FocusManager.instance.primaryFocus!.unfocus();
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    final grid = tester.element(find.byType(CustomScrollView));
    FocusEngine.of(grid).requestEntry('grid');
    await tester.pumpAndSettle();
    expect(focusedStopId(), stop);
    expect(
      tester
          .getRect(findStop(stop!))
          .overlaps(const Offset(0, 0) & const Size(1280, 720)),
      isTrue,
    );
  });

  test('a landscape grid has no wide first card and no least cell', () {
    Widget card(BuildContext context, int i, double width) => const SizedBox();
    expect(
      () => NfPosterGrid(
        id: 'grid',
        itemCount: 1,
        landscape: true,
        leastCell: 176,
        itemBuilder: card,
      ),
      throwsAssertionError,
    );
    expect(
      () => NfPosterGrid(
        id: 'grid',
        itemCount: 1,
        landscape: true,
        lead: (context, width, height) => const SizedBox(),
        itemBuilder: card,
      ),
      throwsAssertionError,
    );
  });
}
