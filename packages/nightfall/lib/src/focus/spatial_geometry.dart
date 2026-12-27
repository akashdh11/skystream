import 'dart:math' as math;
import 'dart:ui' show Rect, TextDirection;

import 'package:flutter/widgets.dart' show TraversalDirection;

/// Where a press of [direction] moves focus from [source]: the index in
/// [candidates] of the box it goes to, or null when nothing lies that way and
/// focus stays. Nothing wraps.
///
/// Every box is a plain rectangle in one coordinate space, at its layout size
/// and unscaled. The focus engine measures each box once for a press and passes
/// them here. [source] may be among [candidates]; it is never chosen.
///
/// A box lies in the direction of a press when both of its edges across that
/// direction are past the source's matching edges: for Down, its top below the
/// source's top and its bottom below the source's bottom. A box that only
/// overlaps the source can lie that way. One inside the source, or around it,
/// cannot.
///
/// Left and Right keep to the source's band. Of the boxes that lie that way,
/// only those that overlap the source's vertical extent, strictly, count, so a
/// sideways press never lands in another band. The nearest wins by the gap
/// between its edge and the source's, which is zero when the two overlap. A tie
/// goes to the box whose centre lies nearest the source's centre line.
///
/// Up and Down follow Android's `FocusFinder`. A box in the source's horizontal
/// beam, which it must overlap strictly, beats one outside the beam unless the
/// outsider is entirely closer: it ends at or before the box in the beam
/// begins. An outsider that is not wholly past the source's edge, but beside
/// it, never beats a box in the beam. Otherwise the lower `13 * major^2 +
/// minor^2` wins, where major is the gap between the source's edge and the
/// box's, never below zero, and minor is the distance between the two centres
/// across the press.
///
/// A tie is settled the same way every time, so that a move can be undone.
/// Toward the end, Left and Right take the lower of two boxes; toward the
/// start, the upper. Down takes the box on the end side and Up the one on the
/// start side, so on a staggered keyboard Down and then Up returns to the key
/// it left. The end is the right in left-to-right text and the left in
/// right-to-left text, as [textDirection] says. Left and Right themselves are
/// always the physical sides. A tie in every measure keeps the box listed
/// first.
///
/// Layout leaves rounding noise on boxes that are meant to line up, so
/// measurements within a millionth of a pixel are the same where a tie is
/// decided, and edges that touch within that touch. A box overlaps the source's
/// band or beam, or lies in the direction of a press, only by more than that,
/// and is wholly past the source's edge, or entirely closer, within it. Without
/// this a keyboard of flex-sized keys would not return to the key it left.
///
/// When three boxes disagree pairwise, the answer depends on the order of
/// [candidates], as in Android, so the caller passes them in registration
/// order.
///
/// One pass over [candidates], and nothing allocated for a box.
int? pickInDirection(
  Rect source,
  List<Rect> candidates,
  TraversalDirection direction, {
  TextDirection textDirection = TextDirection.ltr,
}) {
  final endIsRight = textDirection == TextDirection.ltr;
  switch (direction) {
    case TraversalDirection.right:
      return _pickInBand(
        source,
        candidates,
        toRight: true,
        lowerWinsTie: endIsRight,
      );
    case TraversalDirection.left:
      return _pickInBand(
        source,
        candidates,
        toRight: false,
        lowerWinsTie: !endIsRight,
      );
    case TraversalDirection.down:
      return _pickInBeam(
        source,
        candidates,
        down: true,
        rightWinsTie: endIsRight,
      );
    case TraversalDirection.up:
      return _pickInBeam(
        source,
        candidates,
        down: false,
        rightWinsTie: !endIsRight,
      );
  }
}

/// Where a press of Up or Down moves focus in a grid from [source]: the index
/// in [candidates] of the box it goes to, or null when nothing lies that way.
/// [down] says which of the two it is.
///
/// The press keeps the source's column. Of the boxes that lie that way, as
/// [pickInDirection] decides it, the one whose near edge is nearest the
/// source's marks the next row; the boxes that lie that way and overlap it
/// across the press, strictly, are that row. Of the row, the box whose centre
/// lies nearest the source's centre line wins, so a short last row takes its
/// last box. A tie goes to the end side going down and to the start side going
/// up, as in [pickInDirection], and a tie in every measure keeps the box listed
/// first. Measurements within a millionth of a pixel are the same, as there.
///
/// Two passes over [candidates], and nothing allocated for a box. Internal to
/// nightfall's focus code: a grid's Up and Down.
int? pickInColumn(
  Rect source,
  List<Rect> candidates, {
  required bool down,
  TextDirection textDirection = TextDirection.ltr,
}) {
  var nearest = -1;
  var nearestGap = 0.0;
  for (var i = 0; i < candidates.length; i++) {
    final box = candidates[i];
    if (!_isCandidate(source, box, down)) continue;
    final gap = _majorAxisDistance(source, box, down);
    if (nearest < 0 || (!_same(gap, nearestGap) && gap < nearestGap)) {
      nearest = i;
      nearestGap = gap;
    }
  }
  if (nearest < 0) return null;
  final row = candidates[nearest];
  final rightWinsTie = down == (textDirection == TextDirection.ltr);
  var best = -1;
  for (var i = 0; i < candidates.length; i++) {
    final box = candidates[i];
    if (!_isCandidate(source, box, down) ||
        box.top >= row.bottom - _epsilon ||
        box.bottom <= row.top + _epsilon) {
      continue;
    }
    if (best < 0 ||
        _isNearerAcross(source, box, candidates[best], rightWinsTie)) {
      best = i;
    }
  }
  return best;
}

/// The index in [candidates] of the box whose centre lies nearest [source]'s
/// centre, or null when [candidates] is empty. A tie, to within a millionth of
/// a pixel squared, keeps the box listed first.
///
/// Internal to nightfall's focus code: a press that enters a group on its
/// child nearest the stop it came from, when no child lies in the direction of
/// the press.
int? pickNearestCentre(Rect source, List<Rect> candidates) {
  var best = -1;
  var bestDistance = 0.0;
  for (var i = 0; i < candidates.length; i++) {
    final box = candidates[i];
    final dx = _centreX(box) - _centreX(source);
    final dy = _centreY(box) - _centreY(source);
    final distance = dx * dx + dy * dy;
    if (best < 0 ||
        (!_same(distance, bestDistance) && distance < bestDistance)) {
      best = i;
      bestDistance = distance;
    }
  }
  return best < 0 ? null : best;
}

/// Whether [a] lies nearer [source]'s centre line across a press of Up or Down
/// than [b] does, then the tie rule.
bool _isNearerAcross(Rect source, Rect a, Rect b, bool rightWinsTie) {
  final centreA = _centreX(a);
  final centreB = _centreX(b);
  final offsetA = (centreA - _centreX(source)).abs();
  final offsetB = (centreB - _centreX(source)).abs();
  if (!_same(offsetA, offsetB)) return offsetA < offsetB;
  if (_same(centreA, centreB)) return false;
  return rightWinsTie ? centreA > centreB : centreA < centreB;
}

/// A millionth of a pixel: how far apart two measurements may be and still be
/// the same.
///
/// Layout adds fractions up, so edges that are meant to touch, and distances
/// that are meant to tie, differ by rounding noise of 1e-13 or so, and the
/// noise decides which way an exact comparison goes. This is wider than any
/// such noise and narrower than anything a screen shows. It is absolute, and
/// does not scale with the box.
///
/// Where a tie is decided, values within it are the same (see [_same]). Edges
/// that touch stay touching: a test that is strict for edges that touch (`<`,
/// `>`) holds only by more than it, and one that allows them to touch (`<=`,
/// `>=`) holds within it, so that every edge test gives the answer that exact
/// arithmetic gives for edges that touch. It is never added inside a clamp, or
/// before a square.
const double _epsilon = 1e-6;

/// Whether [a] and [b] are the same measurement, to within [_epsilon].
bool _same(double a, double b) => (a - b).abs() <= _epsilon;

double _centreX(Rect r) => (r.left + r.right) / 2;

double _centreY(Rect r) => (r.top + r.bottom) / 2;

// Left and Right: the band rule.

int? _pickInBand(
  Rect source,
  List<Rect> candidates, {
  required bool toRight,
  required bool lowerWinsTie,
}) {
  var best = -1;
  for (var i = 0; i < candidates.length; i++) {
    final box = candidates[i];
    if (!_isBandCandidate(source, box, toRight)) continue;
    if (best < 0 ||
        _isNearer(source, box, candidates[best], toRight, lowerWinsTie)) {
      best = i;
    }
  }
  return best < 0 ? null : best;
}

/// Android's `isCandidate` for Left and Right, and the band: [box] lies to the
/// right or the left of [source] and overlaps its vertical extent, by more than
/// [_epsilon].
bool _isBandCandidate(Rect source, Rect box, bool toRight) =>
    (toRight
        ? (source.left < box.left - _epsilon ||
                  source.right <= box.left + _epsilon) &&
              source.right < box.right - _epsilon
        : (source.right > box.right + _epsilon ||
                  source.left >= box.right - _epsilon) &&
              source.left > box.left + _epsilon) &&
    box.top < source.bottom - _epsilon &&
    box.bottom > source.top + _epsilon;

/// Android's `majorAxisDistance` for Left and Right: the gap between the
/// source's edge and [box]'s leading edge, never below zero.
double _bandGap(Rect source, Rect box, bool toRight) =>
    math.max(0.0, toRight ? box.left - source.right : source.left - box.right);

/// Whether [a] beats [b], both being in the band: by the nearer edge, then by
/// the nearer centre line, then by the tie rule.
bool _isNearer(Rect source, Rect a, Rect b, bool toRight, bool lowerWinsTie) {
  final gapA = _bandGap(source, a, toRight);
  final gapB = _bandGap(source, b, toRight);
  if (!_same(gapA, gapB)) return gapA < gapB;
  final centreA = _centreY(a);
  final centreB = _centreY(b);
  final offsetA = (centreA - _centreY(source)).abs();
  final offsetB = (centreB - _centreY(source)).abs();
  if (!_same(offsetA, offsetB)) return offsetA < offsetB;
  if (_same(centreA, centreB)) return false;
  return lowerWinsTie ? centreA > centreB : centreA < centreB;
}

// Up and Down: the beam rule, as Android's FocusFinder has it.

int? _pickInBeam(
  Rect source,
  List<Rect> candidates, {
  required bool down,
  required bool rightWinsTie,
}) {
  var best = -1;
  for (var i = 0; i < candidates.length; i++) {
    final box = candidates[i];
    if (!_isCandidate(source, box, down)) continue;
    if (best < 0 ||
        _isBetterCandidate(source, box, candidates[best], down, rightWinsTie)) {
      best = i;
    }
  }
  return best < 0 ? null : best;
}

/// Android's `isCandidate` for Up and Down. Where Android compares strictly the
/// edges must differ by more than [_epsilon]; where it lets them touch, they
/// may be that close.
bool _isCandidate(Rect source, Rect box, bool down) => down
    ? (source.top < box.top - _epsilon ||
              source.bottom <= box.top + _epsilon) &&
          source.bottom < box.bottom - _epsilon
    : (source.bottom > box.bottom + _epsilon ||
              source.top >= box.bottom - _epsilon) &&
          source.top > box.top + _epsilon;

/// Android's `beamsOverlap` for Up and Down: [box] is in the source's
/// horizontal beam, which it overlaps by more than [_epsilon].
bool _beamsOverlap(Rect source, Rect box) =>
    box.right > source.left + _epsilon && box.left < source.right - _epsilon;

/// Android's `isToDirectionOf` for Up and Down: [box] is wholly past the
/// source's edge, not beside it. Touching it counts as past.
bool _isToDirectionOf(Rect source, Rect box, bool down) => down
    ? source.bottom <= box.top + _epsilon
    : source.top >= box.bottom - _epsilon;

/// Android's `majorAxisDistance` for Up and Down: the gap between the source's
/// edge and [box]'s near edge, never below zero.
double _majorAxisDistance(Rect source, Rect box, bool down) =>
    math.max(0.0, down ? box.top - source.bottom : source.top - box.bottom);

/// Android's `majorAxisDistanceToFarEdge` for Up and Down: from the source's
/// edge to [box]'s far edge, at least one.
double _majorAxisDistanceToFarEdge(Rect source, Rect box, bool down) =>
    math.max(1.0, down ? box.bottom - source.bottom : source.top - box.top);

/// Android's `minorAxisDistance` for Up and Down: centre to centre, across.
double _minorAxisDistance(Rect source, Rect box) =>
    (_centreX(source) - _centreX(box)).abs();

/// Android's `getWeightedDistanceFor`.
double _weightedDistance(double major, double minor) =>
    13 * major * major + minor * minor;

/// Android's `beamBeats`, for Up and Down: [a] is in the beam and [b] is not,
/// and [b] is either beside the source or not entirely closer than [a]. [b] is
/// entirely closer when it ends at or before [a] begins, to within [_epsilon].
bool _beamBeats(Rect source, Rect a, Rect b, bool down) {
  if (!_beamsOverlap(source, a) || _beamsOverlap(source, b)) return false;
  if (!_isToDirectionOf(source, b, down)) return true;
  return _majorAxisDistance(source, a, down) <
      _majorAxisDistanceToFarEdge(source, b, down) - _epsilon;
}

/// Android's `isBetterCandidate` for two boxes that are both candidates, then
/// the tie rule.
bool _isBetterCandidate(
  Rect source,
  Rect a,
  Rect b,
  bool down,
  bool rightWinsTie,
) {
  if (_beamBeats(source, a, b, down)) return true;
  if (_beamBeats(source, b, a, down)) return false;
  final scoreA = _weightedDistance(
    _majorAxisDistance(source, a, down),
    _minorAxisDistance(source, a),
  );
  final scoreB = _weightedDistance(
    _majorAxisDistance(source, b, down),
    _minorAxisDistance(source, b),
  );
  if (!_same(scoreA, scoreB)) return scoreA < scoreB;
  final centreA = _centreX(a);
  final centreB = _centreX(b);
  if (_same(centreA, centreB)) return false;
  return rightWinsTie ? centreA > centreB : centreA < centreB;
}
