import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart'
    show ImageConfiguration, ImageProvider, PaintingBinding;
import 'package:flutter/scheduler.dart' show SchedulerBinding;

/// An artwork that [ArtworkRegistry] can ask to let its picture go.
abstract interface class ReleasableArtwork {
  /// Lets the picture go now, as if the second that a hidden artwork waits for
  /// had passed. A visible artwork keeps its picture and does nothing, and so
  /// does a failed one, which has none.
  void releaseIfHidden();
}

/// The artwork on screen, as releasing hidden artwork needs to know it (spec
/// §5.8, PF-07).
///
/// It is the kit's own: the barrel does not export it, so that the memory
/// policy that comes after it (`artwork_memory.dart`) can reach it from the
/// artwork folder (1F Ruling 3).
///
/// - **The artwork.** Every mounted `NfArtwork` is listed, so that
///   [releaseNow] can reach the hidden ones.
/// - **The holders of a key.** The image cache's own `live` cannot say that a
///   picture is shown: under Reduce Motion a visible `Image` stops listening to
///   its stream after its first frame, and the image cache drops a live image
///   when its last listener goes (1F Ruling 2). So the registry counts, for each
///   image key, the artwork that shows it and has not let it go: the visible
///   ones, and the hidden ones that are still inside their second (1F Ruling
///   24). A copy that is hidden later than another keeps the key until its own
///   release, so the first copy's release evicts nothing from under it. A failed
///   artwork holds none: it shows nothing, and is never released, so a hold of
///   its would last as long as it lives. [evictUnheld] never evicts a key that
///   has a holder, and says why it does not read `live` at all.
abstract final class ArtworkRegistry {
  static final Set<ReleasableArtwork> _artwork = <ReleasableArtwork>{};

  /// How many artworks hold each key, never 0: a key with none is not in the
  /// map.
  static final Map<Object, int> _holders = <Object, int>{};

  /// Lists [artwork], which is mounted.
  static void attach(ReleasableArtwork artwork) => _artwork.add(artwork);

  /// Takes [artwork] off the list, which it has been put on, as it unmounts.
  static void detach(ReleasableArtwork artwork) => _artwork.remove(artwork);

  /// How many artworks are listed: the ones that are mounted. For a test that
  /// the list does not hold on to the ones that are not.
  @visibleForTesting
  static int get attachedCount => _artwork.length;

  /// Counts one more artwork that holds [key]: one that shows it and has not
  /// let it go.
  static void hold(Object key) =>
      _holders.update(key, (held) => held + 1, ifAbsent: () => 1);

  /// Counts one artwork less that holds [key].
  static void drop(Object key) {
    final held = (_holders[key] ?? 0) - 1;
    if (held > 0) {
      _holders[key] = held;
    } else {
      _holders.remove(key);
    }
  }

  /// How many artworks hold [key].
  static int holderCount(Object key) => _holders[key] ?? 0;

  /// Lets every hidden artwork go of its picture at once, as if its second had
  /// passed. A visible artwork keeps its picture.
  ///
  /// The memory-pressure observer calls it before it clears the image cache, so
  /// that what the cache lets go of is not held by a hidden artwork's picture
  /// too.
  static void releaseNow() {
    // A copy: an artwork does not leave the list while it lets go, but this
    // does not depend on it.
    for (final artwork in List<ReleasableArtwork>.of(_artwork)) {
      artwork.releaseIfHidden();
    }
  }

  /// Whether the image cache tracks the key of [provider]: the image is loading,
  /// or it has decoded, or something listens to it.
  ///
  /// A real failure is not tracked by the time an `Image` shows it: `ResizeImage`
  /// evicts its own key in a microtask when its stream reports an error
  /// (image_provider.dart:1432-1442). So an error that an `Image` shows while the
  /// key of its current provider is still tracked is an earlier provider's, kept
  /// across the change (image.dart:1205-1230) (1F Ruling 26).
  static bool cacheTracks(ImageProvider<Object> provider) {
    final key = keyOf(provider);
    return key != null &&
        PaintingBinding.instance.imageCache.statusForKey(key).tracked;
  }

  /// The key that the image cache holds [provider]'s image under, which an
  /// `Image` of it resolves: artwork's providers give it at once. Null if one
  /// ever gave it late.
  static Object? keyOf(ImageProvider<Object> provider) {
    Object? key;
    provider.obtainKey(ImageConfiguration.empty).then<void>((found) {
      key = found;
    });
    return key;
  }

  /// Evicts [key] from the image cache, unless an artwork holds it: one that is
  /// visible, or hidden and inside its second (1F Ruling 24). Called after the
  /// frame in which an artwork stopped showing the key.
  ///
  /// The count of holders is the only thing asked, and not whether the image
  /// cache calls the key `live`, since `live` says nothing of what is shown, in
  /// both directions:
  ///
  /// - A visible `Image` under Reduce Motion stops listening after its first
  ///   frame, and its key is not live (1F Ruling 2).
  /// - A paused `Image`, one under a `TickerMode` that is off or under Reduce
  ///   Motion, resolves its provider again when its mode changes, and the image
  ///   cache then tracks the key as live without anything listening to it.
  ///   Nothing removes that entry, since it is removed when the last listener
  ///   goes. A key that was live for that reason would never be evicted, and
  ///   artwork that is covered under Reduce Motion would never let go.
  /// - A key that is still loading is always live, through the listener that the
  ///   image cache puts on it for itself, and that load is the one to drop.
  ///
  /// Only `NfArtwork` shows artwork, so a listener of another kind has nothing
  /// to lose but its cached image, which it decodes again.
  ///
  /// `evict` drops a load that is still on its way together with the cache's
  /// listener on it, and the stream decodes nothing once nobody listens (1F
  /// Ruling 13). It also removes a live entry, which holds the stream and its
  /// decoded image until it is removed.
  ///
  /// The eviction asks for a frame, and that is all the request does. The image
  /// cache disposes an evicted entry's keep-alive handle in a callback after the
  /// next frame, and a callback after a frame asks for none, so a covered page,
  /// or a player over it, may draw no frame of its own for a long time. A frame
  /// lets the image cache dispose the handle (1F Ruling 21).
  static void evictUnheld(Object key) {
    if (holderCount(key) > 0) return;
    if (PaintingBinding.instance.imageCache.evict(key)) {
      SchedulerBinding.instance.ensureVisualUpdate();
    }
  }
}
