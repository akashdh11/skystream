import 'package:flutter/foundation.dart';

/// The picture formats in which Android's devices differ.
enum PictureFormat {
  /// H.264, `avc1` and `avc3` in a playlist. Every device decodes it, but many
  /// only up to 1080 lines.
  avc,

  /// H.265, `hvc1` and `hev1` in a playlist.
  hevc,

  /// `av01` in a playlist.
  av1,

  /// Dolby Vision's profile 5, `dvh1.05` in a playlist: the one that shows
  /// wrong colours without such a decoder. The others play as [hevc] there.
  dolbyVision,
}

/// What a device's own decoder does.
@immutable
final class PictureDecoder {
  const PictureDecoder({
    required this.isHardware,
    required this.hasTenBits,
    this.maxHeight,
  });

  /// Whether the decoder is a chip. One that runs on the processor is too slow
  /// for a large picture on most TVs.
  final bool isHardware;

  /// Whether it decodes 10 bits for a colour too, which most films in H.265
  /// have (`hvc1.2` in a playlist) and all in HDR. Chips from before 2016 often
  /// know 8 bits only (`hvc1.1`).
  final bool hasTenBits;

  /// The most lines that it decodes in time, of 2160, 1440, 1080, 720 and 480,
  /// at 30 pictures a second. Null: Android doesn't say.
  final int? maxHeight;

  @override
  bool operator ==(Object other) =>
      other is PictureDecoder &&
      other.isHardware == isHardware &&
      other.hasTenBits == hasTenBits &&
      other.maxHeight == maxHeight;

  @override
  int get hashCode => Object.hash(isHardware, hasTenBits, maxHeight);

  @override
  String toString() =>
      'PictureDecoder(${isHardware ? 'hardware' : 'software'}, '
      '${hasTenBits ? 10 : 8} bits, $maxHeight)';
}
