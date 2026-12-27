import 'dart:async' show unawaited;

import 'package:flutter/painting.dart' show PaintingBinding;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show MissingPluginException, SystemChannels;
import 'package:flutter/widgets.dart' show WidgetsBindingObserver;

import 'artwork_registry.dart' show ArtworkRegistry;

/// How much memory the app lets decoded images take (spec §5.8, perf-03 #4).
///
/// The kit decides no figure: the app sizes the caches to the device's RAM and
/// hands the numbers to [configure], once, before its first frame.
abstract final class ArtworkMemoryPolicy {
  /// Sizes Flutter's image cache, and can cap Skia's GPU resource cache.
  ///
  /// - **The image cache.** [maxBytes] and [maxEntries] are the two limits of
  ///   `ImageCache`, which keeps the decoded images that nothing shows, for a
  ///   rail that is scrolled back. A limit that is lower than what the cache
  ///   holds evicts the least recently used entries at once.
  /// - **Skia's GPU resource cache.** When [gpuResourceCacheBytes] is given, it
  ///   is sent to the engine as `Skia.setResourceCacheMaxBytes` over
  ///   `SystemChannels.skia`: the most that the cache may hold. Only the Skia
  ///   backend applies it (Android API < 29); without the argument nothing is
  ///   sent.
  ///
  /// It returns at once, and does not wait for the engine's answer to the Skia
  /// call. A platform that has no handler for that channel answers with a
  /// `MissingPluginException`, which is ignored, and any other error of the
  /// channel is not: it is reported where an uncaught error is.
  static void configure({
    required int maxBytes,
    int maxEntries = 300,
    int? gpuResourceCacheBytes,
  }) {
    PaintingBinding.instance.imageCache
      ..maximumSizeBytes = maxBytes
      ..maximumSize = maxEntries;
    if (gpuResourceCacheBytes != null) {
      unawaited(_capGpuResourceCache(gpuResourceCacheBytes));
    }
  }

  /// Frees the decoded images that nothing shows (1F Ruling 33): the entries
  /// that the image cache keeps for artwork that is gone, for a rail that is
  /// scrolled back, and for the pictures of pages that no longer draw. It has
  /// two callers:
  /// - 1G calls it when the player comes on top, so that the browse images are
  ///   freed before playback (spec §5.8);
  /// - the app's shell calls it as a tab switch is built, before the new tab
  ///   resolves its art, so that the old tab's decodes leave by the end of that
  ///   frame (plan 3B, Ruling 3B-20).
  ///
  /// It is `imageCache.clear()`, and then a frame. The clear drops the cache's
  /// own hold on every decoded image, and on every load on its way. What an
  /// artwork shows stays live: the `Image` that shows it holds its own handle, so
  /// the picture keeps painting, and what the cache drops of it is only its
  /// place in the cache. It does not make the cache forget live images
  /// (`clearLiveImages()`), and it does not release hidden artwork: that is what
  /// memory pressure does ([ArtworkMemoryPressureObserver]). A page that the
  /// player covers lets go of its artwork when its second is over.
  ///
  /// The frame comes because the image cache lets go of each entry it drops in a
  /// callback after the next frame, so without one nothing is freed until
  /// something draws, which a page under the player does not. It is
  /// `ensureVisualUpdate()` while frames are enabled and a forced one while they
  /// are off, as the pressure observer asks for it (1F Ruling 27).
  ///
  /// It does not free the pixels that a covered page last painted: Flutter does
  /// not paint a route under an opaque one, and the repaint boundaries there
  /// keep the layers they last painted, pictures included, until they paint
  /// again. That is player finding PF-34.
  static void trimUnshown() {
    PaintingBinding.instance.imageCache.clear();
    _askForFrame();
  }

  /// Asks the engine to cap its GPU resource cache at [bytes].
  static Future<void> _capGpuResourceCache(int bytes) async {
    try {
      await SystemChannels.skia.invokeMethod<void>(
        'Skia.setResourceCacheMaxBytes',
        bytes,
      );
    } on MissingPluginException {
      // A platform without a handler for the channel, which answers with
      // nothing: there is no resource cache there to cap, and that is no
      // fault. It is the one exception that is expected; any other is a real
      // fault of the channel, and is left alone to be reported.
    }
  }
}

/// What the kit does when the system runs short of memory (spec §5.8, perf-03
/// #4): the artwork that is hidden lets its picture go at once, the image cache
/// is emptied, and a frame is asked for so that both take effect.
///
/// It does not register itself. 1G's `MemoryPressureBus` is the app's one
/// observer of memory pressure and calls [didHaveMemoryPressure]. Were it added
/// to the binding too, Flutter's own response would run first, since the binding
/// clears the image cache before it tells its observers, and this would add what
/// that does not do: the release, the live images and the frame.
///
/// [didHaveMemoryPressure] does these things, in this order:
///
/// 1. **Release.** Every hidden `NfArtwork` lets its picture go now, as if the
///    second that it waits for had passed ([ArtworkRegistry.releaseNow]), and
///    its `Image` leaves in the next frame. A visible artwork keeps its picture,
///    and a failed one has none to let go. It is made first, as specified: both
///    orders end in the same cache, and only the moment at which the registry
///    asks artwork to let go shows which one ran.
/// 2. **Clear.** `imageCache.clear()` drops the cache's own entry for every
///    decoded image it keeps, those that visible artwork shows too, and its hold
///    on every load that is on its way. Only the pixels of what nothing shows are
///    freed: an `Image` that shows a picture holds a handle of its own, and keeps
///    painting it. A load that an artwork waits for still lands, is painted, and
///    is not cached; one that nothing waits for decodes nothing (1F Ruling 13).
/// 3. **Live images.** `clearLiveImages()` makes the cache forget the images it
///    tracks as live, those that visible artwork shows included: they stay with
///    the `Image`s that hold them, and a picture that is resolved again is read
///    from the disk cache and decoded again.
/// 4. **Frame.** It asks for one frame (1F Ruling 27): `ensureVisualUpdate()`
///    while frames are enabled, and `scheduleForcedFrame()` while they are off,
///    as they are when the app is hidden or paused. The image cache lets go of
///    each entry that it drops in a callback after the next frame, and a
///    released artwork lets go of its `Image` in its next build, so without a
///    frame a warning that comes in the background would free nothing until the
///    app came back. `ensureVisualUpdate()` adds no frame to one that is being
///    drawn, whose end runs the callbacks. A call from inside a build is not
///    supported all the same, while hidden artwork exists: the release of it is a
///    `setState`, which Flutter refuses during a build.
///
/// **What it frees, and what it does not (1F Ruling 25).** It frees the cache's
/// entries and, once the frame has passed, every Dart handle on the pictures of
/// the artwork that let go. It does not free the pixels that are still held:
///
/// - the pixels that visible artwork shows, which its own `Image` holds, and
///   which it keeps painting;
/// - the pixels that a covered page last painted: Flutter does not paint a route
///   under an opaque one, and the repaint boundaries there keep the layers that
///   they last painted, pictures included, until they paint again.
///
/// Memory pressure clears the image cache, not a covered page's retained
/// pictures. Player finding PF-34, and 1J, which measures native graphics
/// memory, take that further.
class ArtworkMemoryPressureObserver with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() {
    ArtworkRegistry.releaseNow();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    _askForFrame();
  }
}

/// Asks for one frame, forced while frames are off (1F Ruling 27): the image
/// cache lets go of each entry that it drops in a callback after the next frame,
/// and a released artwork lets go of its `Image` in its next build.
void _askForFrame() {
  final scheduler = SchedulerBinding.instance;
  if (scheduler.framesEnabled) {
    scheduler.ensureVisualUpdate();
  } else {
    scheduler.scheduleForcedFrame();
  }
}
