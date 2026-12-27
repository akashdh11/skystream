// The screen of sources_dpad_hold_test (integration_test/perf/support/
// sources_screen.dart; plan 4A) on the host, in both looks: what a device run
// would show only by failing there. The held key ends on the last link, what
// arrives leaves the focus on the first, and nothing asks for a frame at rest.

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show expectFocus, hold;
import 'package:skystream/common/sources/source_card.dart' show SourceCard;
import 'package:skystream/common/sources/source_list.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/sources/source_rows_view.dart'
    show SourceRowTile;

import '../../integration_test/perf/support/sources_screen.dart';

void main() {
  /// Shows [sections] in [look] as the suite does, on a TV's screen.
  Future<
    ({ValueNotifier<List<SourceSection>> sections, ValueNotifier<bool> playing})
  >
  show(
    WidgetTester tester,
    SourceLook look,
    List<SourceSection> sections,
  ) async {
    tester.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final shown = ValueNotifier(sections);
    final playing = ValueNotifier(false);
    addTearDown(shown.dispose);
    addTearDown(playing.dispose);
    await tester.pumpWidget(
      SourcesPerfScreen(sections: shown, playing: playing, look: look),
    );
    await tester.pumpAndSettle();
    return (sections: shown, playing: playing);
  }

  for (final (look, drawn, width, all, stage) in [
    (
      SourceLook.cards,
      SourceCard,
      360.0,
      perfSourceSections(60),
      perfSourceSections,
    ),
    (
      SourceLook.rows,
      SourceRowTile,
      460.0,
      perfSourceRows(checked: 60),
      (int count) => perfSourceRows(checked: count),
    ),
  ]) {
    testWidgets('Down held walks the 60 ${look.name}, one a repeat, and then '
        'they are at rest', (tester) async {
      await show(tester, look, all);
      expect(find.byType(drawn), findsWidgets);
      expect(tester.getSize(find.byType(SourceList)).width, width);
      expectFocus('$perfSourcesId.0');
      await hold(tester, 'D', repeats: 58);
      await tester.pumpAndSettle();
      expectFocus('$perfSourcesId.59');
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('what arrives among the ${look.name} leaves the focus on the '
        'first link', (tester) async {
      final (:sections, :playing) = await show(tester, look, stage(0));
      playing.value = true;
      // Time alone, with no frame: the picture asks for one itself.
      await tester.binding.delayed(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isTrue, reason: 'it plays');
      for (var count = 10; count <= 60; count += 10) {
        sections.value = stage(count);
        await tester.pump(const Duration(milliseconds: 500));
      }
      playing.value = false;
      await tester.pumpAndSettle();
      expectFocus('$perfSourcesId.0');
      expect(find.byType(drawn), findsWidgets);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }
}
