import 'package:flutter/widgets.dart';

/// Says how much of its box lies under something drawn over the page, such as
/// a navigation pill that floats on it, so the focus engine brings a stop into
/// the part that shows.
///
/// A page that runs under a pill keeps room for it at its own end. Midway down
/// the page a stop can still rest under the pill: in view by the scrollable's
/// edges, and covered all the same. Under a [RevealInsets] a vertical
/// scrollable counts only the part of its viewport that is clear of [top] and
/// [bottom]. `RevealPolicy.centreIfClipped` moves what is not all in that
/// part, and both it and `RevealPolicy.centre` centre in it. The policies that
/// put a band on a line of their own, a TV's, are still measured from the
/// viewport's edges, and so is every reveal of a horizontal scrollable.
///
/// The insets are measured in from the edges of this widget's own box, wherever
/// in it the scrollable lies: one that ends above the covered part loses
/// nothing. The nearest one counts, so a page that nothing covers has a
/// `RevealInsets(child: page)` of its own under the one that has the pill's
/// room.
///
/// They are read as a reveal scrolls, and nothing depends on them, so a change
/// rebuilds nothing.
class RevealInsets extends InheritedWidget {
  /// Tells the reveals under [child] that [top] and [bottom] dp of its box are
  /// covered.
  const RevealInsets({
    super.key,
    this.top = 0,
    this.bottom = 0,
    required super.child,
  }) : assert(top >= 0, 'top is not negative'),
       assert(bottom >= 0, 'bottom is not negative');

  /// How much of the box is covered at its top, in dp.
  final double top;

  /// How much of the box is covered at its bottom, in dp.
  final double bottom;

  @override
  bool updateShouldNotify(RevealInsets oldWidget) => false;
}
