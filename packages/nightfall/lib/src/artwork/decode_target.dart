import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart' show BoxFit, ResizeImagePolicy, Size;

import 'artwork_kind.dart' show ArtworkKind;

/// What artwork asks for when it is drawn: how large to decode the image, and
/// how wide a rendition to fetch.
///
/// [artworkDecodeTarget] makes one. It is a value, so a caller that keeps the
/// last target can see by `==` that a new box asks for something else.
@immutable
class ArtworkDecodeTarget {
  const ArtworkDecodeTarget({
    this.width,
    this.height,
    required this.policy,
    required this.resolverWidth,
  }) : assert(
         resolverWidth >= 1,
         'The width to ask a resolver for is never less than 1, which a resolver '
         'may read as "no width": $resolverWidth',
       );

  /// The width to decode to, in pixels, or null when the decode is bounded by
  /// its [height] alone.
  final int? width;

  /// The height to decode to, in pixels, or null when the decode is bounded by
  /// its [width] alone.
  final int? height;

  /// How a `ResizeImage` reads [width] and [height]: [ResizeImagePolicy.exact]
  /// when they are the sizes to decode to (one side, the other following the
  /// source; or both, for a fill, which stretches the image to the box), and
  /// [ResizeImagePolicy.fit] when they bound the image, which keeps its aspect
  /// inside them.
  final ResizeImagePolicy policy;

  /// The width to ask an `ArtworkUrlResolver` for, in device pixels: the drawn
  /// width rounded to the nearest pixel and not put on the ladder of
  /// [quantizeDecodeWidth], so layout that moves by a fraction of a pixel never
  /// asks for another rendition. It is never less than 1: a resolver may read a
  /// width of 0 as "no width" and hand back the original file.
  /// [artworkDecodeTarget] gives no less, and the constructor asserts it in a
  /// debug build.
  final int resolverWidth;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArtworkDecodeTarget &&
          other.width == width &&
          other.height == height &&
          other.policy == policy &&
          other.resolverWidth == resolverWidth;

  @override
  int get hashCode => Object.hash(width, height, policy, resolverWidth);

  @override
  String toString() =>
      'ArtworkDecodeTarget(width: $width, '
      'height: $height, '
      'policy: ${policy.name}, '
      'resolverWidth: $resolverWidth)';
}

/// How to decode, and what width to ask the resolver for, when artwork of
/// [kind] is drawn with [fit] into a [box] of logical pixels at
/// [devicePixelRatio] (spec §5.8).
///
/// [devicePixelRatio] is the device's own on every form factor: a TV lays out in
/// native dp, so `MediaQuery.devicePixelRatioOf` is read as it is.
///
/// Every decode width, and every decode height, is a drawn length in device
/// pixels put on the ladder of [quantizeDecodeWidth], so that a box that is
/// resized decodes a few times and not once a frame. By [fit]:
///
/// - [BoxFit.cover], the default, crops, so the box's width alone can ask for
///   too little: when the box is taller than the source, its height sets the
///   scale, and the source is drawn `box.height × kind.nominalAspect` wide. The
///   decode width is `max(box.width, box.height × kind.nominalAspect) ×
///   devicePixelRatio`; the height follows the source, and the policy is
///   [ResizeImagePolicy.exact]. A kind with no aspect has no height term.
/// - [BoxFit.fitWidth] is cover without the height term: the box's width times
///   [devicePixelRatio].
/// - [BoxFit.fitHeight] bounds the height alone, [ResizeImagePolicy.exact]: the
///   box's height times [devicePixelRatio], and the width follows the source.
/// - [BoxFit.fill] stretches the image to the box, so it decodes both sides
///   exactly: the box's width and its height, each times [devicePixelRatio],
///   with [ResizeImagePolicy.exact]. The decode is the size the image is drawn
///   at, so nothing is stretched from a smaller bitmap, as it would be by a
///   decode that kept the source's aspect inside the box.
/// - [BoxFit.contain] and [BoxFit.scaleDown] bound both sides, each the box's
///   side times [devicePixelRatio], with [ResizeImagePolicy.fit]. So does
///   [BoxFit.none], but no sized decode is right for it: it draws the decoded
///   pixels at their own size, so a decode to the box changes what it draws.
///   Artwork should not use it.
///
/// The [ArtworkDecodeTarget.resolverWidth] is the width the image is drawn at,
/// in device pixels, rounded and not on the ladder: the width that cover and
/// [BoxFit.fitWidth] put on it, and the box's width times [devicePixelRatio]
/// for the fits that bound both sides. For [BoxFit.fitHeight] it is the width
/// that the height gives a source of the kind's aspect,
/// `box.height × kind.nominalAspect`, or the box's own width when the kind has
/// none. It is never less than 1: a resolver may read a width of 0 as "no
/// width" and hand back the original file, which a box growing from nothing
/// must not download.
///
/// In debug it asserts that the box's sides are finite and not negative and
/// that [devicePixelRatio] is finite and positive. A box that is unbounded or
/// empty is for the widget to refuse and not for this function to guess at; a
/// box smaller than a pixel decodes, and is resolved, at 1 px.
ArtworkDecodeTarget artworkDecodeTarget({
  required Size box,
  required double devicePixelRatio,
  required ArtworkKind kind,
  BoxFit fit = BoxFit.cover,
}) {
  assert(
    box.width.isFinite &&
        box.width >= 0 &&
        box.height.isFinite &&
        box.height >= 0,
    'The box needs sides that are finite and not negative: $box',
  );
  assert(
    devicePixelRatio.isFinite && devicePixelRatio > 0,
    'The device pixel ratio must be finite and positive: $devicePixelRatio',
  );
  final aspect = kind.nominalAspect;
  final dpr = devicePixelRatio;
  switch (fit) {
    case BoxFit.cover:
      final drawn = aspect == null
          ? box.width
          : math.max(box.width, box.height * aspect);
      return _boundedByWidth(drawn * dpr);
    case BoxFit.fitWidth:
      return _boundedByWidth(box.width * dpr);
    case BoxFit.fitHeight:
      return ArtworkDecodeTarget(
        height: quantizeDecodeWidth(box.height * dpr),
        policy: ResizeImagePolicy.exact,
        resolverWidth: _resolverWidth(
          (aspect == null ? box.width : box.height * aspect) * dpr,
        ),
      );
    case BoxFit.fill:
    case BoxFit.contain:
    case BoxFit.scaleDown:
    case BoxFit.none:
      // Both sides are bounded. A fill stretches the image to the box, so it
      // decodes to the box exactly; the rest keep the source's aspect inside it.
      return ArtworkDecodeTarget(
        width: quantizeDecodeWidth(box.width * dpr),
        height: quantizeDecodeWidth(box.height * dpr),
        policy: fit == BoxFit.fill
            ? ResizeImagePolicy.exact
            : ResizeImagePolicy.fit,
        resolverWidth: _resolverWidth(box.width * dpr),
      );
  }
}

/// The target of a decode bounded by its width alone, for an image drawn
/// [drawnWidth] device pixels wide.
ArtworkDecodeTarget _boundedByWidth(double drawnWidth) => ArtworkDecodeTarget(
  width: quantizeDecodeWidth(drawnWidth),
  policy: ResizeImagePolicy.exact,
  resolverWidth: _resolverWidth(drawnWidth),
);

/// The width to ask a resolver for when an image is drawn [drawn] device pixels
/// wide: [drawn] rounded to the nearest pixel, and at least 1.
int _resolverWidth(double drawn) => math.max(1, drawn.round());

/// The size to decode an image to when it is drawn [px] device pixels across,
/// [px] put up onto a ladder: so that a box that is resized decodes a few
/// times, and not once a frame (spec §5.8).
///
/// Below 256 px the ladder is every pixel, so the size is [px] rounded up. From
/// 256 px each rung is the one before times 2^(1/16), 16 rungs to an octave, and
/// [px] goes up to the next rung. A size is therefore never less than [px], to
/// within float noise (5e-11 relative, from 20 px up), and from 20 px up it is
/// within 5 % of it (4.74 % at the worst, above 256 px).
///
/// The 1e-9 in each rounding keeps float noise from costing a pixel or a rung:
/// 100 × 1.1 is 110.00000000000001, and it is 110 px. Those guards are also the
/// only way a size can fall short of [px].
///
/// The size is never less than 1, so that a box smaller than a pixel still
/// makes a `ResizeImage` the engine accepts. [px] must be finite, which
/// [artworkDecodeTarget] asserts for its callers.
///
/// A size is a rung to climb once: put a result back on the ladder and it
/// climbs another.
int quantizeDecodeWidth(double px) => math.max(1, _ladder(px));

/// The ladder alone: [quantizeDecodeWidth] puts its floor of 1 on it.
int _ladder(double px) {
  if (px < 256) return (px - 1e-9).ceil();
  final step = (math.log(px) / math.ln2 * 16 - 1e-9).ceil();
  return (math.pow(2, step / 16) - 1e-9).ceil();
}
