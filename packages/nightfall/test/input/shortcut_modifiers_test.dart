import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/input/shortcut_modifiers.dart';

void main() {
  // 1D Ruling 12: one definition of "a modifier makes it a shortcut", for the
  // keys that show focus (InputModalityScope) and the keys that activate
  // (OptionsKeyHandler).
  testWidgets('Ctrl, Alt and Meta, on either side, make a shortcut', (
    tester,
  ) async {
    expect(shortcutModifierHeld(), isFalse);
    for (final key in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.altRight,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
    ]) {
      await tester.sendKeyDownEvent(key);
      expect(shortcutModifierHeld(), isTrue, reason: '${key.debugName} down');
      await tester.sendKeyUpEvent(key);
      expect(shortcutModifierHeld(), isFalse, reason: '${key.debugName} up');
    }
  });

  testWidgets('Shift, and any other key, do not', (tester) async {
    for (final key in [
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.keyA,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.f10,
    ]) {
      await tester.sendKeyDownEvent(key);
      expect(shortcutModifierHeld(), isFalse, reason: '${key.debugName} down');
      await tester.sendKeyUpEvent(key);
    }
  });

  testWidgets('one of them is enough, with Shift beside it or not', (
    tester,
  ) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    expect(shortcutModifierHeld(), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(shortcutModifierHeld(), isFalse, reason: 'Shift alone is left');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  });
}
