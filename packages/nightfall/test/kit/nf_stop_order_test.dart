import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';

/// Every component that registers a stop takes the stop's place in its group,
/// `order`, so a row of them that a list builds lazily keeps its arrow order
/// when it builds a stop again after a scroll back (1C Ruling 152).
void main() {
  // The final review's P2: a TV row of 30 chips that a list builds lazily.
  // Walked to the 25th and back, the chips built again as the row scrolls back
  // take their places by their order; without one they would go after the
  // chips still built, and Left would stop short.
  testWidgets(
    'a lazily built row of 30 chips walks back from g25 to g0 on a TV (P2)',
    (tester) async {
      await pumpKit(
        tester,
        Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(
            height: 80,
            child: FocusGroup(
              id: 'genres',
              kind: FocusGroupKind.chips,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: 30,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: NfChip(
                    label: 'Genre $i',
                    stopId: 'g$i',
                    order: i,
                    onSelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await press(tester, 'R');
      expect(focusedStopId(), 'g0');
      for (var i = 1; i <= 25; i++) {
        await press(tester, 'R');
        await tester.pump(const Duration(milliseconds: 300));
        expect(focusedStopId(), 'g$i');
      }
      // g0 has scrolled far out of the cache, and is built again on the way.
      expect(find.text('Genre 0'), findsNothing);
      for (var i = 24; i >= 0; i--) {
        await press(tester, 'L');
        await tester.pump(const Duration(milliseconds: 300));
        expect(focusedStopId(), 'g$i');
      }
      // And on again from there.
      await press(tester, 'R');
      expect(focusedStopId(), 'g1');
    },
  );

  testWidgets(
    'NfButton, NfIconButton, NfChip, NfTextField, NfFieldButton, NfMenuRow, NfRow, NfSlider and NfStepperRow give their stop the order they are given',
    (tester) async {
      final field = TextEditingController(text: 'lum');
      addTearDown(field.dispose);
      await pumpKit(
        tester,
        SingleChildScrollView(
          child: Column(
            children: [
              NfButton(
                label: 'Play',
                stopId: 'button',
                order: 3,
                onPressed: () {},
              ),
              NfIconButton(
                icon: NfIcons.more,
                tooltip: 'More',
                stopId: 'icon',
                order: 4,
                onPressed: () {},
              ),
              NfChip(
                label: 'All',
                stopId: 'chip',
                order: 5,
                onSelected: (_) {},
              ),
              NfTextField(
                controller: field,
                clearLabel: 'Clear',
                stopId: 'field',
                order: 6,
              ),
              NfMenuRow(
                label: 'Details',
                stopId: 'row',
                order: 7,
                onPressed: () {},
              ),
              NfFieldButton(
                hint: 'Search',
                stopId: 'search',
                order: 8,
                onPressed: () {},
              ),
              NfPickerTitle(
                title: 'Movies',
                stopId: 'title',
                order: 9,
                onPressed: () {},
              ),
              NfRow(
                title: 'Language',
                stopId: 'settings',
                order: 10,
                onTap: () {},
              ),
              NfRow.toggle(
                title: 'Full screen',
                value: true,
                stopId: 'toggle',
                order: 11,
                onChanged: (_) {},
              ),
              NfSlider(
                value: 1,
                min: 0,
                max: 2,
                label: 'Size',
                describe: (value) => '$value',
                stopId: 'slider',
                order: 12,
                onChanged: (_) {},
              ),
              NfStepperRow(
                title: 'Size',
                value: '1',
                increased: '2',
                decreased: '0',
                stopId: 'stepper',
                order: 13,
                onStep: (_, {required held}) {},
                onOpen: () {},
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      int? orderOf(String id) => tester
          .widget<FocusStop>(
            find.byWidgetPredicate((w) => w is FocusStop && w.id == id),
          )
          .order;
      expect(
        [
          for (final id in [
            'button',
            'icon',
            'chip',
            'field',
            'field.clear',
            'row',
            'search',
            'title',
            'settings',
            'toggle',
            'slider',
            'stepper',
          ])
            orderOf(id),
        ],
        // The clear disc takes its field's place, and comes after the field
        // in it, because it registers after it.
        [3, 4, 5, 6, 6, 7, 8, 9, 10, 11, 12, 13],
      );
    },
  );

  testWidgets(
    'a field\'s clear disc stays right after its field, with an order, as without one',
    (tester) async {
      final a = TextEditingController(text: 'a');
      final b = TextEditingController(text: 'b');
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await pumpKit(
        tester,
        FocusGroup(
          id: 'form',
          kind: FocusGroupKind.row,
          child: Row(
            children: [
              Expanded(
                child: NfTextField(
                  controller: a,
                  clearLabel: 'Clear',
                  stopId: 'a',
                  order: 0,
                ),
              ),
              Expanded(
                child: NfTextField(
                  controller: b,
                  clearLabel: 'Clear',
                  stopId: 'b',
                  order: 1,
                ),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      final walked = <String?>[];
      await press(tester, 'R');
      walked.add(focusedStopId());
      for (var i = 0; i < 3; i++) {
        await press(tester, 'R');
        walked.add(focusedStopId());
      }
      expect(walked, ['a', 'a.clear', 'b', 'b.clear']);
    },
  );
}
