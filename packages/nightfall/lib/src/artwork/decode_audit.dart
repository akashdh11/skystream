import 'dart:collection' show ListQueue;
import 'dart:math' as math;
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart' show immutable, kReleaseMode;
import 'package:flutter/painting.dart' show BoxFit, Size, applyBoxFit;
import 'package:flutter/widgets.dart' show RawImage, Widget;

import 'artwork_kind.dart' show ArtworkKind;

/// One decode of artwork, as the decode audit keeps it: what was asked for, how
/// large the picture was drawn and how large it came out.
///
/// The budget is that an image is never decoded larger than it is drawn, plus
/// 5 % (spec §7), and [excess] is the number that it is measured by.
@immutable
class ArtworkDecodeRecord {
  const ArtworkDecodeRecord({
    required this.url,
    required this.kind,
    required this.box,
    required this.devicePixelRatio,
    required this.fit,
    this.requestedWidth,
    this.requestedHeight,
    required this.decoded,
  });

  /// The URL that was fetched and decoded: what the resolver answered, which is
  /// the URL the artwork was given when nothing resized it.
  final String url;

  /// What the artwork is.
  final ArtworkKind kind;

  /// The box it is drawn in, in logical pixels.
  final Size box;

  /// How many device pixels one logical pixel is.
  final double devicePixelRatio;

  /// How the picture is fitted into [box].
  final BoxFit fit;

  /// The width the decode was asked for, in pixels, or null when only its
  /// [requestedHeight] bounds it.
  final int? requestedWidth;

  /// The height the decode was asked for, in pixels, or null when only its
  /// [requestedWidth] bounds it.
  final int? requestedHeight;

  /// The size the picture came out at, in pixels. It is smaller than what was
  /// asked for when the source is: a decode never scales a picture up.
  final Size decoded;

  /// How many decoded pixels go to each painted pixel, along the axis that the
  /// fit fits: 1 is a decode exactly as large as it is drawn, 1.05 is the
  /// budget, and under 1 is a picture that is stretched.
  ///
  /// It is read from `applyBoxFit(fit, decoded, box × devicePixelRatio)`: the
  /// part of the picture that shows, against the size it is drawn at, so a
  /// cover that crops counts the part that shows and a contain counts the
  /// picture, not the box it floats in. A fill stretches the two axes by
  /// different amounts, and the worse of them is the excess. A box with no area
  /// shows nothing, so every pixel decoded for it is excess: infinity.
  double get excess {
    final drawn = box * devicePixelRatio;
    if (decoded.isEmpty) return 0;
    if (drawn.isEmpty) return double.infinity;
    final fitted = applyBoxFit(fit, decoded, drawn);
    return math.max(
      fitted.source.width / fitted.destination.width,
      fitted.source.height / fitted.destination.height,
    );
  }

  @override
  String toString() =>
      'ArtworkDecodeRecord(url: $url, '
      'kind: ${kind.name}, '
      'box: $box, '
      'devicePixelRatio: $devicePixelRatio, '
      'fit: ${fit.name}, '
      'requestedWidth: $requestedWidth, '
      'requestedHeight: $requestedHeight, '
      'decoded: $decoded, '
      'excess: ${excess.toStringAsFixed(3)})';
}

/// How many records the audit keeps.
const int _capacity = 2000;

/// The records, oldest first.
final ListQueue<ArtworkDecodeRecord> _records =
    ListQueue<ArtworkDecodeRecord>();

/// The decode audit: a log of what each artwork was decoded at, against what it
/// is drawn at, which plan 1J measures the image budget with.
///
/// It records nothing until [recording] is turned on, and nothing in a release
/// build, where it costs nothing and holds nothing. It keeps the newest 2,000
/// records.
///
/// A record is made when an artwork shows the first frame of a decode, from the
/// frame itself: the audit listens to no image, so it holds none live.
abstract final class ArtworkDecodeAudit {
  /// Whether decodes are recorded. Off until a harness turns it on.
  static bool recording = false;

  /// The records, oldest first: a copy, that later records do not change.
  static List<ArtworkDecodeRecord> get records =>
      List<ArtworkDecodeRecord>.unmodifiable(_records);

  /// Forgets every record.
  static void clear() => _records.clear();
}

/// Adds [record] to the audit's log when it is recording, in a build that is not
/// a release. The kit's own entry: the barrel does not export it.
void recordArtworkDecode(ArtworkDecodeRecord record) {
  if (kReleaseMode || !ArtworkDecodeAudit.recording) return;
  _records.addLast(record);
  if (_records.length > _capacity) _records.removeFirst();
}

/// The picture that [frame] draws, or null when it has none yet: [frame] is what
/// an `Image` that excludes itself from semantics hands its `frameBuilder`,
/// which is the `RawImage` that draws the picture. The audit reads the size that
/// a picture was decoded at off it, and holds no listener on the image.
///
/// In a debug build a frame that is anything else fails here, naming what it is.
/// Flutter then changed what the builder is given, and the audit would record
/// nothing, and say nothing, wherever the brief's own tests do not look.
ui.Image? pictureOfFrame(Widget frame) {
  assert(
    frame is RawImage,
    'The decode audit reads the picture off the RawImage that an Image hands '
    'its frameBuilder, and this frame is a ${frame.runtimeType}.',
  );
  return frame is RawImage ? frame.image : null;
}
