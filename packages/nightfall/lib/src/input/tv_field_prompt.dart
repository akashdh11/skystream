import 'package:flutter/widgets.dart' show BuildContext, InheritedWidget;

/// What an empty text field on a TV says while it has the focus: that OK begins the
/// typing ("Press OK to type").
///
/// Such a field is read-only until then (`NfTextField`), so it has no caret, and
/// without a word it looks like an app that hangs. The kit has no texts of its own:
/// the app puts one of these above all its pages, with its own words. Where there is
/// none, a field shows what it shows on every other device.
class TvFieldPrompt extends InheritedWidget {
  const TvFieldPrompt({super.key, required this.text, required super.child});

  /// One short line, in the app's language.
  final String text;

  /// The words of the nearest prompt above [context], or null when there is none.
  /// [context] depends on it, so another language takes their place at once.
  static String? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvFieldPrompt>()?.text;

  @override
  bool updateShouldNotify(TvFieldPrompt oldWidget) => text != oldWidget.text;
}
