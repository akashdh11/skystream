import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';

import 'system_ime_entry.dart' show SystemImeEntry;

/// A way to ask the person for a line of text on a television.
///
/// A remote has no keyboard to type on, and the system's own covers much of the
/// screen and keeps the arrows for itself. So the text of a field on a TV is
/// asked for rather than typed in place: the field hands its text to an entry
/// and takes back what the entry returns. What the entry shows is its own
/// business, the system keyboard in a panel of its own or a grid of letters,
/// which is why this is an interface and not a widget.
///
/// A [TvTextEntryScope] gives the widgets below it an entry, and [of] finds it.
/// Where there is none, the entry is the system keyboard's, [SystemImeEntry].
abstract interface class TvTextEntry {
  /// Asks for a line of text, starting from [initial], and completes with the
  /// text the person confirms, or with null when they leave without confirming,
  /// with Back for one.
  ///
  /// [context] is where the entry opens from. [hint] says what the text is for
  /// and shows while it is empty, [title] names the question, and
  /// [submitLabel] is the label of the button that confirms. A null [hint],
  /// [title] or [submitLabel] leaves the wording to the entry.
  ///
  /// The other three say what kind of text it is, as the field that asks holds
  /// it, so that the entry treats it as typing in place would:
  /// - [obscure] is whether the text is hidden, as a password is. An entry never
  ///   shows such a text in clear, [initial] included (1D Ruling 60).
  /// - [keyboardType] is the kind of keyboard to ask for, or null for plain
  ///   text. An entry that has a keyboard takes the text of a web address, an
  ///   email address or a visible password as typed, with no corrections or
  ///   suggestions (1D Ruling 60; 1C Ruling 71).
  /// - [textInputAction] is the action the keyboard offers, or null for done. A
  ///   confirmed entry is the same as that action for the field that asked, and
  ///   the field acts on it as Flutter does in place: next and previous move
  ///   focus on, and then every action calls the field's `onSubmitted` (1D
  ///   Rulings 61 and 63).
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  });

  /// The entry of the nearest [TvTextEntryScope] above [context], or null when
  /// there is none. It makes [context] depend on the scope, so a new entry
  /// rebuilds it.
  static TvTextEntry? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TvTextEntryScope>()?.entry;

  /// The entry of the nearest [TvTextEntryScope] above [context], else the
  /// system keyboard's own, [SystemImeEntry]. It makes [context] depend on the
  /// scope as [maybeOf] does.
  ///
  /// A screen that needs a line of text on a TV asks through this, and so does
  /// `NfTextField` there: they get the entry that the app chose for its TVs, and
  /// a working one where it chose none. The system entry opens off a TV too, as
  /// a sheet or a dialog, for a screen that asks the same way on every device.
  static TvTextEntry of(BuildContext context) =>
      maybeOf(context) ?? const SystemImeEntry();
}

/// Hands [entry] to the widgets below it as their way to ask for text on a TV.
///
/// Put one above the screens that should use an entry other than the default,
/// or, in a test, above the screen, to answer for the person. The nearest scope
/// above a widget wins. Where there is none, [TvTextEntry.maybeOf] answers null
/// and [TvTextEntry.of] answers the system keyboard's entry, `SystemImeEntry`.
class TvTextEntryScope extends InheritedWidget {
  const TvTextEntryScope({
    super.key,
    required this.entry,
    required super.child,
  });

  /// The entry [TvTextEntry.maybeOf] answers with below this scope.
  final TvTextEntry entry;

  @override
  bool updateShouldNotify(TvTextEntryScope oldWidget) =>
      entry != oldWidget.entry;
}
