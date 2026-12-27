import 'package:flutter/widgets.dart';

/// Over a film: what is opened from below this widget casts no blurred shadow,
/// and neither does what that opens in its turn.
///
/// Every frame of a film makes the app draw its picture again, and a shadow
/// blurred over 40 dp with it, which a weak TV can't do sixty times a second. A
/// surface keeps the hairline that sets it off from the film.
///
/// It is a widget and not a parameter of the presenters, because much of what
/// opens over a film is shared: a list of sources, an extension's question. That
/// code doesn't know where it is, and an overlay opened without the parameter
/// would look right and stutter.
///
/// It belongs round the screen and not into what the screen builds: an overlay
/// opened with the screen's own context, as a `State` does, would not be below
/// it. A toast is drawn by its `NfToastHost`, so that one has to be below it too.
class NfFlatOverlays extends InheritedWidget {
  const NfFlatOverlays({super.key, required super.child});

  /// Whether [context] is below one.
  ///
  /// It does not make [context] depend on it, so a callback may ask: the widget
  /// says only that it is there, and has nothing that could change.
  static bool over(BuildContext context) =>
      context.getInheritedWidgetOfExactType<NfFlatOverlays>() != null;

  @override
  bool updateShouldNotify(NfFlatOverlays oldWidget) => false;
}
