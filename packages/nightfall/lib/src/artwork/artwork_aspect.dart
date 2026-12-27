import 'dart:ui' as ui show Image;

import 'package:flutter/painting.dart' show Size;
import 'package:flutter/widgets.dart' show BuildContext;

import 'artwork_kind.dart' show ArtworkKind;
import 'small_decode.dart' show decodeSmall, smallDecodeOf;

/// How wide the picture is decoded to tell its shape, in pixels: enough to tell
/// it to a hundredth or two, in about 24 KB for a poster.
const int kArtworkAspectWidth = 64;

/// How long a picture may take to tell its shape ([artworkAspectOf]).
const Duration kArtworkAspectMost = Duration(seconds: 15);

/// The width ÷ height of the picture at [url], or null when it doesn't tell: it
/// can't be loaded or decoded, it isn't there within [kArtworkAspectMost], or
/// there is nothing to fetch, as `NfArtwork` has it.
///
/// It is for a row whose cards take the shape of its pictures, which nothing
/// but the picture says.
///
/// - **One file.** The picture is asked for as an `NfArtwork` of [kind] in a
///   [size] box asks for it: the URL that the scope's resolver gives for that
///   box, its cache manager and the [headers]. So the card that shows it reads
///   the same file, and what is on its way for one is there for both.
/// - **A small decode,** [kArtworkAspectWidth] wide, never larger than the
///   source. It isn't shown, so it leaves the image cache as soon as it has
///   told, and what comes after [kArtworkAspectMost] is not decoded.
/// - **One read at a time:** whoever asks while the same picture is being read
///   gets that read's answer.
///
/// The scope and the pixel ratio are looked up as it is called: call it from
/// `didChangeDependencies` or later, not from `initState`. [context] isn't used
/// after. It throws without an `NfArtworkScope`, as `precacheArtwork` does.
Future<double?> artworkAspectOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  Map<String, String>? headers,
}) {
  final small = smallDecodeOf(
    context,
    url: url,
    kind: kind,
    size: size,
    headers: headers,
    pixels: kArtworkAspectWidth,
  );
  if (small == null) return Future<double?>.value();
  return _reads[small.key] ??= decodeSmall(small, most: kArtworkAspectMost)
      .then((picture) {
        _reads.remove(small.key);
        return picture == null ? null : _aspectOf(picture);
      });
}

/// The reads on their way, by the key of what they decode.
final Map<Object, Future<double?>> _reads = <Object, Future<double?>>{};

double? _aspectOf(ui.Image picture) {
  final ui.Image(:width, :height) = picture;
  picture.dispose();
  return height == 0 ? null : width / height;
}
