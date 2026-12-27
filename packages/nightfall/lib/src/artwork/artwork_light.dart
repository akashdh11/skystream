import 'dart:async' show Completer;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui show Image, PixelFormat, decodeImageFromPixels;

import 'package:flutter/painting.dart' show ResizeImagePolicy;

import 'decode_target.dart' show ArtworkDecodeTarget;

/// What a poster's light is decoded at, however large it is drawn: its colours
/// are all that is left of it (`ArtworkKind.posterLight`).
const ArtworkDecodeTarget posterLightTarget = ArtworkDecodeTarget(
  width: 48,
  height: 72,
  policy: ResizeImagePolicy.exact,
  resolverWidth: 92,
);

/// [image], a few pixels, made so soft that nothing of it is left but its colours
/// and its light. Any place it is drawn in is filled by stretching it, which costs
/// nothing in a frame: the few pixels are reckoned here once, and no filter is
/// asked of the graphics card.
Future<ui.Image> softened(ui.Image image) async {
  final ui.Image(:width, :height) = image;
  final pixels = (await image.toByteData())!.buffer.asUint8List();
  final other = Uint8List(pixels.length);
  final reach = math.max(1, width ~/ 12);
  // Three means after each other are as good as a bell's curve.
  for (var pass = 0; pass < 3; pass++) {
    _mean(
      pixels,
      other,
      reach,
      (count: width, by: 4),
      (count: height, by: width * 4),
    );
    _mean(
      other,
      pixels,
      reach,
      (count: height, by: width * 4),
      (count: width, by: 4),
    );
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// How many places there are one way through the pixels, and how many bytes lie
/// between two of them.
typedef _Way = ({int count, int by});

/// Writes to [to] the mean of each pixel of [from] and of the [reach] before and
/// after it [along] its line, for each of the lines [across]. Past its ends a line
/// goes on as it ends.
void _mean(Uint8List from, Uint8List to, int reach, _Way along, _Way across) {
  final whole = 2 * reach + 1;
  final last = along.count - 1;
  for (var line = 0; line < across.count; line++) {
    for (var channel = 0; channel < 4; channel++) {
      final start = line * across.by + channel;
      int at(int place) => from[start + place.clamp(0, last) * along.by];
      var sum = 0;
      for (var place = -reach; place <= reach; place++) {
        sum += at(place);
      }
      for (var place = 0; place <= last; place++) {
        to[start + place * along.by] = (sum + reach) ~/ whole;
        sum += at(place + reach + 1) - at(place - reach);
      }
    }
  }
}
