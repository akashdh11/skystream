import 'dart:ui'
    as ui
    show
        Codec,
        FrameInfo,
        ImageDescriptor,
        ImmutableBuffer,
        TargetImageSizeCallback;

import 'package:flutter/painting.dart'
    show
        ImageDecoderCallback,
        ImageStreamCompleter,
        PaintingBinding,
        ResizeImage,
        ResizeImageKey;

/// A [ResizeImage] that keeps nothing of its decoder once its codec is let go of.
///
/// Flutter leaves the decoder to Dart's next collection, and a page at rest brings
/// none. That of a progressive JPEG holds the whole picture until then, however
/// small it is drawn: 12.5 MB for one of 1920 by 1080, which a title's page on a TV
/// had on top for as long as it was open, and for a while after.
class ArtworkResize extends ResizeImage {
  const ArtworkResize(
    super.imageProvider, {
    super.width,
    super.height,
    super.policy,
    super.allowUpscaling,
  });

  @override
  ImageStreamCompleter loadImage(
    ResizeImageKey key,
    ImageDecoderCallback decode,
  ) => super.loadImage(
    key,
    // Another one than Flutter's is a test's, or a binding's of its own.
    decode == PaintingBinding.instance.instantiateImageCodecWithSize
        ? decodeAndLetGo
        : decode,
  );
}

/// Flutter's `instantiateImageCodecWithSize`, with a codec whose `dispose` lets go
/// of the decoder too. It is to be called once no frame is on its way any more, as
/// `NfArtworkImage` does. The [buffer] is let go of here, whatever comes of it.
Future<ui.Codec> decodeAndLetGo(
  ui.ImmutableBuffer buffer, {
  ui.TargetImageSizeCallback? getTargetSize,
}) async {
  final ui.ImageDescriptor decoder;
  try {
    decoder = await ui.ImageDescriptor.encoded(buffer);
  } finally {
    buffer.dispose();
  }
  try {
    final size = getTargetSize?.call(decoder.width, decoder.height);
    final codec = await decoder.instantiateCodec(
      targetWidth: size?.width,
      targetHeight: size?.height,
    );
    return _WithDecoder(codec, decoder);
  } on Object {
    decoder.dispose();
    rethrow;
  }
}

class _WithDecoder implements ui.Codec {
  _WithDecoder(this._codec, this._decoder);

  final ui.Codec _codec;
  final ui.ImageDescriptor _decoder;

  @override
  int get frameCount => _codec.frameCount;

  @override
  int get repetitionCount => _codec.repetitionCount;

  @override
  Future<ui.FrameInfo> getNextFrame() => _codec.getNextFrame();

  @override
  void dispose() {
    _codec.dispose();
    _decoder.dispose();
  }
}
