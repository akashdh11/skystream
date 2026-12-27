import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';

import '../support/kit_harness.dart';

// Plan 7C, the walk with TalkBack: Android counts a card's place among the
// cards that are built, so a row that tells its count has every card past the
// first few say a wrong one.
void main() {
  testWidgets('a row of cards tells no count, wherever it is scrolled to', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(
      tester,
      SizedBox(
        height: 200,
        child: NfCellRow(
          id: 'row',
          itemCount: 20,
          cellWidth: 120,
          height: 200,
          gap: 12,
          itemBuilder: (context, index) => NfButton(
            label: 'film $index',
            stopId: 'film-$index',
            onPressed: () {},
          ),
        ),
      ),
    );
    final counted = find.semantics.byPredicate(
      (node) => (node.scrollChildCount ?? 0) > 1,
    );
    expect(counted, findsNothing);
    await tester.fling(find.byType(NfCellRow), const Offset(-900, 0), 3000);
    await tester.pumpAndSettle();
    expect(find.text('film 0'), findsNothing);
    expect(counted, findsNothing);
    handle.dispose();
  });
}
