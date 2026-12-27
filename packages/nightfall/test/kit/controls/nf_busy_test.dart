// Plan 5A, task 5A-10: the busy look of a disc, and of the buttons that a media
// row and a toolbar make of their actions. `NfButton`'s own is in
// nf_button_test.dart.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/focus/focus_engine.dart' show FocusEngine;
import 'package:nightfall/src/focus/focus_memory.dart' show FocusMemory;
import 'package:nightfall/src/kit/cards/nf_media_row.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/feedback/nf_spinner.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/nav/nf_toolbar.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

/// A disc, a row and a toolbar, each with a button that asks [onPressed] and is
/// [busy], and one beside it.
class _Busy extends StatelessWidget {
  const _Busy({this.busy = true, this.onPressed, this.only});

  final bool busy;
  final ValueChanged<String>? onPressed;

  /// The one part to draw, or null for all three.
  final String? only;

  @override
  Widget build(BuildContext context) {
    void press(String id) => onPressed?.call(id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (only == null || only == 'disc')
          NfIconButton(
            icon: NfIcons.trash,
            tooltip: 'Delete',
            style: NfIconButtonStyle.tonal,
            danger: true,
            busy: busy,
            stopId: 'disc',
            onPressed: () => press('disc'),
          ),
        if (only == null || only == 'row')
          NfMediaRow.compact(
            title: 'S1 E1: Arrival',
            stopId: 'row',
            onTap: () => press('row'),
            onOptions: (_) => press('row.more'),
            actions: [
              NfMediaRowAction(
                id: 'delete',
                order: 1,
                icon: NfIcons.trash,
                label: 'Delete',
                danger: true,
                busy: busy,
                onPressed: () => press('row.delete'),
              ),
              NfMediaRowAction.more(order: 2, label: 'More', busy: busy),
            ],
          ),
        if (only == null || only == 'bar')
          NfToolbar(
            id: 'bar',
            icon: NfIcons.library,
            title: 'Queue',
            actions: [
              NfToolbarAction(
                id: 'delete',
                icon: NfIcons.trash,
                label: 'Delete selected',
                danger: true,
                busy: busy,
                onPressed: () => press('bar.delete'),
              ),
            ],
          ),
      ],
    );
  }
}

void main() {
  const stops = ['disc', 'row.delete', 'row.more', 'bar.delete'];

  testWidgets('a busy disc, action and ⋯ have a spinner for a glyph, take no '
      'press, and keep their place and their size', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final pressed = <String>[];
      Future<List<Rect>> pump({required bool busy}) async {
        await pumpKit(
          tester,
          SizedBox(
            width: 380,
            child: _Busy(busy: busy, onPressed: pressed.add),
          ),
          preset: preset,
        );
        return [for (final stop in stops) tester.getRect(findStop(stop))];
      }

      final still = await pump(busy: false);
      expect(find.byType(NfSpinner), findsNothing);
      final busy = await pump(busy: true);
      expect(busy, still, reason: preset.name);
      expect(find.byType(NfSpinner), findsNWidgets(stops.length));
      for (final stop in stops) {
        await tester.tap(findStop(stop), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(pressed, isEmpty, reason: preset.name);
    }
  });

  testWidgets('a button that becomes busy keeps focus, and OK does nothing', (
    tester,
  ) async {
    for (final stop in stops) {
      final pressed = <String>[];
      final busy = ValueNotifier(false);
      addTearDown(busy.dispose);
      await pumpKit(
        tester,
        SizedBox(
          width: 380,
          child: ValueListenableBuilder(
            valueListenable: busy,
            builder: (_, busy, _) => _Busy(busy: busy, onPressed: pressed.add),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final context = tester.element(find.byType(_Busy));
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);
      await tester.pumpAndSettle();
      expectFocus(stop);
      await press(tester, 'O');
      expect(pressed, [stop]);
      busy.value = true;
      await tester.pump();
      expectFocus(stop);
      await press(tester, 'O');
      expect(pressed, [stop], reason: 'busy');
      expectFocus(stop);
      await tester.pumpWidget(const SizedBox());
    }
  });

  kitGolden('nf_icon_button_busy', () => const _Busy(only: 'disc'));
  kitGolden('nf_media_row_busy', () => const _Busy(only: 'row'));
  kitGolden('nf_toolbar_busy', () => const _Busy(only: 'bar'));
}
