import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/three_fields.dart';

const String _clear = 'Clear';

/// The field with the clear disc between two plain ones: the stops `a`, `b` and
/// `c`. It tells each change to [told].
Widget _page(TextEditingController text, List<String> told) => Center(
  child: SizedBox(
    width: 320,
    child: threeFields(
      NfTextField(
        controller: text,
        onChanged: told.add,
        clearLabel: _clear,
        stopId: 'b',
      ),
    ),
  ),
);

final Finder _disc = find.byMaterialTooltip(_clear);

/// Where the clear disc leaves the person: in the field, wherever focus was.
void main() {
  (TextEditingController, List<String>) field() {
    final text = TextEditingController(text: 'example');
    addTearDown(text.dispose);
    return (text, []);
  }

  testWidgets('a finger on it, with focus nowhere or in another field, empties '
      'the field and brings the keyboard up in it', (tester) async {
    final (text, told) = field();
    await pumpKit(tester, _page(text, told));
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(_disc);
    await tester.pumpAndSettle();
    expect(text.text, isEmpty);
    expect(told, ['']);
    expectFocus('b');
    expect(tester.testTextInput.isVisible, isTrue);

    text.text = 'example';
    await tester.tap(find.byType(EditableText).first);
    await tester.pumpAndSettle();
    expectFocus('a');
    await tester.tap(_disc);
    await tester.pumpAndSettle();
    expectFocus('b');
    expect(text.text, isEmpty);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a finger on it brings a keyboard back that was put away while '
      'the field kept focus', (tester) async {
    final (text, told) = field();
    await pumpKit(tester, _page(text, told));
    await tester.tap(find.byType(EditableText).at(1));
    await tester.pumpAndSettle();
    expectFocus('b');
    tester.testTextInput.hide();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(_disc);
    await tester.pumpAndSettle();
    expectFocus('b');
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('by keys, focus goes from it to the field', (tester) async {
    final (text, told) = field();
    await pumpKit(tester, _page(text, told), preset: FormFactorPreset.desktop);
    await tester.tap(find.byType(EditableText).at(1));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expectFocus('b.clear');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(text.text, isEmpty);
    expectFocus('b');
  });

  testWidgets('the arrows go from the end of the text to it, and back', (
    tester,
  ) async {
    final (text, told) = field();
    await pumpKit(tester, _page(text, told), preset: FormFactorPreset.desktop);
    await tester.tap(find.byType(EditableText).at(1));
    text.selection = const TextSelection.collapsed(offset: 6);
    await tester.pump();
    await press(tester, 'R');
    expectFocus('b');
    await press(tester, 'R');
    expectFocus('b.clear');
    await press(tester, 'L');
    expectFocus('b');
  });

  testWidgets("on a TV, focus goes from it to the field, and the TV's own "
      'keyboard is not asked for', (tester) async {
    final (text, told) = field();
    await pumpKit(tester, _page(text, told), preset: FormFactorPreset.tv);
    stopNode('b.clear')!.requestFocus();
    await tester.pumpAndSettle();
    expectFocus('b.clear');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(text.text, isEmpty);
    expect(told, ['']);
    expectFocus('b');
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
