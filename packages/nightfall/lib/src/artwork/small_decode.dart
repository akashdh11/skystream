import 'dart:async' show Completer, Timer;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui show Image, ImageByteFormat;

import 'package:flutter/painting.dart'
    show ImageConfiguration, ImageStreamListener, ResizeImage, Size;
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;

import 'artwork_kind.dart' show ArtworkKind;
import 'artwork_provider.dart' show buildArtworkProvider, hasArtworkToFetch;
import 'artwork_registry.dart' show ArtworkRegistry;
import 'artwork_resize.dart' show ArtworkResize;
import 'nf_artwork_scope.dart' show NfArtworkScope;

/// A picture that is decoded small for what it tells, and never shown, and the
/// key that the image cache has it under.
typedef SmallDecode = ({ResizeImage image, Object key});

/// The picture at [url] decoded [pixels] wide, never larger than the source, or
/// null when there is nothing to fetch, as `NfArtwork` has it.
///
/// It is asked for as an `NfArtwork` of [kind] in a [size] box asks for it: the
/// URL that the scope's resolver gives for that box, its cache manager and the
/// [headers]. So both read the same file, and what is on its way for one is there
/// for the other.
///
/// It throws without an `NfArtworkScope`, as `precacheArtwork` does.
SmallDecode? smallDecodeOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  required Map<String, String>? headers,
  required int pixels,
}) {
  if (!hasArtworkToFetch(url, size)) return null;
  final scope = NfArtworkScope.of(context);
  final drawn = buildArtworkProvider(
    resolver: scope.resolver,
    cacheManager: scope.cacheManager,
    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    url: url,
    kind: kind,
    size: size,
    fit: kind.nominalAspect == null ? .contain : .cover,
    headers: headers,
  ).image;
  final image = ArtworkResize(
    drawn.imageProvider,
    width: pixels,
    allowUpscaling: false,
  );
  return (image: image, key: ArtworkRegistry.keyOf(image)!);
}

/// The picture of [small], which is the caller's to dispose of, or null when it
/// can't be loaded or decoded, or isn't there within [most].
///
/// It leaves the image cache as soon as it is here, and what comes after [most]
/// is not decoded.
Future<ui.Image?> decodeSmall(SmallDecode small, {Duration? most}) {
  final decoded = Completer<ui.Image?>();
  final stream = small.image.resolve(ImageConfiguration.empty);
  Timer? limit;
  late final ImageStreamListener listener;
  void end(ui.Image? image) {
    if (decoded.isCompleted) return image?.dispose();
    limit?.cancel();
    stream.removeListener(listener);
    // An artwork as narrow as this decode has the same key, and keeps it.
    ArtworkRegistry.evictUnheld(small.key);
    decoded.complete(image);
  }

  listener = ImageStreamListener(
    (frame, _) => end(frame.image),
    onError: (_, _) => end(null),
  );
  if (most != null) limit = Timer(most, () => end(null));
  stream.addListener(listener);
  return decoded.future;
}

/// The pixels of [picture], four bytes each, red, green, blue and alpha, or null where
/// the engine has none. It disposes of [picture].
Future<Uint8List?> pixelsOf(ui.Image picture) async {
  try {
    final data = await picture.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return data?.buffer.asUint8List();
  } finally {
    picture.dispose();
  }
}
