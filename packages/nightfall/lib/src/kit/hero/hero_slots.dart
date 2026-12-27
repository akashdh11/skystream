import 'dart:async' show Timer, scheduleMicrotask, unawaited;
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/animation.dart'
    show
        AnimationBehavior,
        AnimationController,
        AnimationStatus,
        CurvedAnimation,
        kAlwaysCompleteAnimation,
        kAlwaysDismissedAnimation;
import 'package:flutter/foundation.dart'
    show kReleaseMode, mapEquals, protected;
import 'package:flutter/painting.dart'
    show
        Alignment,
        AlignmentDirectional,
        BorderRadius,
        BoxDecoration,
        BoxFit,
        LinearGradient,
        Radius;
import 'package:flutter/scheduler.dart' show SchedulerBinding, TickerProvider;
import 'package:flutter/widgets.dart'
    show
        ClipRRect,
        DecoratedBox,
        FadeTransition,
        PositionedDirectional,
        RepaintBoundary,
        Stack,
        State,
        TickerMode,
        ValueKey,
        Widget;

import '../../artwork/artwork_kind.dart' show ArtworkKind;
import '../../artwork/artwork_registry.dart' show ArtworkRegistry;
import '../../artwork/nf_artwork.dart' show NfArtwork;
import '../../artwork/precache_artwork.dart' show artworkIsCached, artworkKeyOf;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;
import 'hero_layout.dart' show HeroPlaces;
import 'hero_picture.dart'
    show
        HeroPicture,
        hasStandIn,
        heroPictureOf,
        isSameHeroPicture,
        noHeroPicture,
        posterAlignment;
import 'hero_rotation.dart' show HeroRotation;
import 'hero_scrim.dart' show pictureEdge;
import 'nf_hero.dart' show NfHero, NfHeroTransitionPhase;
import 'nf_hero_slide.dart' show NfHeroSlide;

/// The keys of the two backdrop slots, which keep their elements however the
/// slides change (Ruling 3C-2).
const List<ValueKey<String>> _slotKeys = [
  ValueKey<String>('nf.hero.slot.0'),
  ValueKey<String>('nf.hero.slot.1'),
];

/// Where a slide change stands (Rulings 3C-3 and 3C-7).
enum _Change {
  /// No change: the slot that shows holds the current slide, and the other the
  /// next one, hidden or held.
  rest,

  /// The hidden slot has been pointed at the slide asked for, in a frame of
  /// its own, and the change to that slide starts once the frame is drawn.
  pointing,

  /// The incoming backdrop fades in over the outgoing one.
  fading,

  /// The fade has ended, and the settle frame is still to be drawn.
  settling,
}

/// What a slot shows: a slide, and the picture that stands for it, its backdrop
/// or its poster (Ruling 3C-60, I1). A slot holds this and not an index into the
/// slides, so what it shows does not move when the list does, and a slot can show
/// a slide that new slides no longer list. The picture is the slide's own, or none
/// while its precache left no decode (Ruling 3C-33).
typedef _Backdrop = ({NfHeroSlide slide, HeroPicture picture});

/// What a slot shows before the hero has rested it.
const NfHeroSlide _noSlide = NfHeroSlide(key: '', title: '');
const _Backdrop _nothing = (slide: _noSlide, picture: noHeroPicture);

/// One picture to precache, as `precacheArtwork` takes it, at its decode
/// scale: a backdrop's the hero's, a logo's and a poster's card whole.
typedef _Request = ({
  String url,
  ArtworkKind kind,
  Size size,
  BoxFit fit,
  Map<String, String>? headers,
  double decodeScale,
});

/// Whether a slot that shows [a] already shows [b]: the same URL with the same
/// headers, compared as maps with none the same as an empty one, which is the
/// same picture to `NfArtwork` and to the image cache, so the slot need
/// neither let go nor fetch to show it (Ruling 3C-60, I1). A slot with no URL
/// holds no picture, so it stands for its slide alone: two of them are the same
/// only for one slide's key, and a page between slides with no picture goes as
/// any other.
bool _sameBackdrop(_Backdrop a, _Backdrop b) {
  if (a.picture.url.isEmpty || b.picture.url.isEmpty) {
    return a.picture.url == b.picture.url && a.slide.key == b.slide.key;
  }
  return isSameHeroPicture(a.picture, b.picture);
}

/// Whether [a] and [b] are one slide that asks for the same pictures: its key,
/// and its picture and logo with their headers. A precache of one is a
/// precache of the other.
bool _samePictures(NfHeroSlide a, NfHeroSlide b) =>
    a.key == b.key &&
    isSameHeroPicture(heroPictureOf(a), heroPictureOf(b)) &&
    _sameLogo(a, b);

/// Whether [a] and [b] ask for one logo, with the same headers.
bool _sameLogo(NfHeroSlide a, NfHeroSlide b) =>
    (a.logoUrl ?? '') == (b.logoUrl ?? '') &&
    mapEquals(a.logoHeaders ?? const {}, b.logoHeaders ?? const {});

/// Tells [NfHero.transitionHook] of [phase], in a debug or a profile build:
/// the decode audit's guard, so the perf suites, which run profile builds,
/// hear it (K§3.3).
void _report(NfHeroTransitionPhase phase) {
  if (kReleaseMode) return;
  NfHero.transitionHook?.call(phase);
}

/// A precache the hero started (Ruling 3C-6): the slide it is for, the image
/// cache's keys of what it decodes, of its picture (none where the held slot shows
/// it already) and of its logo (null for none), and whether it has completed.
final class _Precache {
  _Precache(
    this.slide, {
    required this.picture,
    required this.pictures,
    required this.logo,
  });

  final NfHeroSlide slide;

  /// What stood for [slide] when it was made: its backdrop, or its poster.
  final HeroPicture picture;
  final List<Object> pictures;
  final Object? logo;

  Iterable<Object?> get keys => [...pictures, logo];

  bool done = false;
}

/// The hero's two backdrop slots, the change from one slide to another, and
/// the rotation that changes slide on its own (plan 3C, Rulings 3C-2 to 3C-7,
/// 3C-11 and 3C-29 to 3C-33), kept out of `nf_hero.dart` by Ruling 3C-60. The
/// hero's state mixes it in; the layout, the content, the keys and the
/// semantics stay with the hero, and so does the one call of
/// `precacheArtwork` ([precacheEach]). The pauses are read by `HeroPauses`,
/// which the hero builds round its band (Ruling 3C-62).
///
/// The kit's own: the barrel does not export it.
///
/// It gives the hero the slide that shows ([currentSlide], [shownSlide]), the
/// slide a page counts from ([targetSlide]), a page ([pageForward],
/// [pageBack], [pageTo]), the slots to lay in the art's box ([buildSlots],
/// after [noteBoxes]), the rotation its pauses hold ([rotation]), and an
/// eviction of what the content stops showing ([evictArtworkAfterFrame]).
///
/// ## The rotation (Rulings 3C-4, 3C-6 and 3C-31)
///
/// Nothing is armed at mount: the first frame's post-frame callback starts a
/// zero-delay one-shot timer, which runs after the microtask in which
/// `InitialFocus` applies its request, and the timer starts [rotation]. A
/// slide is current for 5 s from its change's start. At the dwell's end the
/// change to the slide after the current one, after the last the first,
/// starts once that slide's precache has completed.
///
/// ## The precache
///
/// Whenever the hero rotates and no change is in progress (a dwell armed
/// outside a change, the end of each change, new slides at rest, a page taken
/// back before its frame), in a microtask, unless one is done or on its way
/// for it, the next slide's backdrop is precached at the art's box (cover, its
/// headers, at the backdrops' decode scale, `NfHero.backdropDecodeScale`) and
/// its logo at its box (contain, its headers, whole), with their keys
/// remembered. On a turn where the hidden slot holds the next backdrop
/// already, held, the logo alone is. A precache whose slide is no longer next
/// when it completes is ignored. When it completes with no finished decode of
/// the backdrop (`artworkIsCached`), the slide shows its backdrop's surface
/// for its turn, its slot given no URL, and asks for no fetch while it shows;
/// it is precached again when it is next. With no finished decode of the logo,
/// the content draws the slide's title as text for its turn, as for a slide
/// with no logo, and asks for no logo ([titleOnly]; Ruling 3C-67, M1). Each
/// mark is held for its own slide's turn, so new slides in that turn keep
/// both, though the next slide's precache has failed too (Ruling 3C-68).
///
/// Every path that drops the precache while the dwell's change waits for it
/// leads to a new precache or to a change's start (Ruling 3C-62, I1): new
/// boxes, or a new decode scale, make it again at once, and so does a page
/// taken back.
///
/// ## A backdrop that can't be had
///
/// Some providers give a slide a backdrop whose address leads nowhere, and a
/// poster that shows (seen with a real one, 26 December 2026). Once the slot that
/// shows, a precache or a thumbnail finds that a backdrop has failed, the poster
/// of its slide stands for it from then on, in the art and in the queue
/// ([pictureOf]), and the backdrop is asked for no more until the hero is given its
/// slides anew: it may have failed for want of a connection alone. The next slide's is found out while it is hidden: its poster
/// is precached in its place, and its turn waits for that. A slide with no poster
/// goes by the rule above.
///
/// ## What is evicted, and when
///
/// The hidden slot is pointed in one place. Whenever it is pointed away from
/// the slide a precache is for (a page to any slide but the next, a page back,
/// a thumbnail to slide +2 or +3, new slides without the next one), the
/// precache's keys are evicted after that frame, which drops a load on its way
/// from the image cache too (Ruling 3C-29 (a)), save a key that a precache
/// made since holds (Ruling 3C-62). A slot that shows its slide in another
/// picture, after new slides, lets go of the one it showed after that frame.
mixin HeroSlots on State<NfHero>, TickerProvider {
  static const NfMotion _motion = NfMotion();

  /// The index of the slide that shows, the content's, from a change's start;
  /// or -1 while that slide is no longer listed and the hero is on its way to
  /// the new first slide (Ruling 3C-11).
  late int _current = widget.initialSlide;

  /// The slot that holds the slide that shows and paints over the other.
  int _shownSlot = 0;

  /// The slide and backdrop each slot shows.
  final List<_Backdrop> _slotBackdrops = [_nothing, _nothing];

  /// Whether each slot's tickers are on: the slot that shows, the outgoing one
  /// while the incoming fades in over it, and one held (Ruling 3C-29 (b)). A
  /// slot whose tickers are off holds nothing and fetches nothing, and its
  /// backdrop lets go of its decode as it hides.
  final List<bool> _slotLive = [true, false];

  /// The incoming backdrop's fade, 0 to 1 over `NfMotion.enter`. Reduce Motion
  /// runs a controller at a twentieth of its length, the framework's rule,
  /// and keeps this one's: it is a fade, and no movement.
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: _motion.enter,
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_fadeStatusChanged);

  /// The incoming slot's opacity: [_fade] on `NfMotion.enterCurve`.
  late final CurvedAnimation _fadeCurve = CurvedAnimation(
    parent: _fade,
    curve: _motion.enterCurve,
  );

  /// How many fades were taken to their end ([_cutFade]): what goes over with the
  /// picture is at its end then, too.
  @protected
  int get cuts => _cuts;
  int _cuts = 0;

  /// Where the change stands.
  _Change _change = _Change.rest;

  /// What a callback asked for after a frame checks, so that it does nothing
  /// once another change has begun or the hero has started over: one more for
  /// each change, each pointing of the hidden slot, and each stop.
  int _epoch = 0;

  /// While the hidden slot's own frame is to come: the slide it is pointed
  /// at, and what it showed before, which a page back to the slide that shows
  /// gives it back.
  int? _pointedAt;
  ({_Backdrop backdrop, bool live})? _pointedFrom;

  /// A slide asked for during a change, which the change after it goes to.
  int? _asked;

  /// The dwell (Ruling 3C-4), which the hero's pauses hold.
  late final HeroRotation _rotation = HeroRotation(
    onDwellStart: _dwellStarted,
    onDwellEnd: _dwellEnded,
  );

  /// The zero-delay timer that starts the rotation, until it has run.
  Timer? _startTimer;

  /// Whether the dwell has ended, and its change waits for the next slide's
  /// precache.
  bool _dwellOver = false;

  /// The precache the hero started for the next slide, done or on its way.
  _Precache? _precache;

  /// The keys of the slides whose backdrop precache left no decode, each of
  /// which shows its backdrop's surface, its slot given no URL, for its turn
  /// (Ruling 3C-33). They are two at most: the slide that shows, for its
  /// turn, and the next one, whose precache made its mark, which leaves the one
  /// that shows its own (Ruling 3C-68). Slides given anew take both away
  /// ([_askAgain]).
  final Set<String> _surfaceOnly = {};

  /// The addresses of the backdrops that failed to load where the slide has a
  /// poster, which stands for them ([pictureOf]) until the hero is given its slides
  /// anew.
  final Set<String> _failedBackdrops = {};

  /// The backdrops that have failed to load, for the queue.
  @protected
  Set<String> get failedBackdrops => _failedBackdrops;

  /// The picture that stands for [slide]: its backdrop, or its poster where it has
  /// none or that has failed.
  @protected
  HeroPicture pictureOf(NfHeroSlide slide) =>
      heroPictureOf(slide, failed: _failedBackdrops);

  /// The backdrop at [url] has failed to load, in the slot that shows or in the
  /// queue, and its slide has a poster: that stands for it from here on.
  @protected
  void backdropFailed(String url) {
    if (!_failedBackdrops.add(url)) return;
    setState(() {
      if (_slotBackdrops[_shownSlot].picture.url == url) {
        _showSlide(currentSlide);
      }
      // The hidden slot too, but not while a change draws it: the change's end
      // points it anew.
      final hidden = 1 - _shownSlot;
      final other = _slotBackdrops[hidden];
      if (other.picture.url == url &&
          (_change == _Change.rest || _change == _Change.pointing)) {
        _pointHidden(_backdropOf(other.slide), live: false);
      }
    });
  }

  /// The addresses of the pictures that failed in a slot with nothing to stand in
  /// for them, and how often each slot was made to ask again for one ([_askAgain]).
  final Set<String> _failedPictures = {};
  final List<int> _slotTries = [0, 0];

  /// Slides given anew were loaded anew: a picture may have failed for want of a
  /// connection alone, so each is asked for once more, the next slide's in a
  /// precache of its own, and what stood in for it goes.
  void _askAgain() {
    _failedBackdrops.clear();
    _surfaceOnly.clear();
    for (final (index, shown) in _slotBackdrops.indexed) {
      if (_failedPictures.contains(shown.picture.url)) _slotTries[index]++;
    }
    _failedPictures.clear();
    final precache = _precache;
    if (precache != null &&
        (!isSameHeroPicture(precache.picture, pictureOf(precache.slide)) ||
            precache.done && !precache.pictures.every(artworkIsCached))) {
      _dropPrecache();
    }
  }

  /// The keys of the slides whose logo precache left no decode, each of which
  /// draws its title as text, and asks for no logo, for its turn (Ruling
  /// 3C-67, M1): the backdrop's rule, mirrored. A mark is made, and goes, as
  /// [_surfaceOnly]'s does, and the content reads it at every build.
  final Set<String> _titleOnly = {};

  /// The slide that shows, once its logo has failed to load while it showed,
  /// for its turn (plan 3S, Task 3S-1a). It is kept with the logo it asked
  /// for: new slides that give it another are another logo, which is tried.
  NfHeroSlide? _logoFailed;

  /// The boxes that a slide's picture and a logo are drawn in, which the next
  /// slide is precached at (Ruling 3C-33), and the fraction of its drawn width a
  /// backdrop decodes at (`NfHero.backdropDecodeScale`).
  HeroPlaces _places = (
    art: Size.zero,
    backdrop: Size.zero,
    posterFills: true,
    card: null,
  );
  Size _logoBox = Size.zero;
  double _artScale = 1;

  /// The rotation, which the hero's pauses hold and release.
  HeroRotation get rotation => _rotation;

  /// The slide that shows, which the content's words show: the slot's that
  /// shows, from a change's start. It may be one that new slides no longer
  /// list, in the frame that points the hidden slot at the new first slide.
  NfHeroSlide get currentSlide => _slotBackdrops[_shownSlot].slide;

  /// The index the content's actions, its dashes and the art's name are for:
  /// the slide that shows, or, while that slide is no longer listed, the slide
  /// the hero is on its way to.
  int get shownSlide => _current >= 0 ? _current : targetSlide;

  /// The slide the hero is on its way to, which a page counts from: one asked
  /// for during a change, else the one the hidden slot is pointed at, else the
  /// one that shows.
  int get targetSlide => _asked ?? _pointedAt ?? math.max(_current, 0);

  /// Whether the content draws [slide]'s title as text, and asks for no logo,
  /// for its turn: its logo's precache left no decode (Ruling 3C-67, M1), or
  /// the logo failed as it showed ([logoFailed]).
  bool titleOnly(NfHeroSlide slide) =>
      _titleOnly.contains(slide.key) ||
      switch (_logoFailed) {
        null => false,
        final failed => failed.key == slide.key && _sameLogo(failed, slide),
      };

  /// The logo that the content showed for [slide] has failed to load: the
  /// slide shows its title from here on, for its turn.
  void logoFailed(NfHeroSlide slide) => setState(() => _logoFailed = slide);

  /// Decodes each of [requests] ahead of time, the next slide's backdrop and
  /// logo, and completes once every one has: the hero's one call of
  /// `precacheArtwork`, in a loop (Ruling 3C-24). A request with nothing to
  /// fetch completes at once.
  @protected
  Future<void> precacheEach(
    List<
      ({
        String url,
        ArtworkKind kind,
        Size size,
        BoxFit fit,
        Map<String, String>? headers,
        double decodeScale,
      })
    >
    requests,
  );

  @override
  void initState() {
    super.initState();
    assert(widget.slides.isNotEmpty, 'a hero shows one slide at least');
    assert(
      widget.initialSlide < widget.slides.length,
      'initialSlide is one of the slides',
    );
    _rest();
    _rotation.slideCount = widget.slides.length;
    // Nothing is armed at mount (Ruling 3C-31): `InitialFocus` places first
    // focus in a microtask once the first frame is done, and a timer runs
    // after it, so a hero focused at launch holds its focus pause first.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startTimer = Timer(Duration.zero, () {
        _startTimer = null;
        if (mounted) _rotation.start();
      });
    });
  }

  @override
  void didUpdateWidget(NfHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    final slides = widget.slides;
    assert(slides.isNotEmpty, 'a hero shows one slide at least');
    _rotation.slideCount = slides.length;
    if (identical(slides, oldWidget.slides)) return;
    final old = oldWidget.slides;
    _askAgain();
    // An index into the old slides, as the same slide's index in the new
    // ones, or null when it is gone.
    int? kept(int? index) {
      if (index == null || index < 0 || index >= old.length) return null;
      final key = old[index].key;
      final at = slides.indexWhere((slide) => slide.key == key);
      return at < 0 ? null : at;
    }

    // The slide that shows is the shown slot's, found by its key (Ruling
    // 3C-11): it stays current, its index following, and the slot takes its
    // new fields. Gone, the hero changes to the new first slide with the
    // fade, and shows the slide it showed until that change starts.
    final key = currentSlide.key;
    final at = slides.indexWhere((slide) => slide.key == key);
    final current = at < 0 ? null : at;
    if (current != null) {
      _current = current;
      _showSlide(slides[current]);
    } else {
      _current = -1;
    }
    switch (_change) {
      case _Change.rest:
        if (current == null) {
          _point(0);
        } else {
          _pointHiddenAtNext();
          scheduleMicrotask(_precacheNext);
        }
      case _Change.pointing:
        final pointed = kept(_pointedAt);
        if (current == null) {
          _pointedAt = 0;
          _pointHiddenAt(0);
        } else if (pointed != null) {
          _pointedAt = pointed;
          _pointedFrom = (
            backdrop: _backdropOf(slides[_nextOf(current)]),
            live: false,
          );
          _pointHiddenAt(pointed);
        } else {
          // The slide paged to is gone, and the page with it: the hero rests,
          // the hidden slot on the new next slide.
          _epoch++;
          _change = _Change.rest;
          _pointedAt = null;
          _pointedFrom = null;
          _pointHiddenAtNext();
          scheduleMicrotask(_precacheNext);
        }
      case _Change.fading || _Change.settling:
        if (current == null) {
          // As a page to the new first slide during the change: the fade
          // goes to its end now, the outgoing slot takes that slide, and the
          // change to it starts as this one settles.
          _asked = 0;
          if (_change == _Change.fading) _cutFade();
        } else {
          _asked = kept(_asked);
        }
    }
  }

  @override
  void dispose() {
    // A hero that leaves the tree in the middle of a change reports it
    // settled (Ruling 3C-3).
    _stop();
    _startTimer?.cancel();
    _rotation.dispose();
    final precache = _precache;
    _precache = null;
    if (precache != null) _evictAfterFrame(precache.keys);
    _fadeCurve.dispose();
    _fade.dispose();
    super.dispose();
  }

  /// Pages to the slide after the one the hero is on its way to, and says
  /// whether there was one: a page never wraps.
  bool pageForward() {
    final at = targetSlide;
    if (at >= widget.slides.length - 1) return false;
    _page(at + 1);
    return true;
  }

  /// Pages to the slide before the one the hero is on its way to, and says
  /// whether there was one.
  bool pageBack() {
    final at = targetSlide;
    if (at <= 0) return false;
    _page(at - 1);
    return true;
  }

  /// Pages to [slide], as a queue thumbnail does (Ruling 3C-10): nothing when
  /// the hero is on its way there already.
  void pageTo(int slide) {
    if (slide == targetSlide) return;
    _page(slide);
  }

  /// Notes the boxes a slide's picture and a logo are drawn in, and the fraction
  /// of its drawn width a backdrop decodes at, [artScale], which the next
  /// slide is precached at. A precache made at other boxes, or at another
  /// scale, is evicted after this frame: the artwork that shows its slide asks
  /// for other keys. When the dwell's change waits for it, a precache at the
  /// new boxes is made in a microtask, after this build, and the change waits
  /// for that one (Ruling 3C-62, I1).
  void noteBoxes({
    required HeroPlaces art,
    required Size logo,
    required double artScale,
  }) {
    if (art == _places && logo == _logoBox && artScale == _artScale) return;
    _places = art;
    _logoBox = logo;
    _artScale = artScale;
    if (_precache == null) return;
    _dropPrecache();
    if (_dwellOver) scheduleMicrotask(_changeWhenReady);
  }

  /// Evicts the decode of [url] at [size], at [decodeScale], after this
  /// frame, unless an artwork holds it: a picture the hero stopped showing,
  /// which an `NfArtwork` that takes a new URL leaves in the image cache (1F
  /// Ruling 18), such as the outgoing logo at a change's start, whole, and a
  /// thumbnail that left the queue, whole (Ruling 3C-32).
  void evictArtworkAfterFrame({
    required String url,
    required ArtworkKind kind,
    required Size size,
    BoxFit fit = BoxFit.cover,
    Map<String, String>? headers,
    double decodeScale = 1,
  }) {
    if (url.isEmpty) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = artworkKeyOf(
        context,
        url: url,
        kind: kind,
        size: size,
        fit: fit,
        headers: headers,
        decodeScale: decodeScale,
      );
      if (key != null) ArtworkRegistry.evictUnheld(key);
    });
  }

  /// Evicts each of [keys] that no artwork holds, after this frame, with
  /// `ArtworkRegistry.evictUnheld` (Rulings 3C-29 (a) and 3C-32). A key an
  /// artwork shows, or holds inside its second, stays. So does a key the
  /// precache holds by then: one made before this frame was drawn for the
  /// same picture at the same box, which shares the dropped one's decode or
  /// its load on its way, as a page taken back before its frame makes (Ruling
  /// 3C-62). A drop inside a build is evicted before anything is made again:
  /// the microtasks of a frame run after its post-frame callbacks.
  void _evictAfterFrame(Iterable<Object?> keys) {
    final evicted = [for (final key in keys) ?key];
    if (evicted.isEmpty) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final precache = _precache;
      for (final key in evicted) {
        if (precache?.keys.contains(key) ?? false) continue;
        ArtworkRegistry.evictUnheld(key);
      }
    });
  }

  /// What the art draws of [picture], each as it is precached, the one that fills
  /// the art, or lies at its end, first.
  ///
  /// - **A backdrop** covers its box, at the hero's decode scale.
  /// - **A poster on an upright art** covers that, in no more pixels than a
  ///   backdrop there has.
  /// - **A poster on any other** is never drawn stretched wide: its light fills the
  ///   art ([ArtworkKind.posterLight]), and the poster itself stands at the end,
  ///   where a backdrop would have its subject, if there is room.
  List<_Request> _drawnOf(HeroPicture picture) {
    _Request request(ArtworkKind kind, Size size, {double scale = 1}) => (
      url: picture.url,
      kind: kind,
      size: size,
      fit: kind == ArtworkKind.posterLight ? BoxFit.fill : BoxFit.cover,
      headers: picture.headers,
      decodeScale: scale,
    );
    final (:art, :backdrop, :posterFills, :card) = _places;
    if (picture.kind != ArtworkKind.poster) {
      return [request(ArtworkKind.backdrop, backdrop, scale: _artScale)];
    }
    if (posterFills) {
      return [request(ArtworkKind.poster, art, scale: _posterScaleOn(art))];
    }
    return [
      request(ArtworkKind.posterLight, art),
      if (card != null) request(ArtworkKind.poster, card.size),
    ];
  }

  /// The fraction of its drawn width at which a poster that covers [art] has as
  /// many pixels as a backdrop that covers it at the hero's scale.
  double _posterScaleOn(Size art) {
    double drawn(ArtworkKind kind) =>
        math.max(art.width, art.height * kind.nominalAspect!);
    return math.min(
      1,
      drawn(ArtworkKind.backdrop) *
          _artScale *
          math.sqrt(
            ArtworkKind.poster.nominalAspect! /
                ArtworkKind.backdrop.nominalAspect!,
          ) /
          drawn(ArtworkKind.poster),
    );
  }

  /// What the slot [index] shows. The first artwork keeps its element whatever
  /// a slot shows next, so it lets go of its decode by itself; a poster's card
  /// comes and goes ([_pointHidden]).
  Widget _drawBackdrop(int index) {
    final (:slide, :picture) = _slotBackdrops[index];
    final [under, ...cards] = _drawnOf(picture);
    final (:art, backdrop: _, posterFills: _, :card) = _places;
    NfArtwork artwork(_Request drawn, {bool marksFailure = true}) => NfArtwork(
      // A new one asks again.
      key: ValueKey<int>(_slotTries[index]),
      url: drawn.url.isEmpty ? null : drawn.url,
      kind: drawn.kind,
      width: drawn.size.width,
      height: drawn.size.height,
      fit: drawn.fit,
      alignment: drawn.kind == ArtworkKind.poster
          ? posterAlignment
          : Alignment.center,
      headers: drawn.headers,
      decodeScale: drawn.decodeScale,
      marksFailure: marksFailure,
      onFailed: hasStandIn(slide, picture)
          ? () => backdropFailed(picture.url)
          : () => _failedPictures.add(picture.url),
    );
    final colors = context.nf.colors;
    return Stack(
      children: [
        PositionedDirectional(
          end: 0,
          width: under.size.width,
          height: art.height,
          child: artwork(under),
        ),
        // A backdrop that ends before the art does goes over into black, from 1 dp
        // before it: where both begin within a pixel, that would be a light line.
        if (under.size.width < art.width)
          PositionedDirectional(
            end: 0,
            width: under.size.width + 1,
            height: art.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    for (final stop in pictureEdge)
                      colors.base.withValues(alpha: stop.alpha),
                  ],
                  stops: [for (final stop in pictureEdge) stop.at],
                ),
              ),
            ),
          ),
        for (final drawn in cards)
          PositionedDirectional(
            end: card!.end,
            top: card.top,
            child: ClipRRect(
              borderRadius: BorderRadius.all(
                Radius.circular(context.nf.radii.card),
              ),
              child: artwork(drawn, marksFailure: false),
            ),
          ),
      ],
    );
  }

  /// The two backdrop slots, the one under first, so
  /// that the one that shows paints over it (Ruling 3C-2). During a fade the
  /// incoming slot's opacity is the fade's, over the outgoing one at 1; at rest
  /// the slot that shows is at 1, and the other at 0.
  List<Widget> buildSlots() {
    final fading = _change == _Change.fading;
    Widget slot(int index) {
      final shows = index == _shownSlot;
      return FadeTransition(
        key: _slotKeys[index],
        opacity: shows
            ? (fading ? _fadeCurve : kAlwaysCompleteAnimation)
            : (fading ? kAlwaysCompleteAnimation : kAlwaysDismissedAnimation),
        // Off, the artwork holds nothing and fetches nothing until it shows,
        // and lets go of its decode as it turns off (`artwork_release.dart`):
        // no other gate is needed.
        child: TickerMode(
          enabled: _slotLive[index],
          child: RepaintBoundary(child: _drawBackdrop(index)),
        ),
      );
    }

    return [slot(1 - _shownSlot), slot(_shownSlot)];
  }

  /// The slide after [slide], after the last the first; the first after a
  /// slide no longer listed (-1).
  int _nextOf(int slide) => (slide + 1) % widget.slides.length;

  /// What a slot of [slide] shows: its picture, or none while its precache
  /// left no decode (Ruling 3C-33). `_start` asserts the hidden slot shows
  /// this, so the override goes through here for every slot that takes the
  /// slide.
  _Backdrop _backdropOf(NfHeroSlide slide) => (
    slide: slide,
    picture: _surfaceOnly.contains(slide.key)
        ? noHeroPicture
        : pictureOf(slide),
  );

  /// The one place the hidden slot is pointed: it takes [next], its tickers
  /// [live] or not. When [next] is not the slide a precache is for, the
  /// precache is evicted after this frame (Ruling 3C-29 (a)), and so is the card
  /// of a poster that leaves the slot, whose artwork goes with it (1F Ruling 18).
  /// It asks for no build: its callers do.
  void _pointHidden(_Backdrop next, {required bool live}) {
    final precache = _precache;
    if (precache != null && !_samePictures(precache.slide, next.slide)) {
      _dropPrecache();
    }
    final hidden = 1 - _shownSlot;
    if (!_sameBackdrop(_slotBackdrops[hidden], next)) {
      _drawnOf(_slotBackdrops[hidden].picture).skip(1).forEach(_evict);
    }
    _slotBackdrops[hidden] = next;
    _slotLive[hidden] = live;
  }

  /// Points the hidden slot at slide [index]: kept, held or not, when it shows
  /// that backdrop already, and otherwise hidden in the build that gives it
  /// the slide, so it lets go of what it showed at once and fetches nothing
  /// until it shows (Ruling 3C-40, N1).
  void _pointHiddenAt(int index) {
    final hidden = 1 - _shownSlot;
    final next = _backdropOf(widget.slides[index]);
    final keeps = _sameBackdrop(_slotBackdrops[hidden], next);
    _pointHidden(next, live: keeps && _slotLive[hidden]);
  }

  /// At rest the hidden slot holds the slide after the one that shows: a
  /// plain re-point, with no change (Ruling 3C-11).
  void _pointHiddenAtNext() => _pointHiddenAt(_nextOf(_current));

  /// The slot that shows takes [slide], the slide it shows, with the fields
  /// new slides gave it. Shown in another picture, its slot lets go of the
  /// decode it showed after this frame: a visible artwork that takes a new URL
  /// leaves its own in the image cache (1F Ruling 18).
  void _showSlide(NfHeroSlide slide) {
    final shown = _slotBackdrops[_shownSlot];
    final next = _backdropOf(slide);
    if (!_sameBackdrop(shown, next)) _drawnOf(shown.picture).forEach(_evict);
    _slotBackdrops[_shownSlot] = next;
  }

  /// Evicts what was drawn as [request] says, after this frame.
  void _evict(_Request request) => evictArtworkAfterFrame(
    url: request.url,
    kind: request.kind,
    size: request.size,
    fit: request.fit,
    headers: request.headers,
    decodeScale: request.decodeScale,
  );

  /// Forgets the precache, and evicts what it decoded after this frame: the
  /// hidden slot no longer points at its slide, or it was made for other
  /// boxes. The image cache drops a load still on its way with it. A surface,
  /// or a title, shown for its slide's failed precache goes with it.
  void _dropPrecache() {
    final precache = _precache!;
    _precache = null;
    _evictAfterFrame(precache.keys);
    _surfaceOnly.remove(precache.slide.key);
    _titleOnly.remove(precache.slide.key);
  }

  /// The slots at mount: the one that shows holds the current slide, live,
  /// and the other the next one, hidden.
  void _rest() {
    _slotBackdrops[_shownSlot] = _backdropOf(widget.slides[_current]);
    _slotLive[_shownSlot] = true;
    _pointHidden(_backdropOf(widget.slides[_nextOf(_current)]), live: false);
  }

  /// Ends a change, or a pointing of the hidden slot, where it stands: what it
  /// asked for after a frame does nothing, and a change that started reports
  /// `settled`.
  void _stop() {
    if (_change == _Change.fading || _change == _Change.settling) {
      _report(NfHeroTransitionPhase.settled);
    }
    _change = _Change.rest;
    _epoch++;
    _pointedAt = null;
    _pointedFrom = null;
    _asked = null;
    _fade.stop();
  }

  /// Pages to [to] (Ruling 3C-7).
  void _page(int to) {
    switch (_change) {
      case _Change.rest:
        // The hidden slot that already shows the asked backdrop, the asked
        // slide's or the same picture's, starts the change at once.
        if (_sameBackdrop(
          _slotBackdrops[1 - _shownSlot],
          _backdropOf(widget.slides[to]),
        )) {
          _start(to);
        } else {
          _point(to);
        }
      case _Change.pointing:
        _repoint(to);
      case _Change.fading:
        // The fade goes to its end now: the status listener ends it at once,
        // and the outgoing slot takes the asked slide.
        _asked = to;
        _cutFade();
      case _Change.settling:
        _asked = to;
    }
  }

  /// Points the hidden slot at [to] in a frame of its own, while it stays
  /// hidden, and starts the change to [to] once that frame is drawn (Ruling
  /// 3C-7). A held slot hides in that build as it takes [to], so its backdrop
  /// lets go of its decode at once and fetches nothing until it shows (Ruling
  /// 3C-40, N1); a slot that shows [to]'s backdrop already keeps it.
  void _point(int to) {
    final hidden = 1 - _shownSlot;
    _pointedFrom = (backdrop: _slotBackdrops[hidden], live: _slotLive[hidden]);
    _pointedAt = to;
    _change = _Change.pointing;
    final epoch = ++_epoch;
    setState(() => _pointHiddenAt(to));
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _epoch || _change != _Change.pointing) return;
      final slide = _pointedAt!;
      _pointedAt = null;
      _pointedFrom = null;
      _change = _Change.rest;
      _start(slide);
    });
  }

  /// A page while the hidden slot's own frame is still to come: the hidden
  /// slot is pointed at [to] instead, or, for the slide that shows, given back
  /// what it held, and nothing changes. No frame has drawn the slot in
  /// between: the frame's callback, which starts the change, follows its
  /// build. Given back, the hero rests again, and the next slide's precache,
  /// which the page dropped, is made again in a microtask, as after new slides
  /// at rest: a change the dwell's end asked for waits for it (Ruling 3C-62,
  /// I1).
  void _repoint(int to) {
    setState(() {
      if (to == _current) {
        final (:backdrop, :live) = _pointedFrom!;
        _pointHidden(backdrop, live: live);
        _pointedAt = null;
        _pointedFrom = null;
        _change = _Change.rest;
        scheduleMicrotask(_precacheNext);
      } else {
        _pointHidden(_backdropOf(widget.slides[to]), live: false);
        _pointedAt = to;
      }
    });
  }

  /// The change to [to], whose backdrop the hidden slot shows, starts (Ruling
  /// 3C-3).
  void _start(int to) {
    final slide = widget.slides[to];
    final backdrop = _backdropOf(slide);
    assert(
      _sameBackdrop(_slotBackdrops[1 - _shownSlot], backdrop),
      'the hidden slot shows the backdrop of $to',
    );
    // Before the hero asks for its first frame.
    _report(NfHeroTransitionPhase.start);
    _change = _Change.fading;
    _epoch++;
    _dwellOver = false;
    setState(() {
      // The content shows the incoming slide at once, and its slot comes to
      // the top with its tickers on, under the incoming slide, its key and
      // all: the same picture. The outgoing slot stays whole and live under
      // it.
      _current = to;
      _shownSlot = 1 - _shownSlot;
      _slotBackdrops[_shownSlot] = backdrop;
      _slotLive[_shownSlot] = true;
    });
    // The precache: its slide's, whose slot and logo now hold what it
    // decoded, which an eviction leaves; or another slide's, which nothing
    // shows, evicted after this frame.
    final precache = _precache;
    if (precache != null) {
      _precache = null;
      _evictAfterFrame(precache.keys);
    }
    // The surface, or the title, of a slide whose precache left no decode
    // lasts its turn.
    _surfaceOnly.retainWhere((key) => key == slide.key);
    _titleOnly.retainWhere((key) => key == slide.key);
    _logoFailed = null;
    // The fade first, so that it runs whatever the screen's callback does.
    _fade.forward(from: 0);
    _rotation.slideBecameCurrent();
    widget.onSlideChanged?.call(to);
  }

  /// Takes the running fade to its end now, for a page asked for during it: the
  /// status listener ends it at once.
  void _cutFade() {
    _cuts++;
    _fade.value = 1;
  }

  void _fadeStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && _change == _Change.fading) {
      _fadeEnd();
    }
  }

  /// The fade's last frame: its status listener, in the frame's transient
  /// callbacks, or a page that takes the fade to its end (Rulings 3C-3,
  /// 3C-29 (b) and 3C-30).
  void _fadeEnd() {
    _change = _Change.settling;
    _report(NfHeroTransitionPhase.fadeEnd);
    final outgoing = 1 - _shownSlot;
    final asked = _asked;
    final next = _backdropOf(
      widget.slides[asked != null && asked != _current
          ? asked
          : _nextOf(_current)],
    );
    setState(() {
      // Held when the next backdrop is the one it shows, its own slide's or
      // another slide's with the same picture: it keeps the decode, live at 0
      // under the other (Ruling 3C-29 (b); Ruling 3C-60, I1). Otherwise hidden
      // in the build that gives it the next backdrop: it lets go of its decode
      // at once, which leaves the image cache after this frame, and fetches
      // nothing until it shows.
      _pointHidden(next, live: _sameBackdrop(_slotBackdrops[outgoing], next));
    });
    _settleAfterTheNextFrame();
  }

  /// Asks for one more frame once this one is drawn, and settles once that
  /// one is (Ruling 3C-30): `ensureVisualUpdate` asks for none in a frame's
  /// transient callbacks, where the fade ends, nor in a build, so the frame is
  /// asked for after this one. The image cache lets go of an evicted decode in
  /// a callback after the frame that follows its eviction.
  void _settleAfterTheNextFrame() {
    final epoch = _epoch;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _epoch || _change != _Change.settling) return;
      SchedulerBinding.instance
        ..scheduleFrame()
        ..addPostFrameCallback((_) => _settle(epoch));
    });
  }

  /// The settle frame has been drawn. When the hidden slot shows the backdrop
  /// that comes next, the change is over, and a slide asked for during it
  /// starts its own change now, its backdrop in the hidden slot; else the next
  /// slide's precache starts, in a microtask, once the image cache has let go
  /// of what the change evicted (Ruling 3C-6). Otherwise, after a page asked
  /// for or taken back, or new slides, once the fade's end had pointed the
  /// slot, the slot is pointed there first, hidden, so it lets go of what it
  /// showed inside this change, and the change settles after that frame and
  /// the one after it. Nothing asks for a frame after `settled` (Ruling 3C-60,
  /// M2).
  void _settle(int epoch) {
    if (!mounted || epoch != _epoch || _change != _Change.settling) return;
    final asked = _asked;
    final to = asked != null && asked != _current ? asked : null;
    final hidden = 1 - _shownSlot;
    final next = _backdropOf(widget.slides[to ?? _nextOf(_current)]);
    if (!_sameBackdrop(_slotBackdrops[hidden], next)) {
      setState(() => _pointHidden(next, live: false));
      _settleAfterTheNextFrame();
      return;
    }
    // The same picture: the slot takes the slide's own key, and keeps its
    // decode.
    _pointHidden(next, live: _slotLive[hidden]);
    _change = _Change.rest;
    _asked = null;
    _report(NfHeroTransitionPhase.settled);
    if (to != null) {
      _start(to);
    } else {
      scheduleMicrotask(_precacheNext);
    }
  }

  /// A dwell was armed: the dwell's end has its change to come. Outside a
  /// change the next slide is precached, in a microtask, so a pause released
  /// in a build, or as an overlay is disposed, starts nothing there (Ruling
  /// 3C-6).
  void _dwellStarted() {
    _dwellOver = false;
    if (_change == _Change.rest) scheduleMicrotask(_precacheNext);
  }

  /// The dwell ended: the change to the next slide, once its precache has
  /// completed (Ruling 3C-4).
  void _dwellEnded() {
    _dwellOver = true;
    _changeWhenReady();
  }

  /// The change the dwell's end asked for, to the slide after the one that
  /// shows, after the last the first, once that slide's precache has
  /// completed. A pause that came since holds it: the pause's end arms a
  /// fresh dwell.
  void _changeWhenReady() {
    if (!_dwellOver ||
        !mounted ||
        !_rotation.rotating ||
        _change != _Change.rest ||
        _current < 0) {
      return;
    }
    final next = _nextOf(_current);
    final precache = _precache;
    if (precache == null ||
        !_samePictures(precache.slide, widget.slides[next])) {
      // None for it yet: one starts now, and the change waits for it.
      _precacheNext();
      return;
    }
    if (!precache.done) return;
    _dwellOver = false;
    _page(next);
  }

  /// The next slide's precache, when the hero rotates and no change is in
  /// progress, unless one is done or on its way for it (Ruling 3C-6).
  void _precacheNext() {
    if (!mounted ||
        !_rotation.rotating ||
        _change != _Change.rest ||
        _current < 0) {
      return;
    }
    final slides = widget.slides;
    final slide = slides[_nextOf(_current)];
    final made = _precache;
    if (made != null) {
      if (_samePictures(made.slide, slide)) {
        if (made.done) _changeWhenReady();
        return;
      }
      _dropPrecache();
    }
    // A turn where the hidden slot holds the next backdrop already, held, as
    // after every change of a two-slide hero, precaches the logo alone
    // (Ruling 3C-29 (b)).
    final hidden = 1 - _shownSlot;
    final held =
        _slotLive[hidden] &&
        _sameBackdrop(_slotBackdrops[hidden], _backdropOf(slide));
    final picture = pictureOf(slide);
    final pictures = held ? <_Request>[] : _drawnOf(picture);
    final _Request logo = (
      url: slide.logoUrl ?? '',
      kind: ArtworkKind.logo,
      size: _logoBox,
      fit: BoxFit.contain,
      headers: slide.logoHeaders,
      decodeScale: 1.0,
    );
    Object? keyOf(_Request request) => artworkKeyOf(
      context,
      url: request.url,
      kind: request.kind,
      size: request.size,
      fit: request.fit,
      headers: request.headers,
      decodeScale: request.decodeScale,
    );
    final precache = _precache = _Precache(
      slide,
      picture: picture,
      pictures: [for (final request in pictures) ?keyOf(request)],
      logo: keyOf(logo),
    );
    if (precache.pictures.isEmpty && precache.logo == null) {
      precache.done = true;
      _changeWhenReady();
      return;
    }
    unawaited(
      precacheEach([...pictures, logo]).then((_) => _precached(precache)),
    );
  }

  /// [precache] has completed. Ignored when its slide is no longer next.
  /// Otherwise it is done, and a backdrop with no finished decode shows its
  /// surface for its slide's turn, its slot given no URL, so the slide asks
  /// for no fetch while it shows (Ruling 3C-33): the hidden slot, which holds
  /// it, hidden, takes the slide again so, with no build of its own. A logo
  /// with no finished decode is marked so, and the content draws the slide's
  /// title as text for its turn, asking for no logo (Ruling 3C-67, M1); the
  /// content shows the slide only from its change's start, which builds it.
  /// Then the change the dwell's end asked for may start. A backdrop with no
  /// decode, of a slide with a poster, gives way to that ([backdropFailed]).
  void _precached(_Precache precache) {
    if (!mounted || !identical(_precache, precache)) return;
    precache.done = true;
    if (!precache.pictures.every(artworkIsCached)) {
      final (:slide, :picture) = (
        slide: precache.slide,
        picture: precache.picture,
      );
      if (hasStandIn(slide, picture)) {
        // Its poster is precached in its place, and the turn waits for that.
        _dropPrecache();
        backdropFailed(picture.url);
        _precacheNext();
        return;
      }
      _surfaceOnly.add(precache.slide.key);
      if (_slotBackdrops[1 - _shownSlot].slide.key == precache.slide.key) {
        _pointHidden(_backdropOf(precache.slide), live: false);
      }
    }
    final logo = precache.logo;
    if (logo != null && !artworkIsCached(logo)) {
      _titleOnly.add(precache.slide.key);
    }
    _changeWhenReady();
  }
}
