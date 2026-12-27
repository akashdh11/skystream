import 'dart:async' show unawaited;
import 'dart:ui' as ui show Codec, Image, ImmutableBuffer;

import 'package:flutter/foundation.dart'
    show
        DiagnosticsNode,
        DiagnosticsProperty,
        ErrorDescription,
        FlutterError,
        SynchronousFuture,
        immutable,
        mapEquals,
        objectRuntimeType;
import 'package:flutter/painting.dart'
    show
        ImageConfiguration,
        ImageDecoderCallback,
        ImageInfo,
        ImageProvider,
        ImageStreamCompleter,
        ImageStreamListener,
        PaintingBinding;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileInfo;

import 'artwork_light.dart' show softened;
import 'artwork_limits.dart';

/// An image that is the first file a [BaseCacheManager] yields for a URL.
///
/// The cache manager downloads, keeps the file on disk and refreshes it. This
/// reads the file and decodes it, and has nothing to do with the network.
///
/// It is its own key: two are the same image when they are of one class and
/// their [url]s are equal, both or neither [isSoft], their [cacheManager]s are
/// the same object and their [headers] are equal, with no headers and an empty map counted as the same
/// (1F Ruling 12), so that the image cache holds one decode for each. A
/// subclass is never the same key as its base, so one that loads differently
/// never shares its entry.
///
/// - **The first file.** `getFileStream` yields the cached file at once, even
///   when it is stale, and the refreshed one after it. The image takes the first
///   and cancels its subscription. The manager goes on refreshing the disk copy,
///   for the next time.
/// - **The first frame.** An animated source shows its first frame and no
///   other. The image decodes one frame and lets the codec go (1F Ruling 1), so
///   there is no animation to pause: an `Image` that is paused stops listening
///   to its stream, and the image cache drops a live image when its last
///   listener goes.
/// - **Failure.** A stream that fails, a stream that ends with no file and a
///   file that does not decode each end as an error of the image's stream. Used
///   on its own, the image tells the image cache to forget its key, so that the
///   next resolve asks the cache manager again. In a `ResizeImage`, as
///   `NfArtwork` has it, the cache holds the load under the `ResizeImageKey`,
///   which the image's own key is not: `ResizeImage` evicts that key itself, in a
///   microtask, when the stream reports the error (image_provider.dart:1432-1442),
///   and that is what makes the next resolve ask again.
/// - **A file that does not decode is taken out of the disk cache, once a run
///   (1F Rulings 36 and 42).** A page that was saved as an image, and a file that
///   is corrupt or partial, are no better the next time, and a cache that kept
///   them would give them to every load. The file that fails to decode, whether
///   the codec cannot be made from its bytes or its frame cannot be decoded, is
///   taken out of the cache manager (`removeFile` with the URL), and then the
///   failure is reported as it always was, so that the next load fetches again.
///   A one-off bad body is cured by that second fetch. A failed artwork fetches
///   again whenever it mounts anew or its inputs change, though, so a file that
///   the device can never decode, an AVIF before Android 12 or an SVG or a JPEG
///   XL from a plugin, would cost a download for each mount. A URL's file is
///   therefore taken out at most once a run for each cache manager, and a format
///   that cannot be read fails from the disk on every later mount, with no fetch.
///   Only a file that was read and did not decode is taken out: not a stream that
///   failed or ended with no file. A removal that fails is left alone: the
///   failure to report is the decode's, and the cache's own clean-up finds the
///   file in time.
/// - **What is too large is refused.** Anybody's repository or add-on can name a
///   picture. A file over [kArtworkMaxBytes] isn't read into memory, and one whose
///   head says more than [kArtworkMaxPixels] isn't decoded. It fails as a file
///   does that does not decode, and goes out of the disk cache the same way. For
///   the rest of the run its URL fails at once: the cache manager isn't asked for
///   it again, and a manager that is an [ArtworkRefusals] was told once.
/// - **Large ones take turns.** A picture of more than [kArtworkFreePixels] is
///   decoded once the one before it is done, for each needs its own size in
///   memory, however small it is drawn. A file of more than [kArtworkFreeBytes]
///   isn't even read before. All others wait for nobody.
/// - **Letting go.** The image cache lets go of a load that is still on when it
///   evicts the key or clears itself, as it does on memory pressure, and the
///   stream then has no listener left. It decodes nothing for such a load. A
///   frame or an error that comes after the last listener has gone is dropped,
///   and nothing is reported (1F Ruling 13). The stream is not revived: whoever
///   wants the image again resolves it again.
@immutable
class NfArtworkImage extends ImageProvider<NfArtworkImage> {
  const NfArtworkImage(
    this.url, {
    required this.cacheManager,
    this.headers,
    this.isSoft = false,
  });

  /// The URL to ask [cacheManager] for.
  final String url;

  /// The cache manager that gives the file.
  final BaseCacheManager cacheManager;

  /// Request headers for the download, such as the `Referer` a site wants.
  ///
  /// No headers and an empty map are the same key.
  final Map<String, String>? headers;

  /// Whether the frame is made so soft that only its colours and its light are
  /// left ([softened]). Where that can't be done, as while the app has no screen
  /// to draw with, the frame is shown as it is, which is only a few pixels.
  final bool isSoft;

  static const Map<String, String> _noHeaders = <String, String>{};

  @override
  Future<NfArtworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<NfArtworkImage>(this);

  @override
  ImageStreamCompleter loadImage(
    NfArtworkImage key,
    ImageDecoderCallback decode,
  ) => _FirstFrameStream(key, decode);

  /// The turns of the large pictures, whichever cache manager they come from.
  static final ArtworkTurns _turns = ArtworkTurns();

  /// What was refused in this run and why, by cache manager and URL.
  static final Expando<Map<String, ArtworkTooLarge>> _refused =
      Expando<Map<String, ArtworkTooLarge>>();

  static const int _mostRemembered = 1000;

  /// Keeps in mind that [url] was refused, takes its file out of the cache and
  /// tells the cache manager, once.
  Future<void> _refuse(ArtworkTooLarge why) async {
    final refused = _refused[cacheManager] ??= <String, ArtworkTooLarge>{};
    if (refused.containsKey(url)) return;
    if (refused.length >= _mostRemembered) refused.remove(refused.keys.first);
    refused[url] = why;
    if (cacheManager case final ArtworkRefusals manager) {
      manager.artworkRefused(url, why);
    }
    await _discardFile();
  }

  /// The URLs whose file has been taken out of each cache manager in this run
  /// (1F Ruling 42), by cache manager: a manager that is another object has a
  /// memo of its own.
  static final Expando<Set<String>> _discarded = Expando<Set<String>>();

  /// Takes the file of [url] out of [cacheManager]: it did not decode, so it is
  /// not what the next load should be given. Once a run for each cache manager:
  /// the second time the file stays, so that a body the device can never decode
  /// is not fetched at each mount of an artwork that fails with it, but read from
  /// the disk (1F Ruling 42). Whatever the removal ends in, it is no failure of
  /// the load: the one to report is the decode's.
  Future<void> _discardFile() async {
    if (!(_discarded[cacheManager] ??= <String>{}).add(url)) return;
    try {
      await cacheManager.removeFile(url);
    } catch (_) {
      // Nothing to do about it here: the cache's own clean-up finds the file in
      // time.
    }
  }

  /// The first [FileInfo] in the stream that [cacheManager] gives for [url].
  ///
  /// The loop cancels the subscription as it returns. Nothing but a [FileInfo]
  /// counts: a manager that reports download progress is waited through. A URL
  /// that was refused in this run is refused again, and the manager isn't asked.
  Future<FileInfo> _firstFile() async {
    if (_refused[cacheManager]?[url] case final why?) throw why;
    final responses = cacheManager.getFileStream(
      url,
      headers: headers,
      withProgress: false,
    );
    await for (final response in responses) {
      if (response is FileInfo) return response;
    }
    throw FlutterError(
      'The cache manager ended its stream for $url with no file',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NfArtworkImage &&
          other.runtimeType == runtimeType &&
          other.url == url &&
          other.isSoft == isSoft &&
          identical(other.cacheManager, cacheManager) &&
          mapEquals(other.headers ?? _noHeaders, headers ?? _noHeaders);

  @override
  int get hashCode => Object.hash(
    url,
    isSoft,
    identityHashCode(cacheManager),
    // Over the entries and in no order, and the same for no headers as for an
    // empty map, as `==` has it.
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in (headers ?? _noHeaders).entries)
        Object.hash(key, value),
    ]),
  );

  @override
  String toString() => '${objectRuntimeType(this, 'NfArtworkImage')}("$url")';
}

/// The stream of an [NfArtworkImage]: one frame, decoded only while something
/// listens (1F Ruling 13).
///
/// A `OneFrameImageStreamCompleter` gives its image whether or not anything
/// listens, and throws once it is disposed. A load that the image cache has let
/// go of, by an eviction or by `clear()` on memory pressure, would then decode a
/// bitmap that is thrown away at release, and on a small device that is memory
/// spent at the worst moment. This stream asks whether anything listens before
/// each step that costs something, and a load that was let go decodes nothing and
/// reports nothing.
///
/// A disposed stream has no listener, so nothing gives it a frame, and it needs
/// no handle to be held until the load is over.
class _FirstFrameStream extends ImageStreamCompleter {
  _FirstFrameStream(this._key, ImageDecoderCallback decode) {
    debugLabel = _key.url;
    unawaited(_load(decode));
  }

  final NfArtworkImage _key;

  /// Whether the load was let go, and the stream dropped what it had come to: it
  /// found no listener when a step that costs something was due. The stream is
  /// not revived, so a listener that comes after gets neither a frame nor an
  /// error.
  bool _gaveUp = false;

  /// Adds [listener]. A stream that gave up refuses it in a debug build: the
  /// listener would wait for ever, for nothing ever comes, and whoever wants the
  /// image again resolves it again. The image cache never hands out such a
  /// stream, and an artwork that lets go builds no `Image` that could listen to
  /// it, so nothing reaches this today; it turns a silent hang into a loud
  /// failure if something comes to.
  @override
  void addListener(ImageStreamListener listener) {
    assert(
      !_gaveUp,
      'This stream gave up its load when its last listener went, and gives a '
      'listener that comes after it neither a frame nor an error: resolve the '
      'image again instead.',
    );
    super.addListener(listener);
  }

  /// How often a file is asked for that is gone each time its turn has come, as
  /// one can be that is always stale.
  static const int _mostAsked = 3;

  /// Reads the first file and shows its first frame, which [decode] makes. A large
  /// picture waits for its turn on the way, and ends it whatever comes of it.
  Future<void> _load(ImageDecoderCallback decode) async {
    ui.Image? image;
    var isRead = false;
    void Function()? endTurn;
    try {
      ({ui.ImmutableBuffer buffer, int? pixels})? read;
      for (var asked = 1; read == null; asked++) {
        final (:file, :length) = await _measured();
        if (length > kArtworkFreeBytes) {
          endTurn = await NfArtworkImage._turns.take();
          if (!hasListeners) return _giveUp();
        }
        try {
          read = await _read(file);
        } catch (error) {
          if (endTurn == null ||
              asked == _mostAsked ||
              error is ArtworkTooLarge ||
              error is ArtworkSizeUnsaid) {
            rethrow;
          }
          // Its refresh can have come while it waited, and taken the file's place.
          // To ask again can be a download, for which nobody else waits.
          endTurn();
          endTurn = null;
        }
      }
      final (:buffer, :pixels) = read;
      // One whose head can't be read may be of any size.
      if (endTurn == null && (pixels == null || pixels > kArtworkFreePixels)) {
        endTurn = await NfArtworkImage._turns.take();
        if (!hasListeners) {
          buffer.dispose();
          return _giveUp();
        }
      }
      isRead = true;
      image = await _firstFrame(await decode(buffer));
    } catch (error, stack) {
      // Before the cache is waited for, which has nothing to do with the turn.
      endTurn?.call();
      if (error is ArtworkTooLarge) {
        await _key._refuse(error);
      } else if (isRead || error is ArtworkSizeUnsaid) {
        // Bytes that make no codec, or a frame that will not decode: out of the
        // cache before the failure is reported (1F Ruling 36). One that doesn't
        // say its size can be a download that broke off, and is fetched anew.
        await _key._discardFile();
      }
      return _fail(error, stack);
    } finally {
      endTurn?.call();
    }
    if (image != null && _key.isSoft && hasListeners) {
      image = await _softened(image);
    }
    // The load was let go while the codec was on its way, or while the frame was
    // being decoded: it goes unseen.
    if (image == null || !hasListeners) {
      image?.dispose();
      return _giveUp();
    }
    setImage(ImageInfo(image: image, debugLabel: _key.url));
  }

  /// The first file and its length. One that is too large is never read.
  Future<({FileInfo file, int length})> _measured() async {
    final file = await _key._firstFile();
    final length = await file.file.length();
    if (length > kArtworkMaxBytes) throw ArtworkTooLarge.bytes(length);
    return (file: file, length: length);
  }

  /// The bytes of [file], and how many pixels they make, which is null when their
  /// head can't be read. A picture that has too many is refused, and so is one that
  /// only a decoder could tell the size of ([ArtworkSizeUnsaid]).
  Future<({ui.ImmutableBuffer buffer, int? pixels})> _read(
    FileInfo file,
  ) async {
    // The bytes go through `readAsBytes` and not `ImmutableBuffer.fromFilePath`,
    // so that a file system that is not the platform's, an in-memory one in a
    // test, works too.
    final bytes = await file.file.readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final pixels = await artworkPixelsOf(bytes, buffer);
      if (pixels != null && pixels > kArtworkMaxPixels) {
        throw ArtworkTooLarge.pixels(pixels);
      }
      return (buffer: buffer, pixels: pixels);
    } catch (_) {
      buffer.dispose();
      rethrow;
    }
  }

  /// The first frame of [codec], or null when nothing listens for it any more.
  /// The codec is let go on every path.
  Future<ui.Image?> _firstFrame(ui.Codec codec) async {
    try {
      return hasListeners ? (await codec.getNextFrame()).image : null;
    } finally {
      codec.dispose();
    }
  }

  /// [image] made soft, which lets go of it, or as it is where that fails.
  static Future<ui.Image> _softened(ui.Image image) async {
    try {
      final soft = await softened(image);
      image.dispose();
      return soft;
    } on Exception {
      return image;
    }
  }

  void _giveUp() => _gaveUp = true;

  /// Ends the load in an error, for the listeners it has. A load that was let go
  /// has none: its error is no one's, and the image cache has forgotten its key,
  /// which may by now be another load's.
  void _fail(Object error, StackTrace stack) {
    if (!hasListeners) return _giveUp();
    // Used on its own, the next resolve asks the cache manager again. In a
    // `ResizeImage` the cache's key is the `ResizeImageKey`, which it evicts.
    PaintingBinding.instance.imageCache.evict(_key);
    reportError(
      context: ErrorDescription('resolving a single-frame image stream'),
      exception: error,
      stack: stack,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<String>('url', _key.url),
      ],
      silent: true,
    );
  }
}
