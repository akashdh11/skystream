/// Which pictures this device decodes.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'picture_decoders.g.dart';

/// The picture formats in which devices differ. [dolbyVision] is its fifth
/// profile, the one that shows wrong colours without a decoder of its own.
enum PictureFormat { avc, hevc, av1, dolbyVision }

/// What the device's own decoder of a format does.
@immutable
final class PictureDecoder {
  const PictureDecoder({
    required this.isHardware,
    required this.hasTenBits,
    this.maxHeight,
  });

  /// Whether it is a chip. One that runs on the processor is too slow for a
  /// large picture on most televisions.
  final bool isHardware;

  final bool hasTenBits;

  /// The most lines in time at 30 pictures a second. Null: the device doesn't
  /// say.
  final int? maxHeight;
}

/// The device's own decoders. A format that isn't among them has none. Null
/// where nothing is known, which is everywhere but on Android.
///
/// The app's start puts the answer of Android's engine here.
@Riverpod(keepAlive: true)
Future<Map<PictureFormat, PictureDecoder>?> pictureDecoders(Ref ref) async =>
    null;
