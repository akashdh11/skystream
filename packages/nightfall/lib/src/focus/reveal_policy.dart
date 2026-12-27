import 'package:flutter/animation.dart' show Cubic, Curve;
import 'package:flutter/foundation.dart' show immutable;

/// How long a reveal takes when it glides: the time the focus engine scrolls
/// for to bring the focused stop into view, the kit's standard motion.
const Duration kFocusRevealDuration = Duration(milliseconds: 240);

/// The curve a reveal glides along: it starts quickly and settles gently.
const Curve kFocusRevealCurve = Cubic(0.2, 0.0, 0.0, 1.0);

/// How soon after the previous move a move counts as part of a run, and jumps
/// instead of gliding.
///
/// A remote held down sends about 20 key repeats a second, and a person
/// tapping fast is not far behind. A move that comes less than this after the
/// one before it is part of such a run, as a move from a key repeat is.
const Duration kRepeatWindow = Duration(milliseconds: 150);

/// Where the focus engine scrolls the band that holds the focused stop, such as
/// its row, when it reveals the stop.
///
/// The policies are values: two that ask for the same reveal are equal. The
/// leading edge is the one a scroll starts from, so a policy reads the same in
/// right-to-left.
@immutable
sealed class RevealPolicy {
  const RevealPolicy._();

  /// Puts the band's leading edge on a line [fraction] of the way into the
  /// viewport from its leading edge.
  ///
  /// A TV row keeps its focused card on the line at 0.30. [fraction] is from 0
  /// to 1.
  const factory RevealPolicy.focusLine(double fraction) = FocusLineReveal;

  /// Puts the band's leading edge [dp] from the viewport's leading edge: the
  /// browse page's keyline, 48 dp on a TV. [dp] is not negative.
  const factory RevealPolicy.browseKeyline(double dp) = BrowseKeylineReveal;

  /// Leaves the band where it is while all of it is in view, and centres it
  /// when part of it is not.
  const factory RevealPolicy.centreIfClipped() = CentreIfClippedReveal;

  /// Scrolls back to the start: for the bands at the top of a browse page,
  /// such as the header and the hero.
  const factory RevealPolicy.pageStart() = PageStartReveal;

  /// Scrolls as little from the start as shows all of the band, [inset] dp in
  /// from both ends of the viewport: for the first row of a browse page, so
  /// the hero above it stays in view.
  ///
  /// The least is counted from the page's start, not from where the page is,
  /// so the row has one place, whether focus comes to it from the hero or from
  /// the row below. While all of the band is between the insets already, the
  /// page stays where it is; with [stays] false it goes to that place even
  /// then, so a page whose first row is its grid's shows its top again. A band
  /// too long for the room between them has its leading edge on the first, so
  /// its title shows, and the page never goes before its start.
  ///
  /// On a TV [inset] is the safe area's, 27 dp. It is not negative.
  const factory RevealPolicy.nearPageStart(double inset, {bool stays}) =
      NearPageStartReveal;

  /// Centres the band, wherever it is.
  const factory RevealPolicy.centre() = CentreReveal;
}

/// [RevealPolicy.focusLine].
final class FocusLineReveal extends RevealPolicy {
  const FocusLineReveal(this.fraction)
    : assert(fraction >= 0 && fraction <= 1),
      super._();

  /// How far into the viewport the line is, from its leading edge, as a part
  /// of its length.
  final double fraction;

  @override
  bool operator ==(Object other) =>
      other is FocusLineReveal && other.fraction == fraction;

  @override
  int get hashCode => Object.hash(FocusLineReveal, fraction);

  @override
  String toString() => 'RevealPolicy.focusLine($fraction)';
}

/// [RevealPolicy.browseKeyline].
final class BrowseKeylineReveal extends RevealPolicy {
  const BrowseKeylineReveal(this.dp) : assert(dp >= 0), super._();

  /// How far the keyline is from the viewport's leading edge, in dp.
  final double dp;

  @override
  bool operator ==(Object other) =>
      other is BrowseKeylineReveal && other.dp == dp;

  @override
  int get hashCode => Object.hash(BrowseKeylineReveal, dp);

  @override
  String toString() => 'RevealPolicy.browseKeyline($dp)';
}

/// [RevealPolicy.centreIfClipped].
final class CentreIfClippedReveal extends RevealPolicy {
  const CentreIfClippedReveal() : super._();

  @override
  bool operator ==(Object other) => other is CentreIfClippedReveal;

  @override
  int get hashCode => (CentreIfClippedReveal).hashCode;

  @override
  String toString() => 'RevealPolicy.centreIfClipped()';
}

/// [RevealPolicy.pageStart].
final class PageStartReveal extends RevealPolicy {
  const PageStartReveal() : super._();

  @override
  bool operator ==(Object other) => other is PageStartReveal;

  @override
  int get hashCode => (PageStartReveal).hashCode;

  @override
  String toString() => 'RevealPolicy.pageStart()';
}

/// [RevealPolicy.nearPageStart].
final class NearPageStartReveal extends RevealPolicy {
  const NearPageStartReveal(this.inset, {this.stays = true})
    : assert(inset >= 0),
      super._();

  /// How far the band stays from both ends of the viewport, in dp.
  final double inset;

  /// Whether the page stays where it is while all of the band is between the
  /// insets.
  final bool stays;

  @override
  bool operator ==(Object other) =>
      other is NearPageStartReveal &&
      other.inset == inset &&
      other.stays == stays;

  @override
  int get hashCode => Object.hash(NearPageStartReveal, inset, stays);

  @override
  String toString() =>
      'RevealPolicy.nearPageStart($inset${stays ? '' : ', stays: false'})';
}

/// [RevealPolicy.centre].
final class CentreReveal extends RevealPolicy {
  const CentreReveal() : super._();

  @override
  bool operator ==(Object other) => other is CentreReveal;

  @override
  int get hashCode => (CentreReveal).hashCode;

  @override
  String toString() => 'RevealPolicy.centre()';
}
