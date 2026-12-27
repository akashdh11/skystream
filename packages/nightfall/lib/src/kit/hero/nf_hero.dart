import 'dart:math' as math;
import 'dart:ui' show Color, Rect, Size, TextDirection;

import 'package:flutter/foundation.dart'
    show
        ValueChanged,
        ValueListenable,
        ValueNotifier,
        VoidCallback,
        mapEquals,
        mergeSort;
import 'package:flutter/gestures.dart' show DragEndDetails;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        BorderRadius,
        BoxDecoration,
        BoxFit,
        FontWeight,
        Radius,
        RoundedRectangleBorder,
        TextOverflow,
        TextStyle;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyEvent,
        KeyRepeatEvent,
        KeyUpEvent,
        LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Clip,
        ClipRRect,
        ClipRect,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        CustomClipper,
        DecoratedBox,
        Directionality,
        ExcludeSemantics,
        Flexible,
        Focus,
        FocusNode,
        FocusScopeNode,
        FocusTraversalGroup,
        FocusTraversalOrder,
        FocusTraversalPolicy,
        GestureDetector,
        IconData,
        IgnorePointer,
        KeyEventResult,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        NumericFocusOrder,
        PositionedDirectional,
        ReadingOrderTraversalPolicy,
        RepaintBoundary,
        Row,
        Semantics,
        SingleTickerProviderStateMixin,
        SizedBox,
        Stack,
        StackFit,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        TraversalDirection,
        ValueKey,
        ValueListenableBuilder,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../artwork/artwork_kind.dart' show ArtworkKind;
import '../../artwork/nf_artwork.dart' show NfArtwork;
import '../../artwork/precache_artwork.dart' show precacheArtwork;
import '../../focus/focus_engine.dart' show FocusEngine, focusPolicyOf;
import '../../focus/focus_group.dart'
    show BandReveal, FocusEntry, FocusGroup, FocusGroupKind;
import '../../focus/focus_memory.dart' show FocusMemory;
import '../../focus/reveal_policy.dart' show RevealPolicy;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../semantics/nf_live.dart' show NfLive;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_over_art.dart' show NfOverArt;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../controls/nf_art_ground.dart' show NfArtGround;
import '../controls/nf_button.dart' show NfButton, NfButtonSize, NfButtonStyle;
import '../controls/nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_label_width.dart' show nfTextSizeOf;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'hero_layout.dart' show HeroDashes, HeroFrame, HeroLayout;
import 'hero_meta_row.dart' show HeroMetaRow;
import 'hero_pauses.dart' show HeroPauses;
import 'hero_picture.dart' show HeroPicture, isSameHeroPicture;
import 'hero_scrim.dart' show HeroWords;
import 'hero_shade.dart' show HeroShade;
import 'hero_slots.dart' show HeroSlots;
import 'nf_hero_queue.dart' show NfHeroQueue;
import 'nf_hero_slide.dart' show NfHeroAction, NfHeroActionKind, NfHeroSlide;
import 'nf_pull_fill.dart' show NfPullFill;

// The keys of the hero's parts, which its tests find them by.
const ValueKey<String> _artKey = ValueKey<String>('nf.hero.art');
const ValueKey<String> _contentKey = ValueKey<String>('nf.hero.content');
const ValueKey<String> _titleKey = ValueKey<String>('nf.hero.title');
const ValueKey<String> _metaKey = ValueKey<String>('nf.hero.meta');
const ValueKey<String> _actionsKey = ValueKey<String>('nf.hero.actions');
const ValueKey<String> _shadeKey = ValueKey<String>('nf.hero.shade');
const ValueKey<String> _dashesKey = ValueKey<String>('nf.hero.dashes');
const ValueKey<String> _discsKey = ValueKey<String>('nf.hero.discs');
const ValueKey<String> _queueKey = ValueKey<String>('nf.hero.queue');
const ValueKey<String> _queuePanelKey = ValueKey<String>('nf.hero.queuePanel');
const ValueKey<String> _contentPlaceKey = ValueKey<String>(
  'nf.hero.contentPlace',
);

/// The room between the last dash and the first disc's box: 8 dp, so the disc,
/// centred in a box 16 dp wider than it, starts 16 dp after the dashes.
const double _discsGap = 8;

/// A dash of a slide that isn't shown: 3 : 1 on a white picture in the shade there,
/// and by its width and its colour still not the current one.
final Color _otherDash = NfOverArt.quiet.withValues(alpha: .65);

/// The hero's parts in its Tab order (Ruling 3C-62, m1; plan 3S, Task 3S-3):
/// the art, the actions, the discs (previous, next and the pause toggle), then
/// the queue. Each part carries its place in a `FocusTraversalOrder`, which
/// [_HeroTabOrder] sorts by.
const NumericFocusOrder _artOrder = NumericFocusOrder(0);
const NumericFocusOrder _actionsOrder = NumericFocusOrder(1);
const NumericFocusOrder _discsOrder = NumericFocusOrder(2);
const NumericFocusOrder _queueOrder = NumericFocusOrder(3);

/// The steps of an [NfHero]'s slide change, which [NfHero.transitionHook]
/// hears once each, in this order, for every change (plan 3C, Rulings 3C-3 and
/// 3C-30).
enum NfHeroTransitionPhase {
  /// The change starts, before the hero asks for its first frame: the content
  /// shows the incoming slide from that frame on.
  start,

  /// The incoming backdrop has faded in. It is heard in the frame the fade
  /// ends in, whose build hides or holds the outgoing slot.
  fadeEnd,

  /// The frame after the fade's last has been drawn, the one in which the
  /// image cache lets go of what the outgoing slot evicted: the change is
  /// over, and the hero asks for no frame after it. When the hidden slot has to
  /// be pointed at another backdrop as the change ends, after a page asked
  /// for or taken back while it settled, that frame and the one after it come
  /// first. A hero that leaves the tree in the middle of a change reports it
  /// as it goes.
  settled,
}

/// The hero of a browse page (D6; Rulings 3C-2, 3C-8 and 3C-9; plan 3S): the
/// backdrop of one slide at a time, from edge to edge and on a TV as a card,
/// and over it the slide's title or logo, its meta row and its actions, with a
/// dash for each slide.
///
/// It shows [initialSlide] first, and changes slide on its own every 5 s, after
/// the last back to the first, or by a page: a key on the art, a fling on it,
/// a screen reader's increase and decrease, or on a desktop previous, next and
/// the queue's thumbnails (Rulings 3C-4 and 3C-7; plan 3S, Task 3S-3).
///
/// ## The frame
///
/// Its size is decided by the layout before anything in it is built, and is
/// never measured (OV3 rule 5). [heightOf] gives the height, which a screen can
/// reserve before the hero has slides, and [artFrameOf] the art's inset and
/// corners, which a screen's skeleton draws its box by. Off a TV they come from
/// the window (`MediaQuery.sizeOf`), so the screen gives the hero the window's
/// width (R3-16), which its art fills. The content lies over the art (plan 3S,
/// decision 1). The hero's height is:
///
/// - **In a window under 480 dp tall:** 70 % of the window's.
/// - **Compact:** 60 % of it, 500 dp at most.
/// - **Medium and expanded:** 65 % of it, 620 dp at most.
/// - **Large:** 72 % of it, 640 dp at most.
/// - **A TV:** 280 dp (the board's 560 px). Its art is a card with corners of
///   16 dp, a gutter in from each side of the width its parent gives it, which
///   it reads through a `LayoutBuilder`: a TV's page starts in from the rail
///   (Ruling 3C-37).
///
/// It is never less than what lies over the art's top ([contentTopInset]), one
/// line of the title, the actions and the dashes take at the page's text scale.
/// In large text it is as high as the words need, up to three quarters of the
/// window; a low one it may fill but for a strip of what follows.
///
/// ## The content
///
/// It is laid from the art's bottom up: the dashes, the actions, the meta row,
/// the title or the logo. Each line is as high as the slide's own, so what is
/// over a title of one line, or over a flat logo, is picture, and the actions stay
/// where they are as the hero pages. The gaps and the greatest width are the boards'
/// (`HeroFrame`). It starts on the page's gutter, as the rows under the hero
/// do, and on the side of a cutout it keeps a gutter clear of it; in a TV's
/// card it lies 32 dp in from the sides.
///
/// - **The title:** `display` at 700, text-1, in two lines at most with an
///   ellipsis, in its own case (R3-14). It grows 1.3 times at the most with the
///   person's text size, and in large text it has a third line, but not in a
///   window under 480 dp tall (plan 7C).
/// - **The logo,** in the title's place where the slide has one: an `NfArtwork`
///   of the logo kind, contained in a box of 300 × 140 dp at its bottom start: a
///   flat one stands on the meta row as a tall one does, and grows upwards.
///   Its place is empty while it loads, with no box on the art, and the logo
///   fades in there. One that fails gives its place to the title, and so does
///   one whose precache left no decode, which is not asked for (Ruling 3C-67),
///   each for its slide's turn.
/// - **The meta row** (`HeroMetaRow`): the provider in a filled badge, the type
///   in an outlined one, the genres, the calendar with the year, and the star
///   with the rating, those that the slide has. In large text only whole genres
///   stand there, as many as have the room.
/// - **The actions** (`actionsFor`): a primary action is a filled `NfButton`, a
///   secondary one a tonal `NfButton`, and an icon action a tonal
///   `NfIconButton`, its toggle with it; all large, 12 dp apart. The row is one
///   line: a labelled button's label ends in an ellipsis before the row
///   overflows, and its icon stays. A TV's hero has none, and asks for none:
///   the card is its one stop (plan 3S, decision 6).
///
/// Where the content does not fit, parts of it go, in order and for every slide
/// at once, until it does (plan 3S, decision 3): the logo's box shrinks to two
/// lines of the title, the meta row goes, and the title keeps one line. A window
/// under 480 dp tall gives up the title's second line before either, and the logo's
/// box goes on to that one line before the meta row goes. In large text its third
/// line goes first, and its second one last of all, in every window. The actions
/// and the dashes never go.
///
/// A screen that lays something over the art's top, as Home's header lies over
/// the hero on a phone, gives its foot as [contentTopInset]: the content keeps
/// clear of that too, its own foot where it was (plan 3E, Ruling 3E-47(a)).
///
/// The words are for the eye: a screen reader hears them in the art's name,
/// and a tap on them is the art's.
///
/// ## The art
///
/// Two backdrop slots, keyed `nf.hero.slot.0` and `nf.hero.slot.1`, are the
/// only slides ever mounted (Ruling 3C-2). Each is a `FadeTransition` over a
/// `TickerMode` over a `RepaintBoundary` over the slide's backdrop, an
/// `NfArtwork` decoded for the art's box with the slide's headers, at
/// [backdropDecodeScale] of its drawn width (1 unless given). At rest the
/// slot that shows holds the current slide, at opacity 1 with its tickers on,
/// and paints over the other, which holds the next slide, after the last back
/// to the first, at opacity 0 with its tickers off: hidden, it holds nothing
/// and fetches nothing. The other is held instead, its tickers on, when the
/// next slide's backdrop is the one it showed last (below). Each slot holds the
/// backdrop it shows, the slide's key, URL and headers, and not a place in the
/// slides.
///
/// Over the backdrop lies a shade of `NfColors.base`, which is black, only
/// where something needs it (the owner, 26 December 2026): the picture is seen at
/// its own brightness over the most of its area. Behind the words it comes softly
/// over the title and runs out as softly past their end (`sideShadeOf`), and on a
/// phone held upright, where they are as wide as the art, it goes over all of it.
/// The rest runs down the art (`heroShadeOf`): under the system's bar and the words
/// that a screen lays over the art's top ([wordsAboveFoot]) a light one, and at the
/// very foot the picture goes over into the page's black. Nothing has a shadow or a
/// rim: the shade is as high and as wide as the words of the slide that shows, and
/// goes softly over to the next one's (`HeroShade`), the buttons and the discs lie on
/// a see-through black (`NfArtGround`), and the queue on a panel of it. So all of it
/// reads on any picture, a plain white one among them.
///
/// Over it lie the dashes, at the art's bottom start under the content: the
/// current one in the accent and the others in a white at 65 %, 4 dp high, 3 on
/// a TV, the current one longer. A hero of one slide has none, and a screen
/// reader hears none.
///
/// ## A change
///
/// A change from one slide to the next runs in four steps (Rulings 3C-3,
/// 3C-29 and 3C-30), and [transitionHook] hears each:
///
/// 1. **Start.** The hook hears `start` before the hero asks for a frame. The
///    content shows the incoming slide at once, with no animation, and
///    [onSlideChanged] is called. The slot that holds the incoming slide turns
///    its tickers on and moves above the other: the two keyed slots change
///    places, and neither is built anew.
/// 2. **The fade.** The incoming backdrop alone fades in, 0 to 1 over
///    `NfMotion.enter` (400 ms) on `enterCurve`, over the outgoing one, which
///    stays whole and live under it. Reduce Motion keeps the fade, which is a
///    fade and no movement.
/// 3. **The fade's end,** heard as `fadeEnd` in the frame the fade completes
///    in. In that frame's build the outgoing slot goes to 0, hides and takes
///    the slide after the new current one, so its backdrop lets go of its
///    decode at once, and the decode leaves the image cache after the frame.
///    When that slide's backdrop is the one it shows, the same URL with the same
///    headers, as at every change of a two-slide hero, after a page back by
///    one, or for another slide with the same picture, it keeps it instead,
///    held with its tickers on: it lets go of nothing, and the next change
///    shows it at once (Ruling 3C-60, I1). So two backdrops at most are ever
///    decoded.
/// 4. **The settle frame.** After that frame the hero asks for one more, in
///    which the image cache lets go of the decode it evicted, and the hook
///    hears `settled` once it is drawn. It asks for it whether or not anything
///    was evicted, so a change between slides with no backdrop settles too.
///    When a page asked for or taken back while the change settled leaves the
///    hidden slot on another backdrop than the one to come, the slot is
///    pointed there first, hidden, and `settled` comes after that frame and
///    the one after it (Ruling 3C-60, M2).
///
/// A hero that leaves the tree in the middle of a change reports `settled`.
/// After it the hero asks for no frame: nothing of its own animates at rest.
/// On a large window the queue's thumbnails draw their own load fades, as any
/// `NfArtwork` does, when a change gives them pictures not yet loaded (Ruling
/// 3C-62, m2).
///
/// ## The rotation
///
/// A slide is current for 5 s from its change's start, on a one-shot timer,
/// so changes start 5 s apart (Ruling 3C-4). Nothing is armed until first
/// focus has landed, a frame after mount, so a hero focused at launch, as on
/// TV Home, is paused before anything is armed (Ruling 3C-31). A hero of one
/// slide never rotates.
///
/// It does not rotate on its own while any of these holds (Ruling 3C-5): focus
/// is inside it and shown; under half of it is in its vertical scroll view's
/// viewport; its `TickerMode` is off; a kit overlay is open, or its route is
/// not the current one; the app is not resumed (no state yet reads as
/// resumed); a minute has passed with no key or pointer event; Reduce Motion
/// is on; a screen reader is on; a mouse is over it, where a finger or a pen
/// holds nothing; or the person pressed the pause toggle. Each holds on its
/// own: a mouse that leaves ends no other pause (plan 3S, decision 7). A pause
/// never cuts a fade short, its end starts a fresh 5 s, and a pause or a
/// resume that changes nothing on screen asks for no frame: the signals are
/// read by a small widget of their own, which rebuilds none of the content.
///
/// While it rotates and no change is in progress, the next slide's backdrop
/// and logo are precached at the art's and the logo's boxes, and the change
/// at the dwell's end waits for them, so the incoming backdrop shows on its
/// first frame from the memory cache, with no fade of its own (Ruling 3C-6). A
/// backdrop whose precache leaves no decode shows its surface for its slide's
/// turn, and a logo's the title, and neither fetches anything while it shows,
/// new slides in that turn included (Rulings 3C-33, 3C-67 and 3C-68). Every
/// key the hero no longer needs is evicted after the frame that stopped
/// needing it: a precache the hidden slot no longer points at, the outgoing
/// logo at a change's start, and a thumbnail that left the queue (Rulings
/// 3C-29 and 3C-32). So the image cache holds at most the current backdrop
/// and logo, the next backdrop and logo, and on a large window the thumbnails
/// that the queue shows, at their own size.
///
/// ## New slides
///
/// New [slides] keep the slide that shows by its key, its index following.
/// When it is gone, the hero changes to the new first slide with the fade,
/// showing the slide it showed until that change starts. The hidden slot is
/// pointed at the new next slide in a frame of its own, with no change; a slot
/// that was held hides in that build (Rulings 3C-11 and 3C-40, N1).
///
/// ## On large windows: previous, next and the queue; off a TV: the pause
///
/// They show for two slides or more, each when it is given its words:
///
/// - **The queue** ([queueLabel]; H10), an [NfHeroQueue], stands at the art's
///   bottom end, as far in as the words are at its start and as far up as the
///   dashes: the heading, and as many of the next slides as fit beside the
///   words' box, four at most. It never lies over the words: it gives up
///   thumbnails first, and goes when not even two fit, or when it would reach
///   what lies over the art's top.
/// - **The discs,** `NfIconButton`s of the floating style beside each other:
///   previous, next and the pause toggle. On a large window they stand at the end
///   of the queue's heading, size M, and without a queue after the dashes, centred
///   on them, size S.
/// - **Previous and next** ([previousLabel] and [nextLabel]; H9), stops
///   `'<id>.previous'` and `'<id>.next'`, page by one and wrap, as the rotation
///   does.
/// - **The pause toggle** ([pauseLabel] and [playLabel]; decision 7), stop
///   `'<id>.pause'`, is the last of the discs. A phone and a tablet have it alone:
///   it stands at the art's end, level with the dashes, size S, with a whole touch
///   target round it (plan 7C, R7). A TV has none: focus in the hero holds it.
///   Its glyph is pause or play and its tooltip what a press does. It holds the
///   rotation until it is pressed again, and is absent under Reduce Motion and
///   under a screen reader, which hold the rotation already: a person's pause
///   keeps its state meanwhile. Where it is absent the other two stand together,
///   and nothing else moves (Rulings 3C-10, 3C-56 and 3C-62). A hero built again
///   starts as [initiallyPaused] says: a page that keeps its slide keeps the pause
///   too, by [onPausedChanged].
///
/// ## Paging
///
/// A page goes to the slide after the one that shows, or the one before, and
/// never wraps: by a key on the art (under Focus), a fling on the art toward
/// the start, for the next slide, or toward the end, for the one before, and
/// the art's increase and decrease for a screen reader. Previous and next do
/// wrap, and a thumbnail of the queue pages to its own slide.
///
/// - **A page during a fade** takes the fade to its end. The change settles as
///   above, the outgoing slot taking the asked slide, or keeping it when its
///   backdrop is the one it shows, and the change to it starts as it settles.
/// - **A page to a slide the hidden slot doesn't hold** points the hidden slot
///   at it in a frame of its own, while it stays hidden, so it fetches nothing
///   until it shows. A slot that was held hides in that build as it takes the
///   asked slide, and lets go of its decode at once (Ruling 3C-40, N1). The
///   change starts once that frame is drawn, and its fade in the next.
/// - **A screen reader's page** is announced: the reader hears the art's name
///   for the slide it goes to (Ruling 3C-60, M3), by previous and next too. A
///   page by a key or a fling announces nothing.
///
/// ## Focus
///
/// The hero is a `FocusGroup` of the band kind under its [id], entered on the
/// stop focused last in it, which scrolls its page back to the start when it
/// takes focus (`RevealPolicy.pageStart`), in the scroll view nearest above
/// it, though a page group lies between the two (Ruling 3C-67). It holds the
/// art, one control of the artwork kind with the stop `'<id>.art'`, whose tap
/// and OK call [onOpen] with the slide that shows, and off a TV a row group
/// `'<id>.actions'` of the actions' stops, `'<id>.<action id>'`. On keyboard
/// focus the art, which reaches the window's edges, wears the inset ring, and
/// on a TV the card wears the artwork ring round it; it never grows, and under
/// Reduce Motion the ring is there at once.
///
/// The art's own keys, on every device, in start and end terms (Rulings 3C-7
/// and 3C-9; R3-10):
///
/// - The end direction, Right in left-to-right text, pages to the next slide,
///   and on the last slide is used and does nothing. The start direction pages
///   to the slide before, and on the first is left to the focus engine, whose
///   edge rule enters the rail. A key repeat of either is used and does
///   nothing, so a held arrow pages once.
/// - Up calls [onUp], and is used when it says it moved focus; otherwise the
///   focus engine has it.
/// - Down focuses the first action that can take focus, and with none, as on a
///   TV, is the focus engine's.
/// - OK calls [onOpen], a held one once.
///
/// Up on an action focuses the art: the art lies under the actions, so the
/// engine's geometry cannot tell above from inside. The start direction from
/// the first action reaches the edge rule through the row, and Down leaves
/// the band for what lies below it. An arrow pressed with a modifier steers
/// nothing, as the focus engine reads it.
///
/// On a large window with the queue or the discs (Ruling 3C-62; plan 3S, Task
/// 3S-3):
///
/// - Tab goes through the art, the actions in their order, previous, next, the
///   toggle, then the thumbnails, and Shift+Tab back, wherever each sits.
/// - The end direction on the last action focuses the first thumbnail, and the
///   start direction on that one the last action. The start and end directions
///   walk the thumbnails, Up goes to the toggle over them, else to next, else to
///   the art, and Down leaves the band.
/// - The start and end directions walk the discs too, and the start direction on
///   the first focuses the last action. In the queue's heading Up on a disc
///   focuses the art, and Down the thumbnails, on the one focused last, else the
///   one under the toggle. After the dashes Down on an action focuses the toggle,
///   else previous; Up on a disc goes back to the actions, on the one focused last,
///   else the first, and Down leaves the band.
///
/// Elsewhere the pause toggle alone is such a disc, and the rest is as above.
///
/// ## Semantics
///
/// The art is a button named `'<semanticLabel ?? title>, <position>'`, the
/// position from [positionLabel], "1 of 3", which offers increase while a
/// slide comes after the one that shows and decrease while one comes before
/// it. The actions are buttons of their own. A screen reader goes through the
/// parts in Tab's order, the art and so the title first, wherever they lie.
///
/// The hero is one `RepaintBoundary`, and each slot another.
class NfHero extends StatefulWidget {
  /// A hero `id` of [slides], showing [initialSlide], whose art is named with
  /// [positionLabel] and opens a slide with [onOpen].
  const NfHero({
    super.key,
    required this.id,
    required this.slides,
    required this.positionLabel,
    this.actionsFor,
    this.onOpen,
    this.onUp,
    this.onSlideChanged,
    this.initialSlide = 0,
    this.onPausedChanged,
    this.initiallyPaused = false,
    this.queueLabel,
    this.pauseLabel,
    this.playLabel,
    this.previousLabel,
    this.nextLabel,
    this.contentTopInset = 0,
    this.coveredTop,
    this.wordsAboveFoot = 0,
    this.smallWordsAboveFoot = 0,
    this.backdropDecodeScale = 1,
  }) : assert(initialSlide >= 0, 'a slide is counted from 0'),
       assert(contentTopInset >= 0, 'an inset is a height'),
       assert(
         wordsAboveFoot >= 0 && smallWordsAboveFoot >= 0,
         'a foot is a height',
       ),
       assert(
         backdropDecodeScale > 0 && backdropDecodeScale <= 1,
         'a decode scale is a fraction of the drawn width: above 0, 1 at most',
       );

  /// How far down the art the screen lays something over it, in dp: the foot of
  /// everything there, which the words keep clear of (plan 3E, Ruling
  /// 3E-47(a)), as Home's provider pill on a phone. 0, the default, for
  /// nothing.
  final double contentTopInset;

  /// How far down the art a band of controls that the screen lays over it reaches,
  /// where that is further than [contentTopInset], beside the words: the arrows take
  /// the hero to begin under it, so Down from there comes to the hero. Null, the
  /// default, for [contentTopInset].
  final double? coveredTop;

  /// How far down the art the last of the large words that the screen lays over its
  /// top without a ground of their own end, a wordmark's say, and the last of the
  /// small ones: the art's shade there is as dark as they need. 0, the default, for
  /// none. A TV's art has nothing over it.
  final double wordsAboveFoot;
  final double smallWordsAboveFoot;

  /// The fraction of the art's drawn width that each slide's backdrop is
  /// decoded at (`NfArtwork.decodeScale`), in both slots and in the next
  /// slide's precache, and never in a logo or a queue thumbnail: 1, the
  /// default, decodes them as large as they are drawn. Under the scrim a
  /// backdrop decoded at ¾ looks the same and holds about 44 % less, which a
  /// TV of the low RAM class takes (plan 3E's lever 2, Ruling 3E-24). A scale
  /// given anew lets the next slide's precache go, as new boxes do, and the
  /// dwell's change makes it again at the new scale.
  final double backdropDecodeScale;

  /// The heading over the desktop queue's thumbnails, as it is written: "Up
  /// next". With one, the queue shows on large windows, for two
  /// slides or more, where it has room; null for none. A parameter, because the
  /// kit holds no strings.
  final String? queueLabel;

  /// The pause toggle's tooltip and name while the hero rotates: what a press
  /// does, "Pause slideshow". With [playLabel], the toggle shows off a TV; null
  /// for none.
  final String? pauseLabel;

  /// The pause toggle's tooltip and name while a person's pause holds the
  /// hero: what a press does, "Play slideshow".
  final String? playLabel;

  /// The names and tooltips of the discs that page the hero back and forward on
  /// a large window, "Previous slide" and "Next slide", which show for two slides
  /// or more; null, either of them, for neither.
  final String? previousLabel;
  final String? nextLabel;

  /// The hero's name: its focus group's id, unique among the groups of its
  /// route, and the prefix of its stops.
  final String id;

  /// The slides, one at least. Only the one that shows and the next are ever
  /// mounted.
  final List<NfHeroSlide> slides;

  /// The position a screen reader hears after the art's name: "1 of 3" for
  /// `number` 1 of `count` 3. It is a parameter because the kit holds no
  /// strings.
  final String Function(int number, int count) positionLabel;

  /// The actions of the slide at an index, in their row, or null for none. A
  /// TV's hero has no actions and never asks.
  final List<NfHeroAction> Function(int slide)? actionsFor;

  /// Called with the index of the slide that shows when the art is tapped or
  /// activated by a key, or null for no action.
  final ValueChanged<int>? onOpen;

  /// Called with Up on the art, to move focus where the screen wants it, such
  /// as its tabs: true when it moved focus, which uses the key. False, or no
  /// [onUp], leaves the key to the focus engine (Ruling 3C-9).
  final bool Function()? onUp;

  /// Called at each change's start with the index of the slide it goes to,
  /// which the content shows from then on.
  final ValueChanged<int>? onSlideChanged;

  /// The index of the slide shown first.
  final int initialSlide;

  /// Called at each press of the pause toggle with whether the person's pause
  /// now holds the hero.
  final ValueChanged<bool>? onPausedChanged;

  /// Whether a person's pause holds the hero from the start, as it did the one
  /// before it: the toggle shows play.
  final bool initiallyPaused;

  /// The debug hook (D6): called at each step of every change, in debug and
  /// profile builds, never in release.
  ///
  /// It hears [NfHeroTransitionPhase.start] before the hero asks for the
  /// change's first frame, [NfHeroTransitionPhase.fadeEnd] in the frame its
  /// fade ends in, and [NfHeroTransitionPhase.settled] once the frame after
  /// that has been drawn, or as a hero leaves the tree in the middle of a
  /// change. The kit's perf suites count the frames asked for outside that
  /// span (Ruling 3C-25), and the hero asks for none after `settled`; on a
  /// large window the queue's thumbnails draw their own load fades. A page to
  /// a slide the hidden slot doesn't hold asks for one frame before `start`:
  /// the frame that points the hidden slot at it (Ruling 3C-60, M2). Every
  /// hero calls it, so it is the suite's to set and to clear.
  static void Function(NfHeroTransitionPhase phase)? transitionHook;

  /// The hero's height on the layout of [context] (plan 3S, decision 1), which
  /// the hero's own matches when it is given the same [contentTopInset]. A
  /// screen that holds the hero's place asks for it. A TV's is 280 dp, whatever
  /// the width.
  ///
  /// It makes [context] depend on the theme, the text direction, the text scale
  /// and the window's size and cutouts, which it reads.
  static double heightOf(BuildContext context, {double contentTopInset = 0}) =>
      HeroLayout.of(context, topInset: contentTopInset).size.height;

  /// How far down the hero its first line can start on the layout of [context],
  /// whatever a slide holds: the top of two title lines, three in large text, or
  /// of a logo, with the meta row under them, as far as the hero has room for
  /// them. The lines are the style's: with the higher
  /// ones of Hindi, Kannada or Arabic the words can start a little higher in
  /// large text. [contentTopInset] is the hero's own.
  ///
  /// A header that lies over the hero's top while the page scrolls under it
  /// takes its colour by it, before a word gets there. It makes [context]
  /// depend on what [heightOf] does.
  static double wordsTopOf(
    BuildContext context, {
    double contentTopInset = 0,
  }) => HeroLayout.of(
    context,
    logo: true,
    meta: true,
    topInset: contentTopInset,
  ).titleTop;

  /// The room at the hero's end that nothing of its own reaches on the layout
  /// of [context], whatever a slide holds: `width` from the end inset to beside
  /// the words, and `foot` how far down the hero it goes, to the queue on a large
  /// window, else to its end. [contentTopInset] is the hero's own.
  ///
  /// A header whose line may come and go puts it there, and the words keep the
  /// room under it. It makes [context] depend on what [heightOf] does.
  static ({double width, double foot}) clearEndOf(
    BuildContext context, {
    double contentTopInset = 0,
  }) => HeroLayout.of(
    context,
    logo: true,
    meta: true,
    topInset: contentTopInset,
    next: NfHeroQueue.most,
  ).clearEnd;

  /// The art's frame on the layout of [context] (R3-16; Ruling 3C-8): how far
  /// in from each side of the hero the art lies, `inset`, and the radius of
  /// its corners, `radius`. Both are 0 off a TV, where the art runs from edge
  /// to edge. A TV's is a card, a gutter in from each side of the width its
  /// parent gives the hero, with corners of 16 dp.
  ///
  /// The hero lays its own art out by it, and a screen's skeleton that holds
  /// the hero's place draws its box by it, so the art lands where the box was
  /// (OV3 rule 5; plan 3F, Ruling 3F-72).
  static ({double inset, double radius}) artFrameOf(BuildContext context) =>
      HeroLayout.artFrameOf(context);

  @override
  State<NfHero> createState() => _NfHeroState();
}

class _NfHeroState extends State<NfHero>
    with SingleTickerProviderStateMixin, HeroSlots {
  /// Whether a person's pause holds the rotation (Ruling 3C-10): the toggle
  /// listens, so a press rebuilds the toggle alone.
  late final ValueNotifier<bool> _personPaused = ValueNotifier<bool>(
    widget.initiallyPaused,
  );

  /// The logo the content showed last, with the box it was decoded at, and
  /// the thumbnails the queue showed last: what goes when they are no longer
  /// shown (Ruling 3C-32).
  ({String url, Map<String, String>? headers, Size box})? _logoShown;
  List<HeroPicture> _thumbsShown = const [];

  /// How wide each logo that was drawn is for each of its height, by its address:
  /// the shade alone goes by it, so nothing else is built again.
  final ValueNotifier<Map<String, double>> _logoShapes = ValueNotifier(
    const {},
  );

  /// The hero's Tab order, over the policy its band installs (Ruling 3C-62),
  /// and that policy when there is no focus engine, as `FocusGroup` makes it.
  _HeroTabOrder? _tabOrder;
  ReadingOrderTraversalPolicy? _readingOrder;

  /// How many thumbnails the queue shows on the layout built last, 0 for no
  /// queue: what the keys go by, and where the discs stand.
  int _queued = 0;

  /// The discs of [layout], by the last part of their stops, in their order:
  /// those whose labels are given, for two slides or more. The pause toggle is
  /// among them where it could show, and may be absent all the same
  /// ([_PauseToggle]).
  List<String> _discsOn(HeroLayout layout) => [
    if (widget.slides.length >= 2 && layout.frame != HeroFrame.tv) ...[
      if (layout.frame == HeroFrame.large &&
          widget.previousLabel != null &&
          widget.nextLabel != null) ...[
        'previous',
        'next',
      ],
      if (widget.pauseLabel != null && widget.playLabel != null) 'pause',
    ],
  ];

  /// The layout at [context], which holds for every slide: a line that one of
  /// them has counts for all, so that nothing moves as the hero pages. [tvWidth] is
  /// the width a TV's hero is given.
  HeroLayout _layoutAt(BuildContext context, {double? tvWidth}) {
    final slides = widget.slides;
    return HeroLayout.of(
      context,
      logo: slides.any((slide) => slide.logoUrl?.isNotEmpty ?? false),
      meta: slides.any(HeroMetaRow.has),
      titles: slides.map((slide) => slide.title),
      topInset: widget.contentTopInset,
      tvWidth: tvWidth,
      // Every slide but the one that shows comes next; a one-slide hero has
      // nothing to queue (Ruling 3C-62).
      next: widget.queueLabel == null ? 0 : slides.length - 1,
    );
  }

  /// The hero's Tab order over the policy that the band's group installs: the
  /// focus engine's, which every move goes on to (Ruling 3C-62).
  _HeroTabOrder _tabOrderOf(BuildContext context) {
    final around =
        focusPolicyOf(context) ??
        (_readingOrder ??= ReadingOrderTraversalPolicy());
    final order = _tabOrder;
    if (order != null && identical(order.around, around)) return order;
    return _tabOrder = _HeroTabOrder(around);
  }

  @override
  void dispose() {
    _personPaused.dispose();
    _logoShapes.dispose();
    super.dispose();
  }

  // The hero's one call of `precacheArtwork`, in a loop over its next slide's
  // backdrop and logo (Ruling 3C-24), each at its own decode scale: the
  // backdrop's the hero's, the logo's whole.
  @override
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
  ) => Future.wait<void>([
    for (final request in requests)
      precacheArtwork(
        context,
        url: request.url,
        kind: request.kind,
        size: request.size,
        fit: request.fit,
        headers: request.headers,
        decodeScale: request.decodeScale,
      ),
  ]);

  /// A press of the pause toggle: a person's pause, or its end, which
  /// `HeroPauses` holds or releases as it hears it.
  void _togglePause() {
    final paused = _personPaused.value = !_personPaused.value;
    widget.onPausedChanged?.call(paused);
  }

  /// Notes what the content and the queue show in this build, and evicts
  /// after this frame what they no longer show: the logo the content showed,
  /// as at a change's start, and each thumbnail that left the queue (Ruling
  /// 3C-32). An `NfArtwork` that takes a new URL leaves its old key in the
  /// image cache, and so does one that leaves the tree (1F Ruling 18).
  void _noteShown(NfHeroSlide slide, HeroLayout layout) {
    final url = _logoOf(slide) ?? '';
    final logo = url.isEmpty
        ? null
        : (url: url, headers: slide.logoHeaders, box: layout.logo);
    final left = _logoShown;
    if (left != null &&
        (logo == null ||
            left.url != logo.url ||
            !mapEquals(left.headers ?? const {}, logo.headers ?? const {}))) {
      evictArtworkAfterFrame(
        url: left.url,
        kind: ArtworkKind.logo,
        size: left.box,
        fit: BoxFit.contain,
        headers: left.headers,
      );
    }
    _logoShown = logo;
    final slides = widget.slides;
    final thumbs = [
      for (final index in NfHeroQueue.upNext(
        shownSlide,
        slides.length,
        layout.queue,
      ))
        if (pictureOf(slides[index]) case final picture
            when picture.url.isNotEmpty)
          picture,
    ];
    for (final gone in _thumbsShown) {
      if (!thumbs.any((thumb) => isSameHeroPicture(thumb, gone))) {
        evictArtworkAfterFrame(
          url: gone.url,
          kind: gone.kind,
          size: NfHeroQueue.thumbnail,
          headers: gone.headers,
        );
      }
    }
    _thumbsShown = thumbs;
  }

  /// The logo the content shows for [slide]: its own, or none while its
  /// precache left no decode, for its turn, so the title is drawn instead
  /// (Ruling 3C-67, M1).
  String? _logoOf(NfHeroSlide slide) => titleOnly(slide) ? null : slide.logoUrl;

  /// Whether the text runs left to right where the hero is, read with no
  /// dependency: the start of a page's keys and flings is its left.
  bool get _ltr =>
      (context.getInheritedWidgetOfExactType<Directionality>()?.textDirection ??
          TextDirection.ltr) ==
      TextDirection.ltr;

  /// The art's keys (Rulings 3C-7 and 3C-9).
  KeyEventResult _artKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _modified) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final end = _ltr
        ? LogicalKeyboardKey.arrowRight
        : LogicalKeyboardKey.arrowLeft;
    final start = _ltr
        ? LogicalKeyboardKey.arrowLeft
        : LogicalKeyboardKey.arrowRight;
    if (key == end || key == start) {
      // A held arrow pages once: its repeats are used, and do nothing.
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      if (key == end) {
        // On the last slide the press is used, and focus stays.
        pageForward();
        return KeyEventResult.handled;
      }
      // On the first, the press is the focus engine's, whose edge rule enters
      // the rail.
      return pageBack() ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      return (widget.onUp?.call() ?? false)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      return _focusFirstAction(node)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  /// The actions' keys: Up focuses the art, under them (Ruling 3C-9); Down
  /// the pause toggle, else previous, where they stand under them; and the
  /// end direction on the last action the queue's first thumbnail, where it
  /// shows (Ruling 3C-62). A key none of them can use is the focus engine's.
  KeyEventResult _actionKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _modified) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final List<String> to;
    if (key == LogicalKeyboardKey.arrowUp) {
      to = ['${widget.id}.art'];
    } else if (key == LogicalKeyboardKey.arrowDown && _queued == 0) {
      to = ['${widget.id}.pause', '${widget.id}.previous'];
    } else if (key == _endKey && _onLastAction(node)) {
      to = ['${widget.id}.queue.0'];
    } else {
      return KeyEventResult.ignored;
    }
    return _focusFirstOf(node, to)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// The discs' keys (Ruling 3C-62), by where they stand. In the queue's heading
  /// Down goes to the thumbnails, on the one focused last, else the one under the
  /// pause toggle, and Up to the art. After the dashes, Up goes back to the
  /// actions, on the one focused last, else the first that can take focus, and
  /// Down is the focus engine's, which leaves the band. In both the start and end
  /// directions walk the discs, the start direction on the first focuses the last
  /// action, and nothing lies beyond the last.
  KeyEventResult _discKeyEvent(
    FocusNode node,
    KeyEvent event,
    List<String> discs,
  ) {
    if (event is KeyUpEvent || _modified) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final queued = _queued > 0;
    final stops = [for (final disc in discs) '${widget.id}.$disc'];
    final at = stops.indexOf(_lastStop(node, 'discs') ?? '');
    final List<String> to;
    if (key == LogicalKeyboardKey.arrowUp) {
      to = queued
          ? ['${widget.id}.art']
          : [?_lastStop(node, 'actions'), ..._actionStops];
    } else if (key == LogicalKeyboardKey.arrowDown && queued) {
      to = [
        ?_lastStop(node, 'queue'),
        for (var k = _queued - 1; k >= 0; k--) '${widget.id}.queue.$k',
      ];
    } else if (key == _startKey) {
      to = [
        ...stops.take(math.max(0, at)).toList().reversed,
        ..._actionStops.reversed,
      ];
    } else if (key == _endKey) {
      _focusFirstOf(node, stops.skip(at + 1));
      return KeyEventResult.handled;
    } else {
      return KeyEventResult.ignored;
    }
    return _focusFirstOf(node, to)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// The queue's keys (Ruling 3C-62): Up on a thumbnail focuses the pause
  /// toggle over them, else next, else the art, and the start direction on the first
  /// thumbnail the last action that can take focus. Any other key is the focus
  /// engine's, which walks the row, and leaves the band with Down.
  KeyEventResult _queueKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _modified) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final Iterable<String> to;
    if (key == LogicalKeyboardKey.arrowUp) {
      to = [
        for (final part in const ['pause', 'next', 'art']) '${widget.id}.$part',
      ];
    } else if (key == _startKey &&
        _lastStop(node, 'queue') == '${widget.id}.queue.0') {
      to = _actionStops.reversed;
    } else {
      return KeyEventResult.ignored;
    }
    return _focusFirstOf(node, to)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// The end direction, Right in left-to-right text, and the start direction.
  LogicalKeyboardKey get _endKey =>
      _ltr ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
  LogicalKeyboardKey get _startKey =>
      _ltr ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;

  /// The actions of the slide that shows, in their row's order. A TV's hero is
  /// one stop, so it has none and asks for none (plan 3S, decision 6).
  List<NfHeroAction> get _shownActions => context.nf.device == DeviceClass.tv
      ? const []
      : widget.actionsFor?.call(shownSlide) ?? const [];

  /// The stops of the actions of the slide that shows that can take focus,
  /// in their row's order: a disabled action cannot.
  List<String> get _actionStops => [
    for (final action in _shownActions)
      if (action.onPressed != null) '${widget.id}.${action.id}',
  ];

  /// Whether focus, which is in the action row, is on its last action that
  /// can take focus: the stop focused last in the row.
  bool _onLastAction(FocusNode node) {
    final stops = _actionStops;
    return stops.isNotEmpty && _lastStop(node, 'actions') == stops.last;
  }

  /// The stop focused last in the hero's group [part], the one that has focus
  /// while focus is in it, or null for none yet. It asks at [node]'s place, as
  /// [_focusFirstOf] does.
  String? _lastStop(FocusNode node, String part) {
    final at = node.context;
    return at == null
        ? null
        : FocusMemory.of(at)
              .lastStop(FocusMemory.routeKeyOf(at), '${widget.id}.$part');
  }

  /// Focuses the first of [stopIds] that is mounted and can take focus, and
  /// says whether one did. It asks at [node]'s place, inside the hero, so the
  /// hero itself depends on no route.
  bool _focusFirstOf(FocusNode node, Iterable<String> stopIds) {
    final at = node.context;
    if (at == null) return false;
    final engine = FocusEngine.of(at);
    final route = FocusMemory.routeKeyOf(at);
    for (final id in stopIds) {
      if (engine.focusStop(route, id)) return true;
    }
    return false;
  }

  /// Whether an arrow is pressed with a modifier, which steers nothing, as the
  /// focus engine reads it.
  static bool get _modified =>
      shortcutModifierHeld() || HardwareKeyboard.instance.isShiftPressed;

  /// Focuses the first action of the slide that shows that can take focus,
  /// and says whether there was one.
  bool _focusFirstAction(FocusNode node) => _focusFirstOf(node, _actionStops);

  /// A fling on the art: toward the start it pulls the next slide in, and
  /// toward the end the one before. A drag that is no fling does nothing.
  void _flung(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity == 0) return;
    if ((velocity < 0) == _ltr) {
      pageForward();
    } else {
      pageBack();
    }
  }

  /// A press of previous or next: a page by one, which wraps as the rotation
  /// does (H9). A screen reader stays on the button, so it hears the slide, as
  /// it does for a page of its own.
  void _turn(int by) {
    pageTo((targetSlide + by) % widget.slides.length);
    // Read with no dependency, so the hero doesn't build when a reader comes.
    final media = context.getInheritedWidgetOfExactType<MediaQuery>()?.data;
    if (media?.accessibleNavigation ?? false) _announceTarget();
  }

  /// A screen reader's increase: a page forward, which it hears.
  void _increase() {
    if (pageForward()) _announceTarget();
  }

  /// A screen reader's decrease: a page back, which it hears.
  void _decrease() {
    if (pageBack()) _announceTarget();
  }

  /// Tells a screen reader the art's name for the slide a page of its own goes
  /// to (Ruling 3C-60, M3). The art carries no value for an adjust to read
  /// out, and its name changes only with a later update of the tree, so a
  /// reader would otherwise hear nothing of the new slide. A page by a key, a
  /// fling or a tap announces nothing.
  ///
  /// Android discourages announcements and reports no support for them, yet
  /// still speaks them: the reader of a hero has no other word of its page.
  void _announceTarget() => NfLive.say(context, _artLabel(targetSlide));

  /// The art's name for the slide at [index], as Ruling 3C-8 has it:
  /// `'<semanticLabel ?? title>, <position>'`.
  String _artLabel(int index) {
    final slide = widget.slides[index];
    return '${slide.semanticLabel ?? slide.title}, '
        '${widget.positionLabel(index + 1, widget.slides.length)}';
  }

  @override
  Widget build(BuildContext context) {
    final tv = context.nf.device == DeviceClass.tv;
    return RepaintBoundary(
      // The pauses are read below the hero's state, so a flip of one rebuilds
      // none of the content (Ruling 3C-5).
      child: HeroPauses(
        rotation: rotation,
        personPaused: _personPaused,
        child: FocusGroup(
          id: widget.id,
          kind: FocusGroupKind.band,
          entry: FocusEntry.remembered,
          // A header that lies over the hero is above it for the arrows, so
          // Down from there comes to the hero's button.
          coveredTop: widget.coveredTop ?? widget.contentTopInset,
          bandReveal: const RevealPolicy.pageStart(),
          // The band's page start, declared for its stops, wins over the
          // band policy of a page group between the hero and its scroll
          // view, as a page group inside the scroll view is; it acts in the
          // scroll view nearest above the band alone (Rulings 3C-49, 3C-51
          // and 3C-67, M2).
          child: BandReveal(
            policy: const RevealPolicy.pageStart(),
            // Tab goes through the hero's parts in their own order, on every
            // layout, so the tree keeps its shape (Ruling 3C-62).
            child: FocusTraversalGroup(
              policy: _tabOrderOf(context),
              // A TV's card is as wide as the width it is given lets it be,
              // and a TV's page starts in from the rail; elsewhere the frame is
              // the window's (Ruling 3C-37).
              child: tv
                  ? LayoutBuilder(
                      builder: (context, constraints) => _frame(
                        context,
                        _layoutAt(
                          context,
                          tvWidth: constraints.hasBoundedWidth
                              ? constraints.maxWidth
                              : null,
                        ),
                      ),
                    )
                  : _frame(context, _layoutAt(context)),
            ),
          ),
        ),
      ),
    );
  }

  /// The hero laid out as [layout] says: the art, and the content over it.
  Widget _frame(BuildContext context, HeroLayout layout) {
    // What the next slide is precached at (Ruling 3C-33), its backdrop at
    // the hero's decode scale.
    noteBoxes(
      art: layout.places,
      logo: layout.logo,
      artScale: widget.backdropDecodeScale,
    );
    // The content shows the slot's slide, which may be one new slides no
    // longer list, in the frame before the change to the new first slide.
    final slide = currentSlide;
    _queued = layout.queue;
    _noteShown(slide, layout);
    final discs = _discsOn(layout);
    // A node of its own, so that its parts are in order among themselves
    // ([_inOrder]).
    return Semantics(
      container: true,
      explicitChildNodes: true,
      // The buttons and the discs stand on the picture.
      child: NfArtGround(
        color: NfOverArt.control,
        child: SizedBox.fromSize(
          size: layout.size,
          child: Stack(
            children: [
              PositionedDirectional(
                start: layout.artStart,
                top: 0,
                width: layout.art.width,
                height: layout.art.height,
                child: _art(context, layout, slide),
              ),
              if (layout.queue > 0) _queuePanel(context, layout),
              // Under the actions: where the words take the art's whole width its
              // touch target reaches 4 dp into theirs, and the strip is theirs
              // (plan 7C, R7).
              if (discs.isNotEmpty) _discs(context, layout, discs),
              PositionedDirectional(
                key: _contentPlaceKey,
                start: layout.artStart + layout.start,
                bottom: layout.lift,
                width: layout.actionsWidth,
                child: _content(context, layout, slide),
              ),
              // The queue, as the discs above, takes pointers and focus, so it lies
              // over the art's control, not in it (Ruling 3C-10). Each hears its own
              // keys, without taking focus itself or adding to the semantics (Ruling
              // 3C-62), and has a key, so that it keeps its state when another comes
              // or goes with the window's size.
              if (layout.queue > 0)
                PositionedDirectional(
                  key: _queueKey,
                  end: layout.artStart + layout.end,
                  bottom: layout.frame.bottom,
                  child: _part(
                    order: _queueOrder,
                    onKeyEvent: _queueKeyEvent,
                    child: NfHeroQueue(
                      id: widget.id,
                      slides: widget.slides,
                      current: shownSlide,
                      label: widget.queueLabel!,
                      positionLabel: widget.positionLabel,
                      onSelect: pageTo,
                      shown: layout.queue,
                      // The discs, 8 dp apart, and the room before them. The
                      // last one's box ends 4 dp past the thumbnails, and the
                      // first one's disc starts 4 dp into its own.
                      headingInset: discs.length * context.nf.sizes.touchTarget,
                      failedBackdrops: failedBackdrops,
                      onBackdropFailed: backdropFailed,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The see-through ground of the queue and of the discs in its heading, which it
  /// lies under: their words are small, and no shade reaches them.
  Widget _queuePanel(BuildContext context, HeroLayout layout) {
    final tokens = context.nf;
    const past = NfHeroQueue.panelPast;
    return PositionedDirectional(
      key: _queuePanelKey,
      end: layout.artStart + layout.end - past,
      bottom: layout.frame.bottom - past,
      width:
          NfHeroQueue.widthFor(widget.slides.length, layout.queue) + 2 * past,
      height:
          NfHeroQueue.heightsOf(context).height + past + NfHeroQueue.panelOver,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: NfOverArt.ground,
            borderRadius: BorderRadius.circular(tokens.radii.card + past),
          ),
        ),
      ),
    );
  }

  /// The discs beside each other (decision 7; plan 7C, R7), those that [discs]
  /// names, their middle level with what they stand beside. They move nothing
  /// where they come or go.
  ///
  /// On a large window they are at the end of the queue's heading, the last one
  /// ending where the thumbnails do, else after the dashes. On any other the pause
  /// toggle is at the art's end, level with the dashes: after them its touch target
  /// would lie over the actions, which stand closer there.
  Widget _discs(BuildContext context, HeroLayout layout, List<String> discs) {
    final sizes = context.nf.sizes;
    final frame = layout.frame;
    final queued = layout.queue > 0;
    final atEnd = queued || frame != HeroFrame.large;
    final size = queued ? NfButtonSize.m : NfButtonSize.s;
    final disc = queued ? sizes.buttonM : sizes.buttonS;
    // What a finger can hit, round each. A large window can be a tablet's too.
    final box = sizes.touchTarget;
    final middle = queued
        ? layout.queueHeading
        : frame.bottom + frame.dashes.height / 2;
    Widget turn(String id, IconData icon, String label, int by) => NfIconButton(
      key: ValueKey<String>(id),
      icon: icon,
      tooltip: label,
      onPressed: () => _turn(by),
      style: NfIconButtonStyle.floating,
      size: size,
      stopId: '${widget.id}.$id',
    );
    return PositionedDirectional(
      key: _discsKey,
      start: atEnd
          ? null
          : layout.artStart +
                layout.start +
                _dashesWidth(frame.dashes) +
                _discsGap,
      end: atEnd ? layout.artStart + layout.end - (box - disc) / 2 : null,
      // The art ends there, and nothing outside it hears a finger.
      bottom: math.max(0, middle - box / 2),
      height: box,
      child: _part(
        order: _discsOrder,
        onKeyEvent: (node, event) => _discKeyEvent(node, event, discs),
        // A thumb's swipe over the art often begins here.
        child: _paging(
          child: FocusGroup(
            id: '${widget.id}.discs',
            kind: FocusGroupKind.row,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in discs)
                  switch (id) {
                    // Their chevrons mirror themselves in right-to-left text.
                    'previous' => turn(
                      id,
                      NfIcons.chevronBack,
                      widget.previousLabel!,
                      -1,
                    ),
                    'next' => turn(
                      id,
                      NfIcons.chevronForward,
                      widget.nextLabel!,
                      1,
                    ),
                    _ => _PauseToggle(
                      key: ValueKey<String>(id),
                      paused: _personPaused,
                      onPressed: _togglePause,
                      pauseLabel: widget.pauseLabel!,
                      playLabel: widget.playLabel!,
                      size: size,
                      stopId: '${widget.id}.$id',
                    ),
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A part over the art at its place in the Tab order, whose keys
  /// [onKeyEvent] hears.
  static Widget _part({
    required NumericFocusOrder order,
    required KeyEventResult Function(FocusNode node, KeyEvent event) onKeyEvent,
    required Widget child,
  }) => _inOrder(
    order,
    Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: onKeyEvent,
      child: child,
    ),
  );

  /// [child], a part of the hero, at the place [order] has among them, for Tab
  /// and for a screen reader. Where the boxes lie would have a reader say the
  /// actions before the title on a wide or a low window.
  static Widget _inOrder(NumericFocusOrder order, Widget child) => Semantics(
    container: true,
    explicitChildNodes: true,
    sortKey: OrdinalSortKey(order.order, name: 'nf.hero'),
    child: FocusTraversalOrder(order: order, child: child),
  );

  /// [child], over which a fling pages. The detector's own semantics would offer
  /// a screen reader a scroll that pages nothing: the art's increase and decrease
  /// are the reader's.
  Widget _paging({required Widget child}) => GestureDetector(
    excludeFromSemantics: true,
    onHorizontalDragEnd: widget.slides.length > 1 ? _flung : null,
    child: child,
  );

  /// How wide [dashes] are, from the first's start to the last's end.
  double _dashesWidth(HeroDashes dashes) =>
      dashes.current + (widget.slides.length - 1) * (dashes.gap + dashes.other);

  /// The art: the slots, the scrim and the dashes in one control of the
  /// artwork kind, which opens the slide, wears the focus ring and pages.
  Widget _art(BuildContext context, HeroLayout layout, NfHeroSlide slide) {
    final tokens = context.nf;
    final count = widget.slides.length;
    final target = targetSlide;
    final corners = BorderRadius.all(Radius.circular(layout.radius));
    final shape = RoundedRectangleBorder(borderRadius: corners);
    final onOpen = widget.onOpen;
    // Made here and not in the control's builder, so that focus, a pointer or
    // a press, which build the control again, build none of the art.
    final drawn = Semantics(
      // A screen reader pages with increase and decrease, which join the
      // art's own node, its button's (Ruling 3C-7).
      onIncrease: target < count - 1 ? _increase : null,
      onDecrease: target > 0 ? _decrease : null,
      child: ClipRRect(
        borderRadius: corners,
        // An art with no corners to cut is drawn with no clip, and keeps the
        // same tree.
        clipBehavior: layout.radius > 0 ? Clip.antiAlias : Clip.none,
        child: SizedBox.fromSize(
          key: _artKey,
          size: layout.art,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The art mostly ends part of the way down a row of pixels, and
              // there its picture would show through a scrim that ends with
              // it, as a line across the window. So the picture ends 1 dp
              // before it, where the scrim is black. Black past the art would
              // hide the line too, and the top of the first row's View all
              // with it, which begins where the art ends. A TV's card is not
              // black at its foot, and keeps its edge.
              _atTop(
                layout,
                ClipRect(
                  clipper: const _AboveFoot(),
                  clipBehavior: layout.artStart == 0
                      ? Clip.hardEdge
                      : Clip.none,
                  child: Stack(fit: StackFit.expand, children: buildSlots()),
                ),
              ),
              // It goes by where the words stand across the art, so it grows down
              // alone.
              _atTop(layout, growsWide: false, _shade(layout, slide)),
              if (count > 1) _dashRow(tokens, layout),
            ],
          ),
        ),
      ),
    );
    return _inOrder(
      _artOrder,
      _paging(
        child: Focus(
          // Hears the art's keys, without taking focus itself or adding to
          // the art's semantics.
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: _artKeyEvent,
          child: NfInteractive(
            kind: NfInteractionKind.artwork,
            stopId: '${widget.id}.art',
            onTap: onOpen == null ? null : () => onOpen(shownSlide),
            semanticLabel: _artLabel(shownSlide),
            // The ink of a press fills the art's shape.
            shape: shape,
            builder: (context, state) => NfFocusRing(
              visible: state.artworkRing,
              shape: shape,
              // A card's ring lies round it. Art from edge to edge has no room
              // there, so its ring lies inside.
              placement: layout.artStart > 0
                  ? NfRingPlacement.artwork
                  : NfRingPlacement.inset,
              child: drawn,
            ),
          ),
        ),
      ),
    );
  }

  /// [child], the picture or its shade, which fill what opens over the art where a
  /// page is pulled down past its start. A TV's card isn't at the screen's top.
  static Widget _atTop(
    HeroLayout layout,
    Widget child, {
    bool growsWide = true,
  }) => layout.artStart > 0
      ? child
      : NfPullFill(growsWide: growsWide, child: child);

  /// The shade over the backdrop, as high and as wide as the words of [slide].
  Widget _shade(HeroLayout layout, NfHeroSlide slide) => ValueListenableBuilder(
    valueListenable: _logoShapes,
    builder: (context, logos, _) => HeroShade(
      key: _shadeKey,
      layout: layout,
      words: _wordsOf(layout, slide, logos),
      cuts: cuts,
      // The system's bar lies over the art, but not over a TV's card.
      bar: layout.frame == HeroFrame.tv
          ? 0
          : MediaQuery.viewPaddingOf(context).top,
      above: widget.wordsAboveFoot,
      smallAbove: widget.smallWordsAboveFoot,
    ),
  );

  /// Where the words of [slide] stand on the art of [layout]: worked out, as all of
  /// the layout is, but for a logo, which says how it is shaped as it is first
  /// drawn ([logos]). Until then it takes no room.
  HeroWords _wordsOf(
    HeroLayout layout,
    NfHeroSlide slide,
    Map<String, double> logos,
  ) {
    final meta = layout.meta && HeroMetaRow.has(slide);
    final small = meta ? layout.metaTop! : layout.wordsFoot;
    final logo = _logoOf(slide) ?? '';
    final Size title;
    if (logo.isEmpty) {
      title = nfTextSizeOf(
        context,
        slide.title,
        _titleStyleOf(context),
        width: layout.width,
        maxLines: layout.titleLines,
        scaler: layout.titleScaler,
        isName: true,
      );
    } else {
      final Size(:width, :height) = layout.logo;
      title = switch (logos[logo]) {
        null => Size.zero,
        final shape when shape * height > width => Size(width, width / shape),
        final shape => Size(shape * height, height),
      };
    }
    return (
      title: small - (meta ? layout.frame.metaGap : 0) - title.height,
      small: small,
      titleEnd: title.isEmpty ? 0 : layout.start + title.width,
      smallEnd: meta
          ? layout.start +
                math.min(layout.width, HeroMetaRow.widthOf(context, slide))
          : 0,
    );
  }

  /// A dash for each slide at the art's bottom start, under the words, the
  /// current one wider and in the accent. A screen reader hears none.
  Widget _dashRow(NfTokens tokens, HeroLayout layout) {
    final colors = tokens.colors;
    final dashes = layout.frame.dashes;
    final ends = BorderRadius.all(Radius.circular(dashes.height / 2));
    return PositionedDirectional(
      start: layout.start,
      bottom: layout.frame.bottom,
      height: dashes.height,
      child: ExcludeSemantics(
        child: Row(
          key: _dashesKey,
          mainAxisSize: MainAxisSize.min,
          spacing: dashes.gap,
          children: [
            for (var i = 0; i < widget.slides.length; i++)
              SizedBox(
                key: ValueKey<String>('nf.hero.dash.$i'),
                width: i == shownSlide ? dashes.current : dashes.other,
                height: dashes.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i == shownSlide ? colors.accent : _otherDash,
                    borderRadius: ends,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The content of [slide]: the words, which are for the eye, and off a TV the
  /// action row. Its foot is where it is on every slide, and each line above it
  /// is as high as the slide's own.
  Widget _content(BuildContext context, HeroLayout layout, NfHeroSlide slide) {
    final tokens = context.nf;
    final frame = layout.frame;
    final logo = _logoOf(slide) ?? '';
    return Column(
      key: _contentKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A screen reader hears the words in the art's name, and a tap on them
        // is the art's.
        IgnorePointer(
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  key: _titleKey,
                  width: logo.isEmpty ? layout.width : layout.logo.width,
                  height: logo.isEmpty ? null : layout.logo.height,
                  child: logo.isEmpty
                      ? _title(context, layout, slide)
                      : _logo(layout, slide, logo),
                ),
                if (layout.meta && HeroMetaRow.has(slide)) ...[
                  SizedBox(height: frame.metaGap),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: layout.width),
                    child: SizedBox(
                      key: _metaKey,
                      height: layout.metaRow,
                      child: HeroMetaRow(slide: slide),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // A TV's hero has no row for any, nor an empty group for its focus.
        if (frame != HeroFrame.tv) ...[
          SizedBox(height: frame.actionsGap),
          SizedBox(
            key: _actionsKey,
            height: layout.actionRow,
            child: _actions(tokens, layout),
          ),
        ],
      ],
    );
  }

  /// The [logo] of [slide], contained in its box at the words' start and over
  /// the line under it. A logo that fails gives its place to the title.
  Widget _logo(HeroLayout layout, NfHeroSlide slide, String logo) => NfArtwork(
    url: logo,
    kind: ArtworkKind.logo,
    width: layout.logo.width,
    height: layout.logo.height,
    fit: BoxFit.contain,
    alignment: AlignmentDirectional.bottomStart,
    headers: slide.logoHeaders,
    onFailed: () => logoFailed(slide),
    onShape: (shape) {
      if (_logoShapes.value[logo] == shape) return;
      _logoShapes.value = {..._logoShapes.value, logo: shape};
    },
  );

  /// The title, for a slide with no logo, and for one whose logo can't be had,
  /// for its turn (Ruling 3C-67, M1).
  static Widget _title(
    BuildContext context,
    HeroLayout layout,
    NfHeroSlide slide,
  ) {
    final way = NfOwnWay.ofName(context, slide.title);
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: NfLettersFeet(
        child: Text(
          slide.title,
          maxLines: layout.titleLines,
          overflow: TextOverflow.ellipsis,
          textDirection: way.textDirection,
          textAlign: way.textAlign,
          textScaler: layout.titleScaler,
          style: _titleStyleOf(context),
        ),
      ),
    );
  }

  static TextStyle _titleStyleOf(BuildContext context) => context
      .nf
      .typography
      .display
      .copyWith(fontWeight: FontWeight.w700, color: context.nf.colors.text1);

  /// The slide's actions in a row group of their stops, whose Up focuses the
  /// art. Where all of them fit in the row (`HeroLayout.actionsWidth`), each button
  /// has the part of it that its label needs: in equal parts a long one would be cut
  /// beside short ones that leave room. Where they don't, the parts are equal, so a
  /// short one stays whole.
  Widget _actions(NfTokens tokens, HeroLayout layout) {
    final gap = tokens.spacing.s12;
    final needs = [
      for (final action in _shownActions)
        action.kind == NfHeroActionKind.icon
            ? layout.actionRow.ceil()
            : NfButton.widthOf(
                context,
                action.label,
                size: NfButtonSize.l,
                icon: action.icon != null,
              ).ceil(),
    ];
    final whole =
        needs.fold(-gap, (width, need) => width + need + gap) <=
        layout.actionsWidth;
    return _inOrder(
      _actionsOrder,
      Focus(
        // Hears the actions' keys, without taking focus itself or adding to
        // their semantics.
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _actionKeyEvent,
        child: FocusGroup(
          id: '${widget.id}.actions',
          kind: FocusGroupKind.row,
          // Beside the words the shade is hardly there any more, and a button's
          // label is small.
          child: NfArtGround(
            color: layout.frame == HeroFrame.compact
                ? NfOverArt.control
                : NfOverArt.ground,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: gap,
              children: [
                for (final (at, action) in _shownActions.indexed)
                  _action(action, part: whole ? needs[at] : 1),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One action: a large button, filled or tonal, which has [part] of the row
  /// and gives way to it by ending its label in an ellipsis, or a large tonal
  /// icon button. Keyed by its id, so it keeps its element, and its focus, while
  /// another slide has it too.
  Widget _action(NfHeroAction action, {required int part}) {
    final stopId = '${widget.id}.${action.id}';
    final key = ValueKey<String>(action.id);
    if (action.kind == NfHeroActionKind.icon) {
      return NfIconButton(
        key: key,
        icon: action.icon!,
        tooltip: action.label,
        name: action.name,
        onPressed: action.onPressed,
        style: NfIconButtonStyle.tonal,
        size: NfButtonSize.l,
        selected: action.selected,
        selectedIcon: action.selectedIcon,
        stopId: stopId,
      );
    }
    return Flexible(
      key: key,
      flex: part,
      child: NfButton(
        label: action.label,
        onPressed: action.onPressed,
        style: action.kind == NfHeroActionKind.primary
            ? NfButtonStyle.filled
            : NfButtonStyle.tonal,
        size: NfButtonSize.l,
        icon: action.icon,
        busy: action.busy,
        semanticLabel: action.name,
        toggled: action.selectedIcon == null ? null : action.selected,
        stopId: stopId,
      ),
    );
  }
}

/// The hero's Tab order (Ruling 3C-62, m1): its parts by the place each
/// carries in a `FocusTraversalOrder`, the art, the actions, the discs and the
/// queue, wherever their boxes lie. Reading order would take the discs, which sit
/// higher on the art than the actions where there is a queue, first.
///
/// It sorts the hero's own members, and nothing else: every move, by Tab or by
/// an arrow, goes on to [around], the policy the band's group installs, the
/// focus engine's. So Tab and Shift+Tab take this order, timed as the engine
/// times them, and the arrows are the engine's.
final class _HeroTabOrder extends FocusTraversalPolicy {
  _HeroTabOrder(this.around)
    : super(requestFocusCallback: around.requestFocusCallback);

  /// The policy the hero's band installs, which every move goes on to.
  final FocusTraversalPolicy around;

  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    // A stable sort: members of one part keep their order.
    final sorted = descendants.toList();
    mergeSort<FocusNode>(
      sorted,
      compare: (a, b) => _placeOf(a).compareTo(_placeOf(b)),
    );
    return sorted;
  }

  /// The place of [node]'s part; after every part for a node in none.
  static double _placeOf(FocusNode node) {
    final context = node.context;
    final order = context == null ? null : FocusTraversalOrder.maybeOf(context);
    return order is NumericFocusOrder ? order.order : double.infinity;
  }

  @override
  bool next(FocusNode currentNode) => around.next(currentNode);

  @override
  bool previous(FocusNode currentNode) => around.previous(currentNode);

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) =>
      around.inDirection(currentNode, direction);

  @override
  FocusNode? findFirstFocusInDirection(
    FocusNode currentNode,
    TraversalDirection direction,
  ) => around.findFirstFocusInDirection(currentNode, direction);

  @override
  FocusNode? findFirstFocus(
    FocusNode currentNode, {
    bool ignoreCurrentFocus = false,
  }) => around.findFirstFocus(
    currentNode,
    ignoreCurrentFocus: ignoreCurrentFocus,
  );

  @override
  FocusNode findLastFocus(
    FocusNode currentNode, {
    bool ignoreCurrentFocus = false,
  }) =>
      around.findLastFocus(currentNode, ignoreCurrentFocus: ignoreCurrentFocus);

  @override
  void invalidateScopeData(FocusScopeNode node) {
    super.invalidateScopeData(node);
    around.invalidateScopeData(node);
  }

  @override
  void changedScope({FocusNode? node, FocusScopeNode? oldScope}) {
    super.changedScope(node: node, oldScope: oldScope);
    around.changedScope(node: node, oldScope: oldScope);
  }
}

/// The hero's pause toggle (Ruling 3C-10; plan 7C, R7): pause while the hero
/// rotates, play while a person's pause holds it, its tooltip and name what a
/// press does. Under Reduce Motion nothing rotates, and a screen reader holds
/// the rotation too, so there is nothing to pause, and it draws nothing (Ruling
/// 3C-62).
class _PauseToggle extends StatelessWidget {
  const _PauseToggle({
    super.key,
    required this.paused,
    required this.onPressed,
    required this.pauseLabel,
    required this.playLabel,
    required this.size,
    required this.stopId,
  });

  final ValueListenable<bool> paused;
  final VoidCallback onPressed;
  final String pauseLabel;
  final String playLabel;
  final NfButtonSize size;
  final String stopId;

  @override
  Widget build(BuildContext context) {
    // Read here and not in the hero's build, so a change of Reduce Motion or
    // of a screen reader rebuilds the toggle alone.
    if (NfMotion.reduced(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: paused,
      builder: (context, on, _) => NfIconButton(
        icon: on ? NfIcons.play : NfIcons.pause,
        tooltip: on ? playLabel : pauseLabel,
        onPressed: onPressed,
        style: NfIconButtonStyle.floating,
        size: size,
        stopId: stopId,
      ),
    );
  }
}

/// All of a box but the last 1 dp of its foot.
final class _AboveFoot extends CustomClipper<Rect> {
  const _AboveFoot();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, math.max(0, size.height - 1));

  @override
  bool shouldReclip(_AboveFoot oldClipper) => false;
}
