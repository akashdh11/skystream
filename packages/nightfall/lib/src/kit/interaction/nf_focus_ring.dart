import 'dart:math' as math;
import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        PaintingStyle,
        Path,
        Rect,
        Size,
        TextDirection;

import 'package:flutter/animation.dart' show Tween;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show RoundedRectangleBorder, ShapeBorder;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        CustomPaint,
        CustomPainter,
        Directionality,
        StatelessWidget,
        TweenAnimationBuilder,
        Widget;

import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;

/// Where a focus ring sits against the shape it marks (IX-01, IX-05).
enum NfRingPlacement {
  /// In the space round the shape: a black band against the shape, then a white
  /// one. For a control that stands alone, such as a button, a chip or an icon
  /// button, off a TV.
  outside,

  /// Inside the shape's edge: a white band along the edge, then a black one
  /// inside it. For what sits edge to edge or fills its space: the rows of a
  /// list, of Settings, of a menu or of a picker, top and panel tabs, the items
  /// of a navigation pill, connected segments and the full-bleed hero.
  inset,

  /// Round a piece of artwork. Its geometry is that of [outside]; it is a
  /// placement of its own because a TV shows this ring where it shows none on
  /// its controls, which show focus by fill and scale (IX-09, IX-11).
  artwork,
}

/// Where the two bands of a focus ring lie: each as the distance of its two
/// edges from the edge of the shape, positive outwards and negative inwards.
///
/// In an [NfRingPlacement.outside] ring the black band lies against the shape
/// and the white one beyond it. In an [NfRingPlacement.inset] ring the white
/// band lies along the edge and the black one inside it. The bands never
/// overlap.
///
/// Two geometries with the same four offsets are equal.
@immutable
class NfRingGeometry {
  const NfRingGeometry._(
    this.blackFrom,
    this.blackTo,
    this.whiteFrom,
    this.whiteTo,
  );

  /// The geometry of a ring placed at [placement].
  ///
  /// An [NfRingPlacement.outside] or [NfRingPlacement.artwork] ring is a black
  /// band [gap] wide against the shape and a white one [width] wide beyond it
  /// (Kit-Focus `focus.ring.tv`: 2 and 3 dp, on every device). An
  /// [NfRingPlacement.inset] ring is always a white edge 2 dp wide and a black
  /// band 2 dp wide inside it (IX-05), whatever [gap] and [width] are.
  static NfRingGeometry of(
    NfRingPlacement placement, {
    double gap = 2,
    double width = 3,
  }) {
    assert(gap >= 0 && width > 0, 'a ring has a width and no negative gap');
    return switch (placement) {
      NfRingPlacement.outside ||
      NfRingPlacement.artwork => NfRingGeometry._(0, gap, gap, gap + width),
      NfRingPlacement.inset => const NfRingGeometry._(-2, -4, 0, -2),
    };
  }

  /// Where the black band starts, measured from the shape's edge.
  final double blackFrom;

  /// Where the black band ends.
  final double blackTo;

  /// Where the white band starts.
  final double whiteFrom;

  /// Where the white band ends.
  final double whiteTo;

  @override
  bool operator ==(Object other) =>
      other is NfRingGeometry &&
      other.blackFrom == blackFrom &&
      other.blackTo == blackTo &&
      other.whiteFrom == whiteFrom &&
      other.whiteTo == whiteTo;

  @override
  int get hashCode =>
      Object.hash(NfRingGeometry, blackFrom, blackTo, whiteFrom, whiteTo);

  @override
  String toString() =>
      'NfRingGeometry(black: $blackFrom..$blackTo, white: $whiteFrom..$whiteTo)';
}

/// The focus ring of Nightfall (IX-01 to IX-05): two bands round or inside a
/// shape, a black one and a white one, so that the ring reads on every surface
/// and on artwork. The black band is the colour `NfColors.base` and the white
/// one `NfColors.text1`, the colour of text: the accent is never a focus ring.
///
/// - **Outside** (and **artwork**): the black band is 2 dp wide against the
///   shape and the white band 3 dp wide beyond it, and the corners grow with
///   them, to the shape's radius plus 2 dp and plus 5 dp. The 2 and the 3 are
///   `NfSizes.ringGap` and `NfSizes.ringWidth`, which stay dp on a TV.
/// - **Inset**: a white edge 2 dp wide, then a black band 2 dp wide inside it.
///
/// The ring grows in over 150 ms on the standard curve, from the shape's edge
/// out, when [visible] turns on. It vanishes at once when [visible] turns off,
/// and appears at once under Reduce Motion. It never pulses, never fades on a
/// timer and casts no shadow.
///
/// The ring never changes layout and is never clipped: it paints beyond the
/// edge of [child], so a parent that clips, such as a scrolling rail, has to
/// leave room for it. [outerBounds] says how much.
///
/// The ring is one `CustomPaint` over [child]. A ring that is off paints
/// nothing.
class NfFocusRing extends StatelessWidget {
  /// A focus ring round, or inside, [child], which has the shape [shape].
  const NfFocusRing({
    super.key,
    required this.visible,
    required this.shape,
    this.placement = NfRingPlacement.outside,
    required this.child,
  });

  /// Whether the ring is on. Show it only for focus that is steered by keys, a
  /// remote or a controller; whether to is for the caller to decide.
  final bool visible;

  /// The shape of [child], as it is clipped or filled.
  ///
  /// The ring follows its outline: for a [RoundedRectangleBorder] the corners
  /// grow with the ring, and a shape that grows with its box, such as a stadium
  /// or a circle, does so too. Any other shape is stretched as a box, and keeps
  /// the corners it has.
  final ShapeBorder shape;

  /// Where the ring sits against [shape].
  final NfRingPlacement placement;

  /// What the ring marks.
  final Widget child;

  /// The box that a ring at [placement] fills, in the coordinates of a [child]
  /// of size [child] at the origin: what a parent has to leave room for.
  ///
  /// An outside or an artwork ring reaches 5 dp beyond every edge, so a child
  /// of 100 × 60 has `Rect.fromLTWH(-5, -5, 110, 70)`. An inset ring stays
  /// inside the child.
  static Rect outerBounds(Size child, NfRingPlacement placement) {
    final geometry = NfRingGeometry.of(placement);
    final reach = math.max(0.0, math.max(geometry.blackTo, geometry.whiteTo));
    return Rect.fromLTWH(0, 0, child.width, child.height).inflate(reach);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final geometry = NfRingGeometry.of(
      placement,
      gap: tokens.sizes.ringGap,
      width: tokens.sizes.ringWidth,
    );
    final direction = Directionality.of(context);
    // Read here, in build, so a change of Reduce Motion reaches a ring that is
    // already on screen.
    final animate = visible && !NfMotion.reduced(context);
    return TweenAnimationBuilder<double>(
      // A fresh tween each build, which the builder owns and changes. It starts
      // at 0, so a ring that is built already visible, such as the ring of a
      // control that mounts focused, grows in from nothing.
      tween: Tween<double>(begin: 0, end: visible ? 1 : 0),
      duration: animate ? tokens.motion.focusRing : Duration.zero,
      curve: tokens.motion.standardCurve,
      child: child,
      builder: (context, progress, child) => CustomPaint(
        foregroundPainter: NfRingPainter(
          progress: progress,
          shape: shape,
          geometry: geometry,
          black: tokens.colors.base,
          white: tokens.colors.text1,
          textDirection: direction,
        ),
        child: child,
      ),
    );
  }
}

// What the paths of a ring at rest depend on: its shape, its box, where its
// bands lie and the direction its corners are resolved in.
typedef _Kind = (ShapeBorder, Size, NfRingGeometry, TextDirection);

// The centre lines of a ring's two bands, black first.
typedef _Lines = (Path, Path);

/// Paints the two bands of a focus ring over a box of the size it is given.
///
/// [progress] is how far the ring has grown, from 0 to 1: every offset of
/// [geometry] is scaled by it, so the bands thicken outwards from the shape's
/// edge. At 0 the painter paints nothing at all.
///
/// Each band is one stroke of a path: the stroke is the band's width, and the
/// path is its centre line, the outline of [shape] moved out by the middle of
/// the band. For a [RoundedRectangleBorder] that outline is the shape's rounded
/// rectangle inflated by as much, radii included, so that the bands run
/// concentric with the corners: a corner of 12 dp is 14 dp where the black band
/// ends and 17 dp where the white one does. Any other shape's outline is its
/// `getOuterPath` over its box inflated by as much.
///
/// At rest the two paths depend on the shape, the size and the geometry alone,
/// so they are kept for the next ring of the same kind: a rail of equal cards
/// builds them once. While the ring grows they are built for every frame.
class NfRingPainter extends CustomPainter {
  /// A painter for a ring that has grown [progress] of the way.
  NfRingPainter({
    required this.progress,
    required this.shape,
    required this.geometry,
    required this.black,
    required this.white,
    required this.textDirection,
  });

  /// How far the ring has grown: 0 for none, 1 for all.
  final double progress;

  /// The shape the ring follows.
  final ShapeBorder shape;

  /// Where the bands lie.
  final NfRingGeometry geometry;

  /// The colour of the black band.
  final Color black;

  /// The colour of the white band.
  final Color white;

  /// The direction that [shape]'s directional corners are resolved in.
  final TextDirection textDirection;

  // The paths of the rings at rest that have been drawn, by what they depend
  // on. An app draws a handful of kinds, the sizes and shapes of its cards and
  // controls; the map starts over if it ever holds more than [_limit].
  static final Map<_Kind, _Lines> _settled = {};
  static const int _limit = 64;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || size.isEmpty) return;
    final grown = math.min(progress, 1.0);
    final (blackPath, whitePath) = grown >= 1
        ? _settledPaths(size)
        : _paths(Offset.zero & size, grown);
    // Two paints, not one changed between the draws: a canvas that records the
    // calls, as a test's does, would see the last colour on both.
    canvas.drawPath(
      blackPath,
      Paint()
        ..color = black
        ..style = PaintingStyle.stroke
        ..strokeWidth = (geometry.blackTo - geometry.blackFrom).abs() * grown,
    );
    canvas.drawPath(
      whitePath,
      Paint()
        ..color = white
        ..style = PaintingStyle.stroke
        ..strokeWidth = (geometry.whiteTo - geometry.whiteFrom).abs() * grown,
    );
  }

  _Lines _settledPaths(Size size) {
    final key = (shape, size, geometry, textDirection);
    var paths = _settled[key];
    if (paths == null) {
      if (_settled.length >= _limit) _settled.clear();
      paths = _paths(Offset.zero & size, 1);
      _settled[key] = paths;
    }
    return paths;
  }

  // The centre lines of the black and the white band, for a ring grown to
  // [grown] of its size.
  _Lines _paths(Rect box, double grown) => (
    _outline(box, (geometry.blackFrom + geometry.blackTo) / 2 * grown),
    _outline(box, (geometry.whiteFrom + geometry.whiteTo) / 2 * grown),
  );

  // The outline of the shape in [box], moved out by [offset] (in by a negative
  // one).
  Path _outline(Rect box, double offset) {
    final shape = this.shape;
    if (shape is RoundedRectangleBorder) {
      return Path()..addRRect(
        shape.borderRadius.resolve(textDirection).toRRect(box).inflate(offset),
      );
    }
    return shape.getOuterPath(
      box.inflate(offset),
      textDirection: textDirection,
    );
  }

  @override
  bool shouldRepaint(NfRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.shape != shape ||
      oldDelegate.geometry != geometry ||
      oldDelegate.black != black ||
      oldDelegate.white != white ||
      oldDelegate.textDirection != textDirection;

  // The ring is not in the semantics tree, so a change to it is no reason to
  // rebuild the tree, as `shouldRepaint` would have it.
  @override
  bool shouldRebuildSemantics(NfRingPainter oldDelegate) => false;
}
