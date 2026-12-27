import 'package:flutter/services.dart' show HardwareKeyboard;

/// Whether Ctrl, Alt or Meta is held: the modifiers that make a key pressed
/// with them a shortcut of the app or the system, and not someone steering by
/// focus or activating what has it.
///
/// One definition for everything in this package that asks.
/// `InputModalityScope` asks it of the keys that show focus, and
/// `OptionsKeyHandler` of the keys that activate, so that Ctrl+Enter is a
/// shortcut to both.
///
/// Shift is not one of them. It changes what a key means, as in Shift+Tab and
/// Shift+F10, without making it a command of its own.
///
/// Not exported from the package.
bool shortcutModifierHeld() {
  final keyboard = HardwareKeyboard.instance;
  return keyboard.isControlPressed ||
      keyboard.isAltPressed ||
      keyboard.isMetaPressed;
}
