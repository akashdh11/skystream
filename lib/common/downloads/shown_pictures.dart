/// Which sizes of a stream a download leaves out, because this device can't show
/// them (plan 5D, R3).
library;

import 'dart:math' as math;

import 'package:skystream/common/playback/picture_decoders.dart';

/// The most lines that are shown of each format, by the beginning of its name in
/// a stream's list (`StreamWish.showsAtMost`). What isn't among them is shown at
/// any height.
///
/// Without a chip for it a picture runs on the processor, by the device's own
/// decoder or the player's, which knows every format. That is too slow on a TV,
/// and in time up to 720 lines on a phone. But the player's own takes no HDR.
/// H.264 is never left out for being missing in [device]: every device shows it.
///
/// A [device] that names no decoder at all has said nothing.
Map<String, int> showsAtMostOf(
  Map<PictureFormat, PictureDecoder> device, {
  required bool isTv,
}) {
  if (device.isEmpty) return const {};
  int? lines(
    PictureFormat format, {
    bool inTenBits = false,
    bool isHdr = false,
  }) {
    final decoder = device[format];
    if (decoder == null && format == PictureFormat.avc) return null;
    final most = decoder?.maxHeight;
    final knowsTenBits = decoder?.hasTenBits ?? false;
    if (decoder != null && decoder.isHardware && (knowsTenBits || !inTenBits)) {
      return most;
    }
    if (isTv || (isHdr && !knowsTenBits)) return 0;
    return math.min(720, most ?? 720);
  }

  return {
    for (final (beginnings, most) in [
      (const ['avc1', 'avc3'], lines(PictureFormat.avc)),
      (const ['hvc1', 'hev1'], lines(PictureFormat.hevc)),
      // Its second profile is the one in ten bits.
      (const ['hvc1.2', 'hev1.2'], lines(PictureFormat.hevc, inTenBits: true)),
      // Dolby Vision is HDR in ten bits, and most of its profiles are shown as
      // H.265.
      (
        const ['dvh1', 'dvhe'],
        lines(PictureFormat.hevc, inTenBits: true, isHdr: true),
      ),
      // The fifth needs a decoder of its own. Said also where that has no limit:
      // else the line above would count.
      (
        const ['dvh1.05', 'dvhe.05'],
        lines(PictureFormat.dolbyVision, isHdr: true) ?? _anyHeight,
      ),
      (const ['av01'], lines(PictureFormat.av1)),
    ])
      for (final beginning in beginnings) beginning: ?most,
  };
}

const _anyHeight = 100000;
