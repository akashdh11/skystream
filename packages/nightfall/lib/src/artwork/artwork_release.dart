import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable, protected;
import 'package:flutter/painting.dart' show ImageProvider;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart'
    show State, StatefulWidget, TickerMode, TickerModeData;

import 'artwork_registry.dart' show ArtworkRegistry, ReleasableArtwork;

/// How long artwork has to be hidden before it lets its picture go.
const Duration artworkReleaseDelay = Duration(seconds: 1);

/// What lets an artwork go of its picture while it is hidden, and has it made
/// again when it shows (spec §5.8, PF-07).
///
/// An artwork is hidden when its `TickerMode` is off. In Flutter 3.47 these set
/// it: `Overlay`, for a route under an opaque one; `Visibility` and
/// `SliverVisibility`, for a child that is hidden and kept;
/// `CupertinoTabScaffold`, for a tab that is not selected; `AnimatedCrossFade`,
/// for the child that has faded out; `Expansible`, for a closed body; `Hero`,
/// for its child while its flight is on; and `CupertinoContextMenu`, for its
/// child while the menu is open. An app sets it too: go_router does for the
/// branches of a `StatefulShellRoute.indexedStack`. A `TabBarView` sets none, and
/// a route that is see-through leaves the page under it on.
///
/// - **After a second.** A one-shot timer starts when the artwork is hidden and
///   is cancelled when it shows again, or when it unmounts. When it runs out
///   the artwork is [released]: its build shows the surface and builds no
///   `Image`, so the `Image` lets go of its stream, and after that frame the
///   image the artwork showed is evicted from the image cache, unless another
///   artwork holds it ([ArtworkRegistry.evictUnheld]).
/// - **Visible again.** [released] goes back to false and the build makes an
///   `Image` again, which resolves through the image cache: the decode is still
///   there if another artwork kept it, and is read from the disk cache and
///   decoded again if not. It never listens to the stream it let go, which gave
///   up with its last listener (1F Ruling 13).
/// - **Mounted hidden.** Nothing is shown and nothing is fetched until it shows:
///   it starts out released, with no timer, since it has no picture to let go.
/// - **Nothing decided.** An artwork that has decided on nothing (no URL, a box
///   it cannot draw in) is hidden with no timer, for the same reason, so a
///   covering route asks it for no frame (plan 3C, Task 3C-8).
/// - **A decision while hidden.** A new decision waits until the artwork shows
///   (1F Ruling 23). One that is hidden, and inside its second, lets go at once
///   when it is told of the decision, [artworkDecided]: it builds no `Image` and
///   fetches nothing, and resolves the new decision when it shows, as an artwork
///   that was mounted hidden does. A hidden artwork has no use for a fetch, and
///   one whose second was spent would not be released again. A decision that is
///   dropped while it is hidden (no URL, an empty box) lets go the same way: its
///   timer is cancelled, even one armed in the same build, and the key it showed
///   is evicted after that frame, so it asks for no frame later and leaves no
///   decode behind (plan 3C, Ruling 3C-56). One dropped while the artwork is
///   visible leaves its key in the cache for a quick re-show, with the hold on
///   it dropped.
/// - **Failed.** An artwork that shows its failed placeholder is never released
///   ([artworkFailed], 1F Ruling 22). It holds no decoded image, so a release
///   frees nothing, and a re-resolve would ask for its URL again each time its
///   page is uncovered. It fetches again only when its inputs change, which is a
///   new decision, or when it mounts anew.
/// - **Holders.** An artwork holds the key of its decision from the moment it
///   decides until it lets go: while it is visible, and while it is hidden and
///   inside its second (1F Ruling 24). A copy that is hidden later than another
///   keeps the key until its own release, so the first copy's release evicts
///   nothing from under it. A failed artwork holds none: it shows nothing, and is
///   never released, so its hold would last as long as it lives.
/// - **A box change.** When a decision moves to another key for the same URL,
///   the key it left is evicted after that frame, unless another artwork holds
///   it. A load that is still on its way is then dropped before it decodes. A new
///   URL and an unmount leave their key in the cache (1F Ruling 18).
/// - **What a release frees (1F Ruling 25).** The image cache's entry, every
///   Dart handle on the decoded image, and any load that is still on its way. It
///   does not free the native pixels of what a covered page last painted:
///   Flutter does not paint a route under an opaque one, nor a branch that is
///   hidden, and the repaint boundaries there keep their detached layers,
///   pictures included, until they paint again (rendering/object.dart
///   `_skippedPaintingOnLayer`). Player finding PF-34, and 1J, which measures
///   native graphics memory, take that further.
///
/// The state tells the mixin what it decided, [artworkDecided], and whether it
/// has failed, [artworkFailed], and builds the surface while it is [released].
mixin ArtworkRelease<T extends StatefulWidget> on State<T>
    implements ReleasableArtwork {
  /// What the ticker mode of the artwork says, as it was last read.
  ValueListenable<TickerModeData>? _tickerMode;

  /// Whether the artwork's tickers are off: it is under a route that covers it,
  /// or in a part of the tree that is not showing.
  bool _hidden = false;

  /// Whether the artwork has let its picture go.
  bool _released = false;

  /// The timer that releases the artwork, while it is hidden and has not been.
  Timer? _timer;

  /// The key of the image cache that the artwork's decision is on, or null when
  /// it has decided on nothing.
  Object? _key;

  /// The key that the registry counts this artwork a holder of: the decision's,
  /// until the artwork lets go.
  Object? _held;

  /// Whether the artwork has let its picture go. Its build shows the surface,
  /// builds no `Image`, and keeps its box.
  bool get released => _released;

  /// Called as the artwork lets its picture go, before it builds its surface:
  /// forget what ties it to the picture that is leaving, so that the picture
  /// that comes when it shows again is made as a new one.
  @protected
  void artworkReleased();

  /// Whether the artwork shows its failed placeholder. It holds no decoded
  /// image, so it is never released (1F Ruling 22), and it holds no key.
  @protected
  bool get artworkFailed;

  /// Tells the mixin that the artwork has taken in a failure: it holds no key
  /// from then on, since it shows nothing, and a decision that replaces the
  /// failure holds its own key as [artworkDecided] tells it.
  @protected
  void artworkFailureTaken() => _syncHolder();

  /// Tells the mixin what the artwork decided on: [picture] is the provider it
  /// shows, or null when it shows nothing. [sameUrl] is whether the artwork is
  /// still on the URL that the last decision was for, as when its box moved to
  /// another step of the ladder; the key that it left is then evicted after
  /// this frame.
  ///
  /// A decision with a provider, made while the artwork is hidden, makes it let
  /// go at once (1F Ruling 23), and so does a decision that is dropped while it
  /// is hidden ([picture] is null), which cancels its timer too (plan 3C, Ruling
  /// 3C-56). This runs in the build or the layout that makes the surface, so the
  /// artwork asks for no rebuild. A decision dropped while the artwork is
  /// visible does not: the artwork stops holding the key, and the key stays in
  /// the cache for a quick re-show.
  @protected
  void artworkDecided(ImageProvider<Object>? picture, {required bool sameUrl}) {
    final left = _key;
    final key = picture == null ? null : ArtworkRegistry.keyOf(picture);
    assert(
      picture == null || key != null,
      'No image-cache key for $picture: it has to give its key at once, or the '
      'artwork can neither hold the image nor let it go.',
    );
    _key = key;
    // Hidden, a decision that changes lets go at once of what the artwork
    // showed: a new one waits until the artwork shows (1F Ruling 23), and a
    // dropped one has nothing to show (plan 3C, Ruling 3C-56). Either way the
    // timer has no work left, which an artwork hidden and dropped in one build
    // armed first, as its `TickerMode` tells it before it is updated. The key
    // it showed is evicted after this frame, unless another artwork holds it.
    if (_hidden && (picture != null || left != null)) {
      _timer?.cancel();
      _timer = null;
      if (!_released) _letGo(left);
      return;
    }
    _syncHolder();
    if (sameUrl && left != null && left != key) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => ArtworkRegistry.evictUnheld(left),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    ArtworkRegistry.attach(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readMode();
  }

  @override
  void activate() {
    super.activate();
    _readMode();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _tickerMode?.removeListener(_tickerModeChanged);
    _tickerMode = null;
    final held = _held;
    if (held != null) ArtworkRegistry.drop(held);
    _held = null;
    ArtworkRegistry.detach(this);
    super.dispose();
  }

  @override
  void releaseIfHidden() {
    if (!_hidden || _released) return;
    _timer?.cancel();
    _release();
  }

  /// Reads the notifier of the artwork's ticker mode, and takes it up when it is
  /// not the one the artwork listens to.
  ///
  /// Reading the notifier makes no dependency, so a change of mode does not
  /// reach [didChangeDependencies], and nor does a move to another place in the
  /// tree, for an element that has no dependency. An expanding artwork is one: it
  /// reads what it needs inside its `LayoutBuilder`. So the mode is read where
  /// the state is told of a move as well, [activate], as the framework's own
  /// tickers do.
  void _readMode() {
    final notifier = TickerMode.getValuesNotifier(context);
    if (identical(notifier, _tickerMode)) return;
    final first = _tickerMode == null;
    _tickerMode?.removeListener(_tickerModeChanged);
    _tickerMode = notifier..addListener(_tickerModeChanged);
    final hidden = !notifier.value.enabled;
    if (first) {
      // Mounted hidden: there is no picture to let go, and none is made until
      // it shows.
      _hidden = hidden;
      _released = hidden;
    } else {
      _setHidden(hidden);
    }
  }

  void _tickerModeChanged() {
    if (mounted) _setHidden(!_tickerMode!.value.enabled);
  }

  void _setHidden(bool hidden) {
    if (hidden == _hidden) return;
    _hidden = hidden;
    if (hidden) {
      // An artwork that has decided on nothing shows no picture and has none
      // to let go: a release would only build it again, for a frame of nothing
      // (plan 3C, Task 3C-8). A decision that comes while it is hidden lets go
      // at once, in [artworkDecided].
      if (_key != null) _timer = Timer(artworkReleaseDelay, _release);
    } else {
      _timer?.cancel();
      _timer = null;
      if (_released) {
        // The build makes its `Image` again. A mode that turns on is told in the
        // middle of a build, to an artwork below the one that is being built,
        // which the framework builds in the same pass.
        setState(() => _released = false);
        _syncHolder();
      }
    }
  }

  /// The second is over, or the registry says so: the artwork lets go, unless it
  /// has failed.
  void _release() {
    _timer = null;
    if (!mounted || !_hidden || _released || artworkFailed) return;
    setState(() => _letGo(_key));
  }

  /// The artwork lets go of what it showed, [shown]: it is released, it stops
  /// holding the key, and after the frame that builds the surface in place of
  /// the `Image`, which lets go of its stream, the key is evicted unless another
  /// artwork holds it.
  void _letGo(Object? shown) {
    _released = true;
    artworkReleased();
    _syncHolder();
    if (shown != null) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => ArtworkRegistry.evictUnheld(shown),
      );
    }
  }

  /// Has the registry count the artwork a holder of its decision's key until it
  /// lets go or fails, and of no key after, or when it has decided on nothing.
  void _syncHolder() {
    final key = (_released || artworkFailed) ? null : _key;
    if (key == _held) return;
    final left = _held;
    if (left != null) ArtworkRegistry.drop(left);
    if (key != null) ArtworkRegistry.hold(key);
    _held = key;
  }
}
