import 'dart:async' show Completer;
import 'dart:math' as math show max, min;
import 'dart:typed_data' show ByteData, Uint8List;
import 'dart:ui' as ui show ImageDescriptor, ImmutableBuffer;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;

/// The most bytes that a picture's file may have. The app's file service stops
/// a download one byte past it, and the loader reads no file that is longer.
const int kArtworkMaxBytes = 20 << 20;

/// The most pixels that a picture may have: 4,000 × 6,000 is under it, and so is
/// every size that TMDB keeps. A picture is decoded at its own size before it is
/// made as small as it is drawn, at 4 bytes a pixel: 8,000 × 8,000 take 244 MiB,
/// and can lie in a file of 243 KiB.
const int kArtworkMaxPixels = 25000000;

/// A picture of more pixels than this is decoded alone ([ArtworkTurns]): some
/// 15 MiB. The picture of a 1080p screen is half of it.
const int kArtworkFreePixels = 4000000;

/// A file of more bytes than this waits for its turn before it is read, however
/// few pixels it has: its bytes are held until the picture is decoded. Posters are
/// smaller.
const int kArtworkFreeBytes = 4 << 20;

/// A picture was refused, for its file or the picture itself is larger than any
/// that is drawn here. It never names the address, which can hold a key.
final class ArtworkTooLarge implements Exception {
  /// Its file has more than [kArtworkMaxBytes].
  const ArtworkTooLarge.bytes(int this.bytes) : pixels = null;

  /// It has more than [kArtworkMaxPixels].
  const ArtworkTooLarge.pixels(int this.pixels) : bytes = null;

  /// How long the file is, as far as it was fetched, or the server says it is.
  final int? bytes;

  /// How many pixels it has.
  final int? pixels;

  @override
  String toString() => switch (bytes) {
    final bytes? => 'ArtworkTooLarge(bytes: $bytes)',
    null => 'ArtworkTooLarge(pixels: $pixels)',
  };
}

/// A picture is not decoded, for its head doesn't say how many pixels it has, and
/// to decode it would be the only way to find out ([artworkPixelsOf]). It can be
/// one that broke off on its way, and it is no [ArtworkTooLarge].
final class ArtworkSizeUnsaid implements Exception {
  const ArtworkSizeUnsaid();

  @override
  String toString() => 'ArtworkSizeUnsaid()';
}

/// A cache manager that wants to know which pictures the loader refused. Each is
/// told once a run.
abstract interface class ArtworkRefusals {
  void artworkRefused(String url, ArtworkTooLarge why);
}

/// How many pixels the picture has whose file is [bytes], and [buffer] too, by
/// its head; null when that can't be read, and the decoder has to say what is
/// wrong with it. Nothing of the picture itself is decoded.
///
/// It throws an [ArtworkSizeUnsaid] for an AVIF or a HEIF that doesn't say it, for
/// their size is read here, and no decoder may find a larger one; and on Android
/// for a kind that the engine doesn't read itself ([_isOfTheEngine]).
Future<int?> artworkPixelsOf(Uint8List bytes, ui.ImmutableBuffer buffer) async {
  final data = ByteData.sublistView(bytes);
  if (_isBaseMedia(data)) {
    return _pixelsOfBaseMedia(data) ?? (throw const ArtworkSizeUnsaid());
  }
  if (defaultTargetPlatform == TargetPlatform.android &&
      !_isOfTheEngine(bytes)) {
    throw const ArtworkSizeUnsaid();
  }
  final ui.ImageDescriptor head;
  try {
    head = await ui.ImageDescriptor.encoded(buffer);
  } on Object {
    return null;
  }
  try {
    return head.width * head.height;
  } finally {
    head.dispose();
  }
}

/// Whether [bytes] begin like a kind whose head the engine reads: PNG, JPEG, GIF,
/// WebP, BMP, ICO, CUR and WBMP.
///
/// On Android it hands every other kind to the system, which decodes the whole
/// picture when it is only asked for its size. That is how a camera's raw file
/// gets decoded there, and no artwork is one.
bool _isOfTheEngine(Uint8List bytes) {
  bool has(List<int> letters, [int at = 0]) {
    if (bytes.length < at + letters.length) return false;
    for (var i = 0; i < letters.length; i++) {
      if (bytes[at + i] != letters[i]) return false;
    }
    return true;
  }

  return has(const [0x89, 0x50, 0x4E, 0x47]) ||
      has(const [0xFF, 0xD8, 0xFF]) ||
      has('GIF8'.codeUnits) ||
      has('RIFF'.codeUnits) && has('WEBP'.codeUnits, 8) ||
      has('BM'.codeUnits) ||
      // An icon begins with 0, 0, 1 or 2. A WBMP begins with 0, a byte of which
      // two bits are free, and its width, which isn't 0.
      bytes.length > 2 && bytes[0] == 0 && bytes[1] & 0x9F == 0 && bytes[2] > 0;
}

/// Whether [data] is an AVIF or a HEIF: boxes, of which the first is `ftyp`.
///
/// Their size is read here. On Android the engine has the system decode the whole
/// of such a picture when it is only asked for its size.
///
/// A JPEG and others can be made to have these four letters at the same place, and
/// a decoder goes by how they begin. Read as boxes they name no size, for their
/// first box is longer than the file; an icon's isn't ([_icon]).
bool _isBaseMedia(ByteData data) =>
    data.lengthInBytes >= 12 && data.getUint32(4) == _ftyp;

/// The pixels of the largest picture that the head of an AVIF or a HEIF names,
/// or null when it names none, or more boxes than are looked at. One made of tiles
/// names each tile and the whole.
///
/// The sizes are the `ispe` boxes in `meta`, `iprp`, `ipco` (ISO/IEC 23008-12).
/// [_mostBoxes] of any kind are looked at, since this runs on the UI isolate.
int? _pixelsOfBaseMedia(ByteData data) {
  if (_icon.contains(data.getUint32(0))) return null;
  int? most;
  var boxes = 0;
  void walk(int at, int end, int depth) {
    while (at + 8 <= end && boxes++ < _mostBoxes) {
      var size = data.getUint32(at);
      var inside = at + 8;
      if (size == 1 && at + 16 <= end) {
        size = data.getUint64(at + 8);
        inside = at + 16;
      }
      // 0 is a box that goes to the end, and so does one that says more than there
      // is.
      final next = size < 8 || size > end - at ? end : at + size;
      final type = data.getUint32(at + 4);
      if (depth < _wayToSizes.length) {
        // The version and the flags of `meta` come first, as they do in `ispe`.
        if (type == _wayToSizes[depth]) {
          walk(type == _meta ? inside + 4 : inside, next, depth + 1);
        }
      } else if (type == _ispe && inside + 12 <= next) {
        // A side is at most 2^31 here, for the product of two larger ones would
        // come out below 0.
        final int pixels =
            math.min<int>(data.getUint32(inside + 4), 1 << 31) *
            math.min<int>(data.getUint32(inside + 8), 1 << 31);
        most = math.max(most ?? 0, pixels);
      }
      at = next;
    }
  }

  walk(0, data.lengthInBytes, 0);
  // With boxes left that nobody looked at, a larger one can be among them.
  return boxes > _mostBoxes ? null : most;
}

const int _mostBoxes = 10000;

/// How an ICO and a CUR begin. As the length of `ftyp` it would be one of 60
/// brands, or of 124.
const Set<int> _icon = {0x100, 0x200};

const int _ftyp = 0x66747970;
const int _meta = 0x6D657461;
const int _ispe = 0x69737065;

/// `meta`, `iprp`, `ipco`.
const List<int> _wayToSizes = [_meta, 0x69707270, 0x6970636F];

/// Lets one at a time go on, in the order in which they came.
final class ArtworkTurns {
  Future<void> _last = Future<void>.value();

  /// Waits for all that came before, and gives what ends the turn. Whoever takes
  /// one ends it, whatever comes of it, for the next waits for that. To end it
  /// twice does nothing.
  Future<void Function()> take() async {
    final before = _last;
    final turn = Completer<void>();
    _last = turn.future;
    await before;
    return () {
      if (!turn.isCompleted) turn.complete();
    };
  }
}
