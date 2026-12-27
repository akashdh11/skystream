import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_test/sky_test.dart';

/// A tooltip kept out of semantics, as a Nightfall control's is, and one in
/// them, as Material's own widgets have it.
Widget _tooltips({bool offstage = false}) => MaterialApp(
  home: Scaffold(
    body: Offstage(
      offstage: offstage,
      child: const Column(
        children: [
          Tooltip(
            message: 'Kept',
            excludeFromSemantics: true,
            child: Text('a'),
          ),
          Tooltip(
            richMessage: TextSpan(text: 'Rich'),
            excludeFromSemantics: true,
            child: Text('b'),
          ),
          Tooltip(message: 'Said', child: Text('c')),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets("a tooltip kept out of semantics is found by its message, which "
      "flutter_test's own finder misses", (tester) async {
    await tester.pumpWidget(_tooltips());
    final kept = find.byMaterialTooltip('Kept');
    expect(kept, findsOneWidget);
    expect(tester.widget<Tooltip>(kept).message, 'Kept');
    expect(find.byMaterialTooltip('Rich'), findsOneWidget);
    expect(find.byTooltip('Kept'), findsNothing);
  });

  testWidgets('a tooltip in semantics is found once, where flutter_test finds '
      'it', (tester) async {
    await tester.pumpWidget(_tooltips());
    final said = find.byMaterialTooltip('Said');
    expect(said, findsOneWidget);
    expect(said.evaluate().single, find.byTooltip('Said').evaluate().single);
  });

  testWidgets('a pattern matches as byTooltip matches it, and another message '
      'finds nothing', (tester) async {
    await tester.pumpWidget(_tooltips());
    expect(find.byMaterialTooltip(RegExp('^(Kept|Said)\$')), findsNWidgets(2));
    expect(find.byMaterialTooltip(RegExp('Ric')), findsOneWidget);
    expect(find.byMaterialTooltip('Kep'), findsNothing);
    expect(find.byMaterialTooltip('Other'), findsNothing);
  });

  testWidgets('an offstage tooltip is skipped unless asked for', (
    tester,
  ) async {
    await tester.pumpWidget(_tooltips(offstage: true));
    expect(find.byMaterialTooltip('Kept'), findsNothing);
    expect(find.byMaterialTooltip('Kept', skipOffstage: false), findsOneWidget);
  });

  test('the finder says what it looks for', () {
    expect(
      find.byMaterialTooltip('Back').toString(),
      contains('tooltip "Back"'),
    );
  });
}
