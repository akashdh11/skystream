// Plan 3I (Task 3I-1b, decision 24): a rail whose art changes while it shows,
// as a row of posters turns out to be one of wide pictures. What a person looks
// at stays in the first frame of the new cards: the card with focus where it
// starts, else the first card in view, as far as the row's end allows.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/src/kit/cards/nf_card.dart';
import 'package:nightfall/src/kit/cards/nf_rail.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

/// A rail of twenty cards of [art], with a way to the rest: poster cards drawn
/// in that shape, or, [swapped], a card of another kind for each shape.
Widget _rail(NfRailArt art, {bool swapped = false}) => Align(
  alignment: AlignmentDirectional.topStart,
  child: NfRail(
    id: 'row',
    title: 'Row',
    itemCount: 20,
    art: art,
    captionLines: 1,
    generation: art.index,
    end: NfRailEnd(label: 'View all', onPressed: () {}),
    itemBuilder: (context, i) {
      const artwork = ColoredBox(color: Color(0xFF223344));
      return swapped && art == NfRailArt.wide
          ? NfWideCard(
              artwork: artwork,
              title: 'Card $i',
              stopId: 'row.$i',
              order: i,
              onTap: () {},
            )
          : NfPosterCard(
              wide: art == NfRailArt.wide,
              artwork: artwork,
              title: 'Card $i',
              stopId: 'row.$i',
              order: i,
              onTap: () {},
            );
    },
  ),
);

NfRailArt _other(NfRailArt art) =>
    art == NfRailArt.wide ? NfRailArt.poster : NfRailArt.wide;

void main() {
  late ValueNotifier<NfRailArt?> art;

  Future<void> pump(
    WidgetTester tester,
    NfRailArt from, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    bool swapped = false,
  }) async {
    art = ValueNotifier(from);
    addTearDown(art.dispose);
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpKit(
      tester,
      ValueListenableBuilder(
        valueListenable: art,
        builder: (_, art, _) => art == null
            ? const SizedBox.shrink()
            : _rail(art, swapped: swapped),
      ),
      preset: preset,
    );
    await tester.pumpAndSettle();
  }

  ScrollPosition row(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(NfRail),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  Finder card(int i) => find.byWidgetPredicate(
    (widget) => switch (widget) {
      NfPosterCard(:final title) ||
      NfWideCard(:final title) => title == 'Card $i',
      _ => false,
    },
    description: 'card $i',
    skipOffstage: false,
  );

  double startOf(WidgetTester tester, int i) => tester.getTopLeft(card(i)).dx;

  double pitch(WidgetTester tester, int i) =>
      startOf(tester, i + 1) - startOf(tester, i);

  testWidgets('the first card in view stays the first, cut as much', (
    tester,
  ) async {
    for (final from in [NfRailArt.poster, NfRailArt.wide]) {
      await pump(tester, from);
      row(tester).jumpTo(3 * pitch(tester, 0));
      await tester.pumpAndSettle();
      final first = startOf(tester, 3);

      art.value = _other(from);
      await tester.pump();
      expect(startOf(tester, 3), moreOrLessEquals(first), reason: '$from');
      await tester.pumpAndSettle();
      expect(startOf(tester, 3), moreOrLessEquals(first), reason: '$from');

      // Half a card of it shows, before and after.
      row(tester).jumpTo(3.5 * pitch(tester, 3));
      await tester.pumpAndSettle();
      art.value = from;
      await tester.pump();
      expect(
        row(tester).pixels / pitch(tester, 3),
        moreOrLessEquals(3.5),
        reason: '$from',
      );
    }
  });

  testWidgets('a row at its start stays there, and one at its end never goes '
      'past the new one', (tester) async {
    for (final from in [NfRailArt.poster, NfRailArt.wide]) {
      await pump(tester, from);
      art.value = _other(from);
      await tester.pump();
      expect(row(tester).pixels, 0);

      row(tester).jumpTo(row(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      art.value = from;
      await tester.pump();
      final landed = row(tester).pixels;
      expect(landed, lessThanOrEqualTo(row(tester).maxScrollExtent));
      expect(landed, greaterThan(0));
      await tester.pumpAndSettle();
      expect(row(tester).pixels, landed, reason: 'it does not spring back');
    }
  });

  testWidgets('a poster card drawn wide is as big as a wide card', (
    tester,
  ) async {
    const artwork = ColoredBox(color: Color(0xFF223344));
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final width in [null, 180.0]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpKit(
          tester,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfPosterCard(
                artwork: artwork,
                title: 'One',
                width: width,
                wide: true,
              ),
              NfWideCard(artwork: artwork, title: 'Two', width: width),
            ],
          ),
          preset: preset,
        );
        final size = tester.getSize(find.byType(NfPosterCard));
        expect(size, tester.getSize(find.byType(NfWideCard)));
        expect(size.width, width ?? isNot(180));
      }
    }
  });

  testWidgets('the card with focus stays where it starts, and keeps focus', (
    tester,
  ) async {
    for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
      for (final (from, swapped) in [
        (NfRailArt.poster, false),
        (NfRailArt.wide, false),
        (NfRailArt.poster, true),
        (NfRailArt.wide, true),
      ]) {
        final why = '${preset.name}, $from${swapped ? ', swapped' : ''}';
        await pump(tester, from, preset: preset, swapped: swapped);
        await press(tester, 'D');
        for (var i = 0; i < 25 && focusedStopId() != 'row.9'; i++) {
          await press(tester, focusedStopId() == 'row.viewAll' ? 'D' : 'R');
        }
        await tester.pumpAndSettle();
        expectFocus('row.9');
        final start = startOf(tester, 9);
        final node = FocusManager.instance.primaryFocus;

        art.value = _other(from);
        await tester.pump();
        expect(card(9), findsOneWidget, reason: '$why: built');
        expectFocus('row.9');
        // Poster cards that turn wide never lose it, so nothing else had it.
        expect(
          identical(FocusManager.instance.primaryFocus, node),
          !swapped,
          reason: why,
        );
        await tester.pumpAndSettle();
        expectFocus('row.9');
        final rect = tester.getRect(card(9));
        expect(rect.left, greaterThanOrEqualTo(0), reason: why);
        expect(
          rect.right,
          lessThanOrEqualTo(preset.logicalSize.width),
          reason: why,
        );
        expect(start, greaterThanOrEqualTo(0), reason: why);
        await press(tester, 'R');
        expectFocus('row.10');
      }
    }
  });

  testWidgets('a row changes in the frame that what had focus above it goes', (
    tester,
  ) async {
    final above = ValueNotifier(true);
    addTearDown(above.dispose);
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpKit(
      tester,
      ValueListenableBuilder(
        valueListenable: above,
        builder: (_, shown, _) => Column(
          children: [
            if (shown)
              const Focus(autofocus: true, child: SizedBox(height: 20)),
            _rail(shown ? NfRailArt.poster : NfRailArt.wide),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    row(tester).jumpTo(3 * pitch(tester, 0));
    await tester.pumpAndSettle();
    final first = startOf(tester, 3);

    above.value = false;
    await tester.pumpAndSettle();
    expect(startOf(tester, 3), moreOrLessEquals(first));
  });

  testWidgets('a row that is built again comes back where the change left it', (
    tester,
  ) async {
    await pump(tester, NfRailArt.poster);
    row(tester).jumpTo(3 * pitch(tester, 0));
    await tester.pumpAndSettle();
    art.value = NfRailArt.wide;
    await tester.pumpAndSettle();
    final left = row(tester).pixels;
    expect(left, greaterThan(3 * 122), reason: 'moved with the wider cards');

    art.value = null;
    await tester.pump();
    art.value = NfRailArt.wide;
    await tester.pump();
    expect(row(tester).pixels, moreOrLessEquals(left));
  });
}
