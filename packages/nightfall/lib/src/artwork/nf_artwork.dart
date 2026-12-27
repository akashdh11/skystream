import 'dart:async' show unawaited;

import 'package:flutter/animation.dart'
    show AnimationBehavior, AnimationController;
import 'package:flutter/foundation.dart'
    show VoidCallback, immutable, kReleaseMode, mapEquals;
import 'package:flutter/painting.dart'
    show Alignment, AlignmentGeometry, BoxFit, ResizeImage, Size;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        CustomPaint,
        ExcludeSemantics,
        IconData,
        Image,
        LayoutBuilder,
        MediaQuery,
        Scrollable,
        Semantics,
        SingleTickerProviderStateMixin,
        SizedBox,
        Stack,
        StackFit,
        State,
        StatefulWidget,
        ValueChanged,
        ValueKey,
        Widget;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;

import '../kit/icons/nf_icons.dart' show NfIcons;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_tinted_ground.dart' show NfTintedGround;
import '../tokens/nf_tokens.dart' show NfContext;
import 'artwork_box_checks.dart' show ArtworkBoxChecks, DecidedBox;
import 'artwork_kind.dart' show ArtworkKind, ArtworkUrlResolver;
import 'artwork_placeholders.dart'
    show
        ArtworkSurfacePainter,
        artworkFailedPlaceholder,
        artworkNoUrlPlaceholder,
        artworkSurface;
import 'artwork_provider.dart'
    show
        buildArtworkProvider,
        hasArtworkToFetch,
        hasArtworkUrl,
        isDrawableArtworkBox;
import 'artwork_registry.dart' show ArtworkRegistry;
import 'artwork_release.dart' show ArtworkRelease;
import 'decode_audit.dart'
    show
        ArtworkDecodeAudit,
        ArtworkDecodeRecord,
        pictureOfFrame,
        recordArtworkDecode;
import 'decode_target.dart' show ArtworkDecodeTarget;
import 'nf_artwork_image.dart' show NfArtworkImage;
import 'nf_artwork_scope.dart' show NfArtworkScope;

/// A network image, shown the way the whole app shows one: decoded at the size
/// it is drawn at, faded in once, and held in a static placeholder until then
/// (spec §5.8). It is the only widget that shows a network image.
///
/// Its box is [width] by [height], or, as [NfArtwork.expand], whatever box its
/// parent gives it. What it fetches is decided by its [kind], the box, the
/// device pixel ratio and its [fit], and by the app's `NfArtworkScope`: the
/// scope's resolver names the rendition of [url] that fits, and its cache
/// manager fetches and keeps the file. The kit knows no image host.
///
/// ## Decode
///
/// The picture is decoded by a `ResizeImage`, never larger than it is drawn
/// (`allowUpscaling: false`), as `artworkDecodeTarget` says: the widths it
/// gives are already on the ladder that a box that is resized climbs, so a box
/// that grows from 300 dp to 330 dp decodes three times and not thirty. A TV
/// draws in native dp, so the device pixel ratio is the device's own.
///
/// The target, the resolved URL and the provider are made when the box, the
/// URL, the kind, the fit, the headers, the scope, the pixel ratio or the
/// [decodeScale] change, and never by a build. The same provider serves a box
/// that moves within one step of the ladder, so the `Image` keeps its stream.
/// `precacheArtwork` makes its provider in the same place, so the next hero
/// slide, once it is precached, is in the image cache under the key this
/// artwork asks for.
///
/// A [decodeScale] below 1 decodes the picture at that fraction of the width
/// it is drawn at, every length on the ladder, and draws it across the box
/// all the same (plan 3E's lever 2, Ruling 3E-24): a hero's backdrops under its
/// scrim, on a phone, a tablet and TV-low. It asks the resolver for that
/// fraction of the drawn width too, so nothing is downloaded that the decode
/// throws away (plan 3S, decision 8).
///
/// An animated source shows its first frame only: the provider decodes one
/// frame and lets the codec go (1F Ruling 1).
///
/// ## Placeholders
///
/// They animate nothing, so an artwork at rest asks for no frame.
///
/// - **Loading**: the surface, `#141414`, which is still while it waits. It
///   leaves with the fade: while the picture fades in it is drawn at one minus
///   the fade, with no layer and nothing built for a frame, and once the fade is
///   over nothing is painted under the picture. A picture that shows at once, a
///   decode in the memory cache or a URL that was shown before, never has it
///   under it, and nor does a picture that replaces another of the same URL. A
///   new [url] brings it back until its own picture has faded in (1F Ruling 16),
///   and so does a decision of the same URL that replaces a failure. **A logo
///   has none** ([ArtworkKind.logo]): it lies on its title's backdrop, where a
///   grey box looks broken, so its box is empty until the logo fades in, and
///   again while it is hidden and let go (plan 3S, Task 3S-1a).
/// - **A box that cannot be drawn in**: the surface, whole.
/// - **No URL**: the surface and, when there is a [fallbackTitle], the title in
///   capitals, bold, in the secondary text colour, in up to three lines.
/// - **Failed**: the surface with [failedIcon], the image-off glyph unless it is
///   given, at white 32 %, 32 dp and 24 dp on a TV, less in a box that takes
///   less, and, in a box 70 dp high or more, the title in up to two lines under
///   it; the surface alone without [marksFailure]. The surface of these two is
///   their content, and stays. A failed artwork keeps it, hidden or not, and
///   fetches again only when its inputs change or it mounts anew (1F Ruling
///   22).
///
/// ## Fade
///
/// A picture fades in over 120 ms the first time this artwork shows one, and a
/// decode that is already in the memory cache shows at once. The same URL never
/// fades again: not when the box changes and the picture is decoded again, and
/// not when the box goes empty and comes back. A new [url] is a first decode
/// again. Reduce Motion keeps the fade: it is a fade, and no movement.
///
/// ## Release
///
/// Artwork that is hidden for a second lets its picture go (spec §5.8, PF-07).
/// It is hidden when its `TickerMode` is off, as it is under a route that an
/// opaque one covers (`Overlay`), in a tab of a `CupertinoTabScaffold` that is
/// not selected, in a branch of go_router's `StatefulShellRoute.indexedStack`
/// that is not showing, or in a `Visibility` that hides and keeps its child. A
/// `TabBarView` sets none. The artwork shows the surface in its box and builds no
/// `Image`, and after that frame the decoded image leaves the image cache,
/// unless another artwork holds it: a visible one, or one that is hidden and
/// still inside its second. When it is visible again the picture is read from
/// the disk cache and decoded anew, and it does not fade: the URL was shown.
/// Artwork that is mounted hidden fetches nothing until it shows, and a new
/// decision made while it is hidden waits until it shows (1F Ruling 23). A
/// decision that is dropped while it is hidden (no URL, an empty box) lets go
/// at once too, and its key leaves the image cache after that frame, with no
/// frame asked for later (plan 3C, Ruling 3C-56). An artwork that has decided
/// on nothing is hidden with nothing to let go, and asks for no frame. A
/// failed artwork is never released: it holds no image, and it fetches again
/// only when its inputs change or it mounts anew (1F Ruling 22). A route that is
/// see-through leaves the page under it visible, and releases nothing.
///
/// A release frees the image cache's entry, every Dart handle on the decoded
/// image and any load that is still on its way. It does not free the native
/// pixels of what a covered page last painted: Flutter does not paint that page,
/// and keeps its last picture until it paints again (1F Ruling 25).
///
/// A box that moves to another step of the ladder, for the same URL, evicts the
/// decode it left in the same way, which also drops a load that is still on its
/// way before it decodes. A new URL, and an unmount, leave theirs in the cache,
/// for a rail that is scrolled back (1F Ruling 18).
///
/// ## Boxes that cannot be drawn, and slots that force a size
///
/// A box with an empty side, or with a side that has no end, shows the surface
/// and fetches nothing. A box with no end is the caller's mistake, and in a
/// debug build it is reported once, through `FlutterError.reportError`:
/// [NfArtwork.expand] reads its box from its constraints, and a `Row`, a
/// `Column` or a scrollable gives it none along its main axis. The artwork then
/// takes no size along that side.
///
/// A fixed-size artwork decides from the size it is given, as `Image`'s
/// `cacheWidth` does, and a parent that forces another size on it, as tight
/// constraints do, gets a decode made for the declared one: soft, or larger than
/// the picture needs, and the audit records the declared box. A debug build
/// checks after layout and, when the size it was laid out at decodes differently
/// (another width, height or policy of `artworkDecodeTarget`; the width the
/// resolver is asked for is left out), reports it once, through
/// `FlutterError.reportError` (1F Ruling 15).
///
/// ## Semantics
///
/// With a [semanticLabel] the artwork is an image of that name, and whatever it
/// shows, picture, placeholder or title, is hidden under it. Without one it is
/// hidden: the card that holds it names it.
class NfArtwork extends StatefulWidget {
  /// Artwork of [kind] drawn in a box [width] by [height] dp, which shows the
  /// picture at [url], or a placeholder for it.
  ///
  /// The picture is decoded for this size. A parent that forces another size on
  /// it, as tight constraints do, makes it draw at that size from a decode made
  /// for this one, and a debug build reports it. [NfArtwork.expand] is for the
  /// slots that size the artwork.
  const NfArtwork({
    super.key,
    required this.url,
    required this.kind,
    required double this.width,
    required double this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.fallbackTitle,
    this.failedIcon = NfIcons.imageOff,
    this.headers,
    this.decodeScale = 1,
    this.marksFailure = true,
    this.onFailed,
    this.onPicture,
    this.onShape,
  }) : assert(
         decodeScale > 0 && decodeScale <= 1,
         'a decode scale is a fraction of the drawn width: above 0, 1 at most',
       ),
       decodeFor = null;

  /// Artwork of [kind] that fills the box its parent gives it, as
  /// `SizedBox.expand` does, which shows the picture at [url], or a placeholder
  /// for it.
  ///
  /// Its box has to be bounded along both axes: a `Row` and a `Column` do not
  /// bound their children along their main axis, so give it an `Expanded`, a
  /// `SizedBox` or an `AspectRatio`.
  const NfArtwork.expand({
    super.key,
    required this.url,
    required this.kind,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.fallbackTitle,
    this.failedIcon = NfIcons.imageOff,
    this.headers,
    this.decodeScale = 1,
    this.decodeFor,
    this.marksFailure = true,
    this.onFailed,
    this.onPicture,
    this.onShape,
  }) : assert(
         decodeScale > 0 && decodeScale <= 1,
         'a decode scale is a fraction of the drawn width: above 0, 1 at most',
       ),
       width = null,
       height = null;

  /// The picture's URL, as the app has it: the scope's resolver turns it into
  /// the URL to fetch. Null, or empty, when there is none.
  final String? url;

  /// What the artwork is, which fixes the shape of its usual source and the
  /// sizes its URL can be asked for.
  final ArtworkKind kind;

  /// How wide the box is, in dp, or null for [NfArtwork.expand], which takes
  /// the width it is given.
  final double? width;

  /// How high the box is, in dp, or null for [NfArtwork.expand], which takes
  /// the height it is given.
  final double? height;

  /// How the picture is fitted into the box. The default crops to fill it; a
  /// logo, which is never cropped, is [BoxFit.contain].
  final BoxFit fit;

  /// Where the picture lies in the box when [fit] leaves room round it, as
  /// `Image.alignment` places it: in the middle unless it is given. A hero's
  /// logo starts at its box's top start, where its title would (plan 3C,
  /// Ruling 3C-56). The placeholders stay in the middle: this is the
  /// picture's.
  final AlignmentGeometry alignment;

  /// What a screen reader says of the picture, or null to hide the artwork from
  /// it.
  final String? semanticLabel;

  /// The title of what the picture is of. It is shown, in capitals, when there
  /// is no [url], and under the glyph of a failed placeholder in a box tall
  /// enough for it.
  final String? fallbackTitle;

  /// The glyph of the failed placeholder: a person's for somebody's photo, say.
  final IconData failedIcon;

  /// Request headers for the download, such as the `Referer` that the site of a
  /// CloudStream plugin wants.
  final Map<String, String>? headers;

  /// The fraction of the width it is drawn at that the picture is decoded at,
  /// above 0 and 1 at most: 1, the default, decodes it as large as it is
  /// drawn. Below 1 every length it decodes to is the drawn one times this, on
  /// the decode ladder, and the picture is still drawn across the box, softer:
  /// for a picture under a scrim, as a hero's backdrops are (plan 3E's lever 2,
  /// Ruling 3E-24). The rendition fetched is the one for that width, and a
  /// precache of the picture is made at the same scale (`precacheArtwork`'s
  /// `decodeScale`), or the artwork decodes it again.
  final double decodeScale;

  /// The box, in dp, that an [NfArtwork.expand] fetches and decodes its picture
  /// for, or null for the one it fills. For a picture that goes on from another
  /// page's while its own box grows: with that page's box it is the same decode,
  /// which the memory cache has already, and it stays that one at every size.
  final Size? decodeFor;

  /// Whether the failed placeholder says that the picture is missing, with its
  /// glyph and the [fallbackTitle]. Off where something stands on the picture,
  /// as the button that plays an episode does: the surface alone is there then.
  final bool marksFailure;

  /// Called when the picture couldn't be loaded, once for each decision that
  /// fails, after the frame that takes the failure in: for an owner that has
  /// something better to show, as another picture of the same thing, given as
  /// the new [url] (plan 4B, 4B-R3), or a hero's title for its logo (plan 3S,
  /// Task 3S-1a). With it that frame shows what the artwork shows while it
  /// loads, the surface or, for a logo, nothing, and the failed placeholder only
  /// follows where the owner leaves the artwork up. Not for a failure that a new
  /// decision has already replaced, nor for an artwork with no [url]. Null for
  /// none: the failed placeholder shows at once.
  final VoidCallback? onFailed;

  /// Called when the picture is there, whole, with its fade over, and called
  /// with false when it has gone again: let go under a page that covers this one
  /// ("Release"), or replaced by another [url]'s. After the frame it happened
  /// in, once for each change, and never while the artwork has shown nothing. So
  /// an owner can keep something else in the artwork's place until then, as a
  /// title's name in its logo's (plan 4B, Task 4B-4).
  final ValueChanged<bool>? onPicture;

  /// Called with how wide the picture is for each of its height, after the frame
  /// that first draws it, its fade's first: for an owner whose layout goes by what
  /// a contained picture really takes of its box, as the shade behind a hero's logo
  /// does.
  final ValueChanged<double>? onShape;

  @override
  State<NfArtwork> createState() => _NfArtworkState();
}

/// What a decode was made from: the inputs of the artwork's one decision, kept
/// so that a build, a rebuild of the parent or a layout that changes nothing
/// that matters makes none.
@immutable
class _Request {
  const _Request({
    required this.url,
    required this.kind,
    required this.fit,
    required this.headers,
    required this.box,
    required this.devicePixelRatio,
    required this.decodeScale,
    required this.resolver,
    required this.cacheManager,
  });

  final String url;
  final ArtworkKind kind;
  final BoxFit fit;
  final Map<String, String>? headers;
  final Size box;
  final double devicePixelRatio;
  final double decodeScale;
  final ArtworkUrlResolver resolver;
  final BaseCacheManager cacheManager;

  /// Whether [other] asks for what this asks for: the same URL, kind, fit,
  /// headers and box, at the same density and decode scale, of the same
  /// resolver and cache manager, which are told by identity as the scope tells
  /// them.
  bool sameAs(_Request other) =>
      other.url == url &&
      other.kind == kind &&
      other.fit == fit &&
      mapEquals(
        other.headers ?? const <String, String>{},
        headers ?? const <String, String>{},
      ) &&
      other.box == box &&
      other.devicePixelRatio == devicePixelRatio &&
      other.decodeScale == decodeScale &&
      identical(other.resolver, resolver) &&
      identical(other.cacheManager, cacheManager);
}

class _NfArtworkState extends State<NfArtwork>
    with
        SingleTickerProviderStateMixin,
        ArtworkRelease<NfArtwork>,
        ArtworkBoxChecks<NfArtwork> {
  static const NfMotion _motion = NfMotion();

  /// How much of the picture shows: 0 to 1 over 120 ms, once. At rest it is
  /// stopped and asks for no frame. Who sets it, who reads it and when it is
  /// reset is in the table at [_firstFrameTakenFor].
  ///
  /// The platform's Remove animations runs a controller at a twentieth of its
  /// time, the framework's own rule, which would cut the 120 ms fade to 6 ms.
  /// Reduce Motion keeps this fade, which is a fade and no movement, so the
  /// controller opts out of that rule. It is made at the first build that makes
  /// an `Image`, so every artwork with a URL and a box that is not released owns
  /// one, inert at rest; one that shows a placeholder only, with no URL or no
  /// box, or that was mounted hidden and has not shown yet, has none.
  AnimationController? _fadeController;

  AnimationController get _fade => _fadeController ??= AnimationController(
    vsync: this,
    duration: _motion.imageFade,
    animationBehavior: AnimationBehavior.preserve,
  );

  /// What the provider was made for, or null when nothing is fetched: no URL, a
  /// box that cannot be drawn in, or no scope.
  _Request? _request;

  /// The decode that [_request] asks for.
  ArtworkDecodeTarget? _target;

  /// The decode that is asked for, or null when nothing is fetched. It is kept
  /// while the resolved URL, the target and the headers stay as they are.
  ResizeImage? _image;

  /// The [NfArtwork.url] that [_image] was made for.
  String? _imageUrl;

  /// Whether the picture of the last provider stays up while the next one
  /// loads: when it was made for the same URL. A picture does not stand in for
  /// another one.
  bool _gapless = false;

  /// The URL that this artwork has shown a picture of, which is what makes the
  /// next picture of it no first decode.
  String? _shownFor;

  /// The provider whose first frame the current `Image` has taken in, or null
  /// while the `Image` has taken in none. It is read in three ways:
  ///
  /// 1. As an identity, by [_frame]: the first frame of a provider is taken in
  ///    once, so an `Image` that builds again with the same frame takes in no
  ///    second one.
  /// 2. As a presence, by the epoch rule of [_resolve]: set, the `Image` has shown
  ///    a picture, which stays up under the next decision; null, it has shown
  ///    nothing, and the next decision replaces it.
  /// 3. Put back to null by a release and by a stale hand-over, which each leave
  ///    a new `Image` that has taken in nothing.
  ///
  /// This table is the one place that says, for it and for the three members that
  /// go with it, who sets each, who reads it, and when it is reset:
  ///
  /// | Member | Set by | Read by | Reset |
  /// |---|---|---|---|
  /// | [_firstFrameTakenFor] | [_frame] | [_frame] (the identity); [_resolve] (the epoch rule) | to null: [artworkReleased], the hand-over of [_failedBy] |
  /// | [_epoch] | [_resolve]; the hand-over of [_failedBy] | [_buildBox] (the `Image`'s key) | never |
  /// | the fade, [_fadeController] | [_frame] (to 1, or 0 to 1 in 120 ms) | [ArtworkSurfacePainter]; the `Image`'s opacity | to 0: [_resolve], [artworkReleased], the hand-over of [_failedBy] |
  /// | [_failedFor] | [_failedBy] | [artworkFailed]; [_buildBox]; [_failedBy]; [_resolve] | never |
  ///
  /// What the table holds together:
  ///
  /// - **The `Image` and the epoch.** A decision keeps the `Image` while
  ///   [_firstFrameTakenFor] is set, so a picture that is shown stays up under it
  ///   however fast decisions come (gapless), and replaces it when it is null,
  ///   counting it in [_epoch], since an `Image` keeps its last error across a
  ///   change of provider (1F Ruling 26). The hand-over of [_failedBy] does the
  ///   same, once for each `Image`, for a decision whose `Image` showed an
  ///   error taken for an earlier decision's ([_staleFor], [_staleEpoch]).
  /// - **The fade.** [_frame] sets it to 1 for a first frame that came from the
  ///   memory cache or is of a URL this artwork has shown before, and runs it 0 to
  ///   1 otherwise. It is reset to 0, the surface whole, whenever a picture is
  ///   awaited that does not stand in for the last: a new URL, a box that went
  ///   and came back, a decision that replaces a failure (the picture shown
  ///   before it left the fade at 1, and the surface is drawn at one minus the
  ///   fade), a release and a hand-over.
  /// - **The failure.** [_failedFor] is the current failure only while it is
  ///   [_image], and the next decision is another provider, so nothing clears it.
  ///   While a failure that is taken in shows its placeholder no `Image` exists,
  ///   yet [_firstFrameTakenFor] stays set, so reading 2 does not hold in that
  ///   state; it has no effect, since the next decision builds a new `Image`
  ///   element anyway.
  /// - **A drop** leaves [_firstFrameTakenFor] as it is: [_resolve] reads it only
  ///   while [_image] is not null.
  ResizeImage? _firstFrameTakenFor;

  /// The decision whose load failed, or null. The artwork shows its failed
  /// placeholder itself for it and builds no `Image`: an `Image` that failed asks
  /// for its URL again whenever its dependencies change, a `TickerMode` among
  /// them, and a failed artwork fetches again only when its inputs change or it
  /// mounts anew (1F Ruling 22). The table at [_firstFrameTakenFor] says who sets
  /// it and reads it.
  ResizeImage? _failedFor;

  /// The decision for which an `Image` showed an error taken for an earlier
  /// decision's, and for which a new `Image` has been asked for (1F Ruling 26),
  /// once for each `Image`: [_staleEpoch] says which one.
  ResizeImage? _staleFor;

  /// The epoch of the `Image` that [_staleFor] was handed over from, or -1
  /// before any hand-over. The epoch is part of the `Image`'s key, and the
  /// hand-over counts it, so repeat calls from one `Image` hand over once, and
  /// the `Image` that the hand-over makes can be handed over in its turn: a
  /// decision's own failure that lands in one fling after another is asked for
  /// again after each (Ruling 3C-42).
  int _staleEpoch = -1;

  /// How many times a decision has replaced an `Image` that showed nothing, or
  /// that held an error taken for an earlier decision's. It is part of the
  /// `Image`'s key, so that the `Image` of the new decision is a new one. An
  /// `Image` keeps its last error across a change of provider: in Flutter
  /// 3.50 `didUpdateWidget` (image.dart:1201-1212) resolves the new provider,
  /// and `_updateSourceStream` (:1318) moves the listener to its stream with
  /// the error left in place. So it would show the error for a decision that
  /// was never tried. One that shows a picture is kept, so that gapless
  /// playback holds however fast decisions come (1F Ruling 26). The table at
  /// [_firstFrameTakenFor] says who counts it and reads it.
  int _epoch = 0;

  /// Whether the scope that a fetch needs is missing: the build says so.
  bool _scopeMissing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveFixed();
  }

  @override
  void didUpdateWidget(NfArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolveFixed();
  }

  @override
  void dispose() {
    _fadeController?.dispose();
    super.dispose();
  }

  /// The `Image` that comes when the artwork shows again is a new one: its first
  /// frame is taken in again, which no longer fades, for this URL has been
  /// shown, and the surface is whole until the picture comes.
  @override
  void artworkReleased() {
    _firstFrameTakenFor = null;
    _fadeController?.value = 0;
    _tellPicture(false);
  }

  @override
  bool get artworkFailed => _failedFor != null && identical(_failedFor, _image);

  /// What a fixed artwork's laid-out size is checked against: the box of the
  /// decision that is on, and what it decodes for. An expanding artwork has none,
  /// and nor has one that fetches nothing.
  @override
  DecidedBox? get fixedDecision {
    final request = _request;
    final target = _target;
    if (widget.width == null || request == null || target == null) return null;
    return (
      box: request.box,
      devicePixelRatio: request.devicePixelRatio,
      kind: request.kind,
      fit: request.fit,
      decodeScale: request.decodeScale,
      target: target,
    );
  }

  /// The fixed box's decode, which is made here and not in the build. An
  /// expanding box is not known before layout: its builder makes the decode.
  void _resolveFixed() {
    final width = widget.width;
    final height = widget.height;
    if (width == null || height == null) return;
    final box = Size(width, height);
    if (!box.isFinite) assert(reportNotFiniteBox(box));
    _resolve(context, box);
  }

  /// Brings the decode up to date with [box] and what it depends on, read at
  /// [at]. It does nothing when none of it has changed.
  void _resolve(BuildContext at, Size box) {
    // A missing URL is an empty one: neither has a picture to fetch.
    final url = widget.url ?? '';
    if (!hasArtworkToFetch(url, box)) {
      _drop();
      return;
    }
    final scope = NfArtworkScope.maybeOf(at);
    if (scope == null) {
      _drop();
      _scopeMissing = true;
      return;
    }
    _scopeMissing = false;
    final request = _Request(
      url: url,
      kind: widget.kind,
      fit: widget.fit,
      headers: widget.headers,
      box: box,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(at),
      decodeScale: widget.decodeScale,
      resolver: scope.resolver,
      cacheManager: scope.cacheManager,
    );
    final before = _request;
    if (before != null && request.sameAs(before)) return;
    // Made where `precacheArtwork` makes its own, so that a slide that was
    // precached sits under the key this asks the image cache for.
    final (:target, :image) = buildArtworkProvider(
      resolver: request.resolver,
      cacheManager: request.cacheManager,
      devicePixelRatio: request.devicePixelRatio,
      url: url,
      kind: request.kind,
      size: box,
      fit: request.fit,
      headers: request.headers,
      decodeScale: request.decodeScale,
    );
    // The decision is recorded once everything it needs has been made. One of
    // those can throw, and a decision that was recorded first would be taken for
    // done by every later call, which would return, and leave the artwork
    // without a picture for good.
    _request = request;
    _target = target;
    assert(() {
      // A fixed artwork is laid out by its parent, which may give it another size
      // than it decided for: the check is made after this frame's layout.
      if (widget.width != null) scheduleLaidOutSizeCheck();
      return true;
    }());
    // The same decode asked for again, for the same URL: the `Image` keeps what
    // it has. Another URL that the resolver maps to the same file makes an equal
    // provider and is another picture all the same, shown from its start: what
    // the old URL left (the URL that is shown, whether a box change keeps the
    // picture, the fade) goes with it.
    if (image == _image && _imageUrl == url) return;
    _gapless = _imageUrl == url;
    // The decision being replaced failed, and was taken in: no picture is on
    // screen to stand in for the new one, whatever its URL is.
    final replacesFailure = artworkFailed;
    // The `Image` is kept while it shows a picture, which stays up under the new
    // decision (gapless), and is replaced when it has shown nothing (1F Ruling
    // 26).
    if (_image != null && _firstFrameTakenFor == null) _epoch++;
    _image = image;
    _imageUrl = url;
    // A picture that is not kept on screen leaves the surface to show, whole,
    // until its own comes: a new URL, a box that went and came back, and a
    // decision that replaces a failure, which the failed placeholder stood for.
    // The picture that this artwork showed before left the fade at 1, and the
    // surface is drawn at one minus the fade, so without this the box would paint
    // nothing while the decision loads.
    if (!_gapless || replacesFailure) {
      _fadeController?.value = 0;
      _tellPicture(false);
    }
    artworkDecided(image, sameUrl: _gapless);
  }

  /// Nothing is fetched. What the artwork has shown stays remembered, so that
  /// the picture that comes back is no first decode.
  void _drop() {
    _request = null;
    _target = null;
    _image = null;
    _imageUrl = null;
    _scopeMissing = false;
    _tellPicture(false);
    artworkDecided(null, sameUrl: false);
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width;
    final height = widget.height;
    final Widget box = width == null || height == null
        ? LayoutBuilder(builder: _buildExpanded)
        : _buildBox(
            context,
            // A side that has no end is 0, as an expanding artwork's is: it is
            // reported, and the box is not the infinity that `SizedBox` would
            // ask its parent for.
            Size(width.isFinite ? width : 0, height.isFinite ? height : 0),
          );
    // The outermost widget, so that the artwork's own render object is the one
    // that the semantics node is read from.
    final label = widget.semanticLabel;
    return label == null
        ? ExcludeSemantics(child: box)
        : Semantics(
            image: true,
            label: label,
            excludeSemantics: true,
            child: box,
          );
  }

  /// The box that [NfArtwork.expand] fills: the biggest its constraints allow,
  /// with no size along a side that has none.
  Widget _buildExpanded(BuildContext context, BoxConstraints constraints) {
    final bounded = (
      width: constraints.hasBoundedWidth,
      height: constraints.hasBoundedHeight,
    );
    if (!bounded.width || !bounded.height) {
      assert(reportUnboundedBox(constraints));
    }
    final box = Size(
      bounded.width ? constraints.maxWidth : 0,
      bounded.height ? constraints.maxHeight : 0,
    );
    _resolve(context, box.isEmpty ? box : widget.decodeFor ?? box);
    return _buildBox(context, box);
  }

  Widget _buildBox(BuildContext context, Size box) {
    // The scope is what a fetch needs. The lookup throws, with what to do.
    if (_scopeMissing) NfArtworkScope.of(context);
    // A released artwork builds no `Image`, which has to let go of its stream:
    // the surface takes its place, in the same box.
    final image = released ? null : _image;
    final Widget content;
    if (!isDrawableArtworkBox(box)) {
      content = artworkSurface(context);
    } else if (image == null) {
      content = _hasUrl
          ? _awaiting(context)
          : artworkNoUrlPlaceholder(context, title: widget.fallbackTitle);
    } else if (identical(_failedFor, image)) {
      content = _failedPlaceholder(context, box);
    } else {
      content = Stack(
        fit: StackFit.expand,
        children: [
          if (_hasSurface)
            CustomPaint(
              painter: ArtworkSurfacePainter(
                color: NfTintedGround.fillIn(
                  context,
                  context.nf.colors.surface2,
                ),
                fade: _fade,
              ),
            ),
          Image(
            // A new URL is a new picture: nothing of the last one stays, not
            // even a failure. Nor does a failure stay for the next decision of
            // the same URL: a decision that replaces a picture that never showed
            // is counted in the key.
            key: ValueKey<(String?, int)>((widget.url, _epoch)),
            image: image,
            fit: widget.fit,
            alignment: widget.alignment,
            opacity: _fade,
            gaplessPlayback: _gapless,
            excludeFromSemantics: true,
            frameBuilder: _frame,
            errorBuilder: (context, error, stackTrace) =>
                _failedBy(context, image, box),
          ),
        ],
      );
    }
    return SizedBox(width: box.width, height: box.height, child: content);
  }

  bool get _hasUrl => hasArtworkUrl(widget.url);

  /// Whether the surface holds the box until the picture is there: for every
  /// kind but a logo, which lies on a picture already.
  bool get _hasSurface => widget.kind != ArtworkKind.logo;

  /// The box while its picture is awaited and no `Image` can stand in it.
  Widget _awaiting(BuildContext context) =>
      _hasSurface ? artworkSurface(context) : const SizedBox.shrink();

  /// The placeholder of the decision that failed, in the [box] that is filled.
  Widget _failedPlaceholder(BuildContext context, Size box) =>
      widget.marksFailure
      ? artworkFailedPlaceholder(
          context,
          box: box,
          icon: widget.failedIcon,
          title: widget.fallbackTitle,
        )
      : artworkSurface(context);

  /// The `Image` of [image] shows an error.
  ///
  /// It is the failure of [image] when the image cache no longer tracks its key
  /// and no fling defers loads: `ResizeImage` evicts the key when the stream
  /// reports the error, before the frame that shows it. The artwork takes the
  /// failure in and shows the placeholder, and the next build, which it asks
  /// for after this frame, builds no `Image`: it would ask for the URL again at
  /// the next change of its dependencies (1F Ruling 22).
  ///
  /// Otherwise the error is taken for an earlier decision's: an `Image` keeps
  /// its error across a change of provider, and this one may have been given
  /// [image] in the frame that the failure landed in, or after. The artwork
  /// shows what it does while a decision loads ([_awaiting]), and, once for each
  /// `Image` ([_staleFor], [_staleEpoch]), gives a new `Image` the decision
  /// after this frame (1F Ruling 26; Ruling 3C-42). The two cases:
  ///
  /// - The key is still tracked: the load of [image] is on its way, or done.
  /// - A fling defers loads, as `Scrollable.recommendDeferredLoadingForContext`
  ///   says, asked here as Flutter's `ScrollAwareImageProvider` asks it in this
  ///   build, with no dependency. That provider starts no load during a fling
  ///   (scroll_aware_image_provider.dart:97-102), so the key of [image] can be
  ///   untracked because its load has not started, with no failure of its own
  ///   (Ruling 3C-16). A failure of [image] itself shows its placeholder once
  ///   an `Image`'s own load fails with no fling, at one more fetch for each
  ///   fling that it overlaps.
  Widget _failedBy(BuildContext context, ResizeImage image, Size box) {
    // A caller that is told of the failure may take the artwork down for it.
    Widget failed() => widget.onFailed == null
        ? _failedPlaceholder(context, box)
        : _awaiting(context);
    if (identical(_failedFor, image)) return failed();
    if (ArtworkRegistry.cacheTracks(image) ||
        Scrollable.recommendDeferredLoadingForContext(context)) {
      if (!identical(_staleFor, image) || _staleEpoch != _epoch) {
        _staleFor = image;
        _staleEpoch = _epoch;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !identical(_image, image)) return;
          setState(() {
            _epoch++;
            // The new `Image` has shown nothing, and the surface is whole under
            // it until its own picture comes.
            _firstFrameTakenFor = null;
            _fadeController?.value = 0;
          });
        });
      }
      return _awaiting(context);
    }
    _failedFor = image;
    artworkFailureTaken();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      if (identical(_image, image)) widget.onFailed?.call();
    });
    return failed();
  }

  /// What the `Image` does with each frame of a stream, which is called by each
  /// build of it. The first frame of a provider is taken in once: it starts the
  /// fade, unless it is a picture that came out of the memory cache, or this
  /// artwork has shown one before, and it is recorded by the audit.
  Widget _frame(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    final image = _image;
    if (frame == null ||
        image == null ||
        identical(_firstFrameTakenFor, image)) {
      return child;
    }
    _firstFrameTakenFor = image;
    final shownBefore = _shownFor == widget.url;
    _shownFor = widget.url;
    if (shownBefore || wasSynchronouslyLoaded) {
      _fade.value = 1;
      _tellPicture(true);
    } else {
      // A fade that is cut short, by another picture or the artwork's end, never
      // completes.
      unawaited(_fade.forward(from: 0).then((_) => _tellPicture(true)));
    }
    _tellShape(child);
    _audit(image, child);
    return child;
  }

  /// Whether the owner was last told that the picture is there
  /// ([NfArtwork.onPicture]).
  bool _toldPicture = false;

  /// Tells the owner, after this frame, whether the picture is there, when that
  /// is not what it was told last.
  void _tellPicture(bool there) {
    if (widget.onPicture == null || _toldPicture == there) return;
    _toldPicture = there;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _toldPicture == there) widget.onPicture?.call(there);
    });
  }

  /// Tells the owner, after this frame, how the picture in [frame] is shaped
  /// ([NfArtwork.onShape]).
  void _tellShape(Widget frame) {
    if (widget.onShape == null) return;
    final picture = pictureOfFrame(frame);
    if (picture == null || picture.height == 0) return;
    final shape = picture.width / picture.height;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShape?.call(shape);
    });
  }

  /// Records the decode behind [frame], the `RawImage` that the `Image` has
  /// built for it, with the audit. With no listener on the image: the picture
  /// is read off the widget that draws it.
  void _audit(ResizeImage image, Widget frame) {
    final request = _request;
    final provider = image.imageProvider;
    if (kReleaseMode ||
        !ArtworkDecodeAudit.recording ||
        request == null ||
        provider is! NfArtworkImage) {
      return;
    }
    final picture = pictureOfFrame(frame);
    if (picture == null) return;
    recordArtworkDecode(
      ArtworkDecodeRecord(
        url: provider.url,
        kind: request.kind,
        box: request.box,
        devicePixelRatio: request.devicePixelRatio,
        fit: request.fit,
        requestedWidth: image.width,
        requestedHeight: image.height,
        decoded: Size(picture.width.toDouble(), picture.height.toDouble()),
      ),
    );
  }
}
