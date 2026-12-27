import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart' show Size;
import 'package:flutter/widgets.dart' show BuildContext;

import 'artwork_kind.dart' show ArtworkKind;
import 'artwork_tint.dart' show channelLight;
import 'small_decode.dart' show decodeSmall, pixelsOf, smallDecodeOf;

/// How wide a logo is decoded to tell its ink, in pixels: some 4 KB for a square one.
const int kArtworkInkWidth = 32;

/// How long a logo may take: its file is there, as for its colour (`artworkTintOf`).
const Duration _patience = Duration(seconds: 15);

/// Whether the logo at [url] is dark ink or light ink drawn on nothing, which is lost
/// on a ground as dark, or as light, as itself. Null for one that has a ground of its
/// own or both inks, and for one that can't be loaded, decoded or read.
///
/// Call it once the logo shows, as `NfArtwork.onShape` tells: it is asked for as an
/// `NfArtwork` of [kind] in a [size] box asks for it, so the file is there then. It is
/// decoded [kArtworkInkWidth] wide and isn't kept. Keep the answer.
///
/// The scope and the pixel ratio are looked up as it is called: not from `initState`.
/// [context] isn't used after. It throws without an `NfArtworkScope`.
Future<Brightness?> artworkInkOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  Map<String, String>? headers,
}) async {
  final small = smallDecodeOf(
    context,
    url: url,
    kind: kind,
    size: size,
    headers: headers,
    pixels: kArtworkInkWidth,
  );
  final picture = small == null
      ? null
      : await decodeSmall(small, most: _patience);
  if (picture == null) return null;
  try {
    final pixels = await pixelsOf(picture);
    return pixels == null ? null : inkOf(pixels);
  } on Object {
    // The engine gives no pixels while the app is put away.
    return null;
  }
}

/// How much of a logo is see-through at the least for it to have no ground of its own.
const double _bare = .15;

/// How much of what is drawn is of one ink at the least.
const double _most = .75;

/// The light below which an ink is lost on the app's dark tiles, and the one above
/// which it is on a white fill: at less than 2:1 on `NfColors.surface4` and on a
/// white one under `NfColors.tileOnWhite`.
const double _dark = .083, _light = .39;

/// The ink of a logo whose [pixels] are four bytes each, red, green, blue and alpha.
Brightness? inkOf(Uint8List pixels) {
  final count = pixels.length ~/ 4;
  var drawn = 0, dark = 0, light = 0;
  for (var at = 0; at + 3 < pixels.length; at += 4) {
    if (pixels[at + 3] < 128) continue;
    drawn++;
    // As `Color.computeLuminance` weighs them.
    final lit =
        .2126 * channelLight[pixels[at]] +
        .7152 * channelLight[pixels[at + 1]] +
        .0722 * channelLight[pixels[at + 2]];
    if (lit < _dark) dark++;
    if (lit > _light) light++;
  }
  if (drawn == 0 || count - drawn < _bare * count) return null;
  if (dark >= _most * drawn) return Brightness.dark;
  if (light >= _most * drawn) return Brightness.light;
  return null;
}
