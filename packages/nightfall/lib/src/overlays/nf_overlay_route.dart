import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show
        ValueGetter,
        ValueListenable,
        ValueNotifier,
        clampDouble,
        internal,
        visibleForTesting;
import 'package:material_ui/material_ui.dart' show MaterialLocalizations, Theme;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass, OverlayKind;
import '../focus/focus_engine.dart'
    show FocusEngine, FocusEngineController, afterFrameFocus;
import '../focus/focus_group.dart' show FocusEntry, FocusGroup, FocusGroupKind;
import '../input/input_modality.dart' show InputModality;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_flat_overlays.dart' show NfFlatOverlays;
import 'nf_surfaces.dart';
import 'nf_toast_host.dart' show NfToastClearance;

/// The id of the focus group that holds an overlay's content. A request to
/// enter it lands on the overlay's first stop.
const String _groupId = 'overlay';

/// What a dialog and a popover are the size of when they begin to enter: 96 %.
const double _enterScale = 0.96;

/// The tallest a sheet gets, as a share of the room above the keyboard: 90 %.
const double _sheetMaxHeight = 0.9;

/// An overlay of Nightfall (FB-SHEET, FB-DIALOG, EXT-SIDESHEET, FB-SIDE-PANEL):
/// a route on the root navigator that holds [builder]'s content in the surface
/// of [kind], and owns the scrim, the motion, Back and Esc, the focus trap and
/// the focus that goes in and comes out. Every presenter pushes one.
///
/// ## Close
///
/// Back pops it, and so does Esc, which is a `DismissIntent`: whether the scrim
/// takes a tap is [dismissible], and nothing else. Flutter's own action for the
/// intent stands down when [barrierDismissible] is false, whatever has focus, so
/// the route reports true there, which is Flutter's name for "Esc and Back may
/// pop it", and puts [dismissible] on the scrim alone ([buildModalBarrier]). A
/// caller that must block Back and Esc wraps its content in
/// `PopScope(canPop: false)`. A drag on a sheet or a side sheet is a pointer
/// dismissal like a tap on the scrim, and [dismissible] stops it too. A drag that
/// closes one goes through the same pop as Back, so a `PopScope` that refuses it
/// keeps the surface, which comes back to rest as long as the route is up, even
/// when the refusal has put a route of its own over it (a "Discard changes?"
/// alert). A `PopScope` that wants Back and Esc for something of its own, and
/// lets a pointer close the surface all the same, asks [isPointerClosing].
///
/// ## Focus
///
/// Tab stays inside (`TraversalEdgeBehavior.closedLoop`), and the arrows of the
/// focus engine move among the stops of the overlay alone. The route takes
/// focus in when it opens, with the first of these that applies:
/// 1. [initialFocus], when given;
/// 2. a control inside that autofocuses;
/// 3. when focus is visible, because a key or a remote opened the overlay, its
///    first stop: the content sits in `FocusGroup(id: 'overlay')`, which is
///    entered through the focus engine. On touch nothing is focused, as in
///    Flutter's dialogs, and a first-stop text field does not open the soft
///    keyboard (IX-17).
///
/// The route records the node that had focus when it was pushed, and when it
/// closes, however it does, gives that node focus back once the frame is done,
/// and drops it (IX-18, TVN-41). It does so only if nothing has taken the
/// screen by then: the node is still on screen, the route it is in is the
/// current one, and so is the route that was below the overlay. A route pushed
/// in the pop frame, an alert that a menu's pick opens or a page that a sheet's
/// button goes to, has focus to give of its own, and a route pushed on the
/// opener's own navigator covers the opener. Flutter's own hand-off goes to the
/// control the page below remembers, which is the opener only when the opener is
/// in the page, not for a control in the window's chrome. A screen that wants
/// focus elsewhere when an overlay closes puts it there after that frame.
///
/// ## Look
///
/// A sheet sits at the bottom edge above the keyboard, no taller than 90 % of
/// the room there. A dialog is in the middle, above the keyboard and 24 dp from
/// the safe area, so it fits a short window and scrolls inside. A side sheet and
/// a TV panel take the end edge and the height of the window, and a popover goes
/// to its [anchor]. A content that does not fit scrolls inside its surface; with
/// [scrollable] false the surface gives it a bounded box instead, and it brings
/// its own scroll view (1C Ruling 153).
///
/// The scrim goes by kind and device: black at 25 % behind a side sheet, 45 %
/// behind a TV panel, 60 % behind a dialog on a TV (the alert of `confirmNf`),
/// and behind any other sheet or dialog 50 % on a phone and 45 % elsewhere. A
/// popover and a full screen have none. A full screen is [opaque], so once it
/// is up the page below stops painting.
///
/// The route enters over [NfMotion.standard] on `standardCurve`: a dialog and a
/// popover fade and scale from 96 %, the popover from its [anchor]; a sheet
/// slides up and a side sheet and a TV panel slide in from the end edge. It
/// leaves over [NfMotion.exit] on `exitCurve`, fading: a dialog and a popover
/// shrink as they fade, and the others slide back out as they do, their fade
/// running from where they are when they begin to leave. A full screen fades in
/// and out. With Reduce Motion on, every kind fades alone, over the same times.
/// The push and the pop run on a simulation, which the platform's Remove
/// animations never scales, so that fade stays a fade and not a flash. The tree
/// has the same shape either way, so turning Reduce Motion on or off with an
/// overlay open leaves its content, and the state of it, where it is.
///
/// A drag on a sheet or a side sheet moves the surface with the finger, and the
/// scrim with it. Under Reduce Motion it still moves the surface with the
/// finger, since that is the person's own move and not decoration, but nothing
/// else moves: on release the surface fades out where it is, or snaps back.
///
/// ## Toasts
///
/// A sheet, a side sheet and a TV panel tell the toast host the edge they own,
/// so that a toast keeps clear of them: the route does, and not the surface, so a
/// surface that is drawn on its own, as the gallery draws them, tells nothing
/// (1C Ruling 147). The reach is read from where the surface is drawn once it is
/// laid out, and a sheet's leaves the keyboard out, which the placement adds as it
/// is. It holds only while the route is onstage: a route that another covers
/// keeps no clearance.
///
/// A route at rest runs no ticker and asks for no frame.
///
/// ## Inside the kit
///
/// [anchorRect], [padding] and [bleed] are the presenters' plumbing, and are
/// internal to the kit (1C Ruling 157): `showNfPopover` works out the anchor's
/// box, `confirmNf` and `showNfMenu` set the alert's padding and the rows'
/// bleed, `showNfPicker` the box and the bleed, and a presenter's `toSides` a
/// bleed of the whole padding. An app opens an overlay through a presenter,
/// which pushes it with [open]. [openCount], how many are open, is the hero's
/// (plan 3C, Ruling 3C-5).
class NfOverlayRoute<T> extends PopupRoute<T> {
  NfOverlayRoute({
    required this.kind,
    required this.builder,
    this.title,
    this.subtitle,
    this.end,
    this.initialFocus,
    this.dismissible = true,
    this.scrollable = true,
    this.anchor,
    @internal this.anchorRect,
    this.width,
    @internal this.padding,
    @internal this.bleed,
    super.settings,
  }) : assert(
         end == null ||
             (kind != OverlayKind.sideSheet400 && kind != OverlayKind.popover),
         'a side sheet and a popover have no place for a control at the end',
       ),
       super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  /// Which surface holds the content, and so how the overlay looks and moves.
  final OverlayKind kind;

  /// Builds the content, which the surface holds. It sits in a scroll view, so
  /// a content taller than the room scrolls inside the surface, unless
  /// [scrollable] is false.
  final WidgetBuilder builder;

  /// What the overlay is called, or null for none. A surface that has a title
  /// draws it (a popover does not), and a screen reader announces it as the name
  /// of the route.
  final String? title;

  /// A line under the title, or null for none: a sheet, a dialog, a side sheet
  /// and a TV panel draw it, in the body style and text-2. A popover and a full
  /// screen draw none (Ruling 3C-23).
  final String? subtitle;

  /// A control at the end of the heading that always stands, or null for none:
  /// the close button of a window (`showNfWindow`). It is outside of [builder]'s
  /// content, which neither covers it nor scrolls it away. A sheet, a dialog, a
  /// TV panel and a full screen have a place for it; a side sheet and a popover
  /// have none.
  final Widget? end;

  /// The node that takes focus when the overlay opens, or null to let a control
  /// that autofocuses, or else the first stop, take it.
  final FocusNode? initialFocus;

  /// Whether a tap on the scrim, or a drag on a sheet or a side sheet, closes
  /// the overlay. Back and Esc close it either way.
  final bool dismissible;

  /// Whether the surface holds the content in a scroll view of its own. With
  /// false it gives the content a bounded box, with its padding and its room
  /// for focus, and the content brings its own scroll view, such as a lazy
  /// list (1C Ruling 153). A full screen never builds one, and ignores it.
  final bool scrollable;

  /// Where a popover opens, in the window's coordinates: its start corner is
  /// there, and it flips to the other side of the point when it would leave the
  /// window. Null opens it at [anchorRect], or in the middle when that is null
  /// too. The other kinds ignore it.
  final Offset? anchor;

  /// The box of the control that opened a popover with no [anchor], in the
  /// window's coordinates, or null for none. The popover opens under the box,
  /// its start edge on the box's, and goes above the box, its bottom edge on the
  /// box's top, where it would leave the window under it. The other kinds ignore
  /// it. `showNfPopover` works it out (1C Ruling 150).
  @internal
  final Rect? anchorRect;

  /// How wide the surface is, or null for its own: 560 for a dialog, 400 for a
  /// side sheet and 248 for a popover. The other kinds ignore it.
  final double? width;

  /// The room between the edge of the surface and its content, in place of the
  /// surface's own, or null for that: 28 at the start, top and end and 24 at the
  /// bottom for a dialog. Only a dialog takes it, as `confirmNf` does for the
  /// padding of a decision alert; the other kinds ignore it.
  @internal
  final EdgeInsetsGeometry? padding;

  /// How far the content reaches into the surface's padding at its start and at
  /// its end, or null for none: a menu's rows reach their own padding in, so
  /// that a row's glyph lines up with the title, the buttons of a decision alert
  /// reach 4 dp into its end padding, and a picker's list has its scroll thumb
  /// there. The title keeps to the padding. Every kind but the full screen, which
  /// has no padding, takes it. The padding is the most there is, a popover's inside
  /// its hairline. Below, a sheet, a side sheet and a TV panel take all of it or
  /// nothing: the content then goes on to the surface's edge.
  @internal
  final EdgeInsetsDirectional? bleed;

  static const NfMotion _motion = NfMotion();

  /// Whether it was opened over a film ([NfFlatOverlays]), so that its surface
  /// casts no blurred shadow.
  bool _flat = false;

  /// Opens [route] on the root navigator, over the whole window, whichever
  /// navigator [context] is in. Every presenter does it here, so that none can
  /// forget the [NfFlatOverlays] above [context], which the root navigator is
  /// not below.
  ///
  /// The kit's plumbing (1C Ruling 157), as [anchorRect] is.
  @internal
  static Future<R?> open<R>(BuildContext context, NfOverlayRoute<R> route) {
    route._flat = NfFlatOverlays.over(context);
    return Navigator.of(context, rootNavigator: true).push<R>(route);
  }

  /// How many kit overlays are open: one more as a route is installed, one
  /// fewer as it is disposed, once its exit has ended. The hero pauses its
  /// rotation while one is (plan 3C, Ruling 3C-5): an overlay is a see-through
  /// route, which leaves the page under it on, and it goes on the root
  /// navigator, so a hero in a shell's own navigator keeps a current route
  /// under it.
  ///
  /// The kit's plumbing (1C Ruling 157), as [anchorRect] is: a listener of it
  /// is told as a route is installed or disposed, so it may not rebuild from
  /// there.
  @internal
  static ValueListenable<int> get openCount => _openCount;
  static final ValueNotifier<int> _openCount = ValueNotifier<int>(0);

  /// Whether this route counts in [openCount]: from its install to its
  /// disposal.
  bool _counted = false;

  /// The node that had focus when the route was pushed, until the route closes.
  FocusNode? _opener;

  /// The route that was below this one, which is the current one once this one
  /// has closed unless a route has been pushed over it since.
  Route<dynamic>? _below;

  /// The focus engine, while a request of this route to enter its group waits
  /// for a stop to mount, and null otherwise: once focus is in the route the
  /// request has landed, and is not the route's to cancel.
  FocusEngineController? _waiting;

  /// What the animation was at when the route began to leave, which the fade of
  /// a sliding surface is measured from.
  double _exitFrom = 1.0;

  /// The node that had focus when the route was pushed, or null once it has
  /// closed, or when nothing but a scope had focus.
  @visibleForTesting
  FocusNode? get debugOpener => _opener;

  @override
  bool get opaque => kind == OverlayKind.fullScreen;

  /// Always true: it is what keeps Flutter's action for Esc (`DismissIntent`)
  /// enabled, and Back does not ask. Whether the scrim takes a tap is
  /// [dismissible].
  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel =>
      MaterialLocalizations.of(navigator!.context).modalBarrierDismissLabel;

  @override
  Color? get barrierColor {
    final tokens = NfTokens.of(navigator!.context);
    final states = tokens.states;
    final alpha = switch (kind) {
      OverlayKind.sideSheet400 => states.scrimSideSheet,
      OverlayKind.tvPanel720 => states.scrimTvPanel,
      // On a TV a dialog is an alert.
      OverlayKind.dialog560 when tokens.device == DeviceClass.tv =>
        states.scrimTvAlert,
      OverlayKind.bottomSheet || OverlayKind.dialog560 =>
        tokens.device == DeviceClass.phone
            ? states.scrimPhone
            : states.scrimLarge,
      OverlayKind.popover || OverlayKind.fullScreen => null,
    };
    return alpha == null ? null : tokens.colors.base.withValues(alpha: alpha);
  }

  // The route's animation is already eased ([createSimulation]), and the scrim
  // follows it as it is.
  @override
  Curve get barrierCurve => Curves.linear;

  /// The scrim, which fades in and out with the route and takes a tap only when
  /// the route is [dismissible]. A popover and a full screen have a barrier with
  /// no colour, which still takes the tap.
  @override
  Widget buildModalBarrier() {
    final color = barrierColor;
    if (color == null || offstage) {
      return ModalBarrier(
        dismissible: dismissible,
        onDismiss: _closeByPointer,
        semanticsLabel: barrierLabel,
        barrierSemanticsDismissible: semanticsDismissible,
      );
    }
    return AnimatedModalBarrier(
      color: animation!.drive(
        ColorTween(
          begin: color.withValues(alpha: 0),
          end: color,
        ).chain(CurveTween(curve: barrierCurve)),
      ),
      dismissible: dismissible,
      onDismiss: _closeByPointer,
      semanticsLabel: barrierLabel,
      barrierSemanticsDismissible: semanticsDismissible,
    );
  }

  /// Whether it is a pointer that asks the overlay to close, by a tap on the
  /// scrim or by a drag, and not Back or Esc: for a `PopScope` in it, while that
  /// is told of the pop it refused.
  bool get isPointerClosing => _isPointerClosing;
  bool _isPointerClosing = false;

  Future<void> _closeByPointer() async {
    _isPointerClosing = true;
    try {
      await navigator?.maybePop();
    } finally {
      _isPointerClosing = false;
    }
  }

  @override
  Duration get transitionDuration => _motion.standard;

  @override
  Duration get reverseTransitionDuration => _motion.exit;

  /// A controller that keeps its speed under the platform's Remove animations
  /// (`AnimationBehavior.preserve`). A controller that follows the platform runs
  /// `forward`, `reverse`, `fling` and `animateTo` at 5 % of their time, and the
  /// spring back of a drag is an `animateTo`.
  ///
  /// The push and the pop do not need it: they run on a simulation
  /// ([createSimulation]), and Flutter never scales `animateWith`, whatever the
  /// behaviour.
  @override
  AnimationController createAnimationController() {
    assert(
      !debugTransitionCompleted(),
      'Cannot reuse a $runtimeType after disposing it.',
    );
    return AnimationController(
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
      vsync: navigator!,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  /// Eases the controller itself, on `standardCurve` going in and on
  /// `exitCurve` going out, so that the animation the surfaces read is the
  /// progress they show. A finger that drags a sheet sets the controller's value
  /// and the sheet is where the finger is, which a curve between the two would
  /// not allow.
  @override
  Simulation? createSimulation({required bool forward}) {
    final from = controller!.value;
    // A surface that slides out fades from here, not from where it was at rest.
    if (!forward) _exitFrom = from;
    final to = forward ? 1.0 : 0.0;
    final whole = forward ? transitionDuration : reverseTransitionDuration;
    return _EasedSimulation(
      from: from,
      to: to,
      seconds:
          whole.inMicroseconds /
          Duration.microsecondsPerSecond *
          (to - from).abs(),
      curve: forward ? _motion.standardCurve : _motion.exitCurve,
    );
  }

  @override
  void install() {
    final focused = FocusManager.instance.primaryFocus;
    // A scope has focus when nothing in the page does: nothing to give back.
    _opener = focused is FocusScopeNode ? null : focused;
    super.install();
    _counted = true;
    _openCount.value++;
  }

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    _below = previousRoute;
    super.didChangePrevious(previousRoute);
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    _leave();
    return popped;
  }

  @override
  void dispose() {
    _leave();
    _below = null;
    if (_counted) {
      _counted = false;
      _openCount.value--;
    }
    super.dispose();
  }

  /// The overlay is leaving, by a pop or by being removed: a request of the
  /// route that still waits is dropped, so it never lands in the next overlay,
  /// and focus goes back to the opener. Both happen once.
  void _leave() {
    _waiting?.cancelEntry();
    _waiting = null;
    final opener = _opener;
    if (opener == null) return;
    _opener = null;
    final below = _below;
    // After the frame, once Flutter has handed focus to the page below: that
    // hand-off goes to the control the page remembers, which is the opener
    // only when the opener is in the page.
    afterFrameFocus(() => _giveFocusBack(opener, below));
  }

  /// Focuses [opener] if its control is still in the tree and can take focus,
  /// and nothing has taken the screen: [below], the route that was under the
  /// overlay, is the current one, and so is the route the opener is in. A route
  /// pushed in the pop frame is then left the focus it asked for.
  ///
  /// A node whose control has left has no parent, whatever its context says (a
  /// list reuses the element of a control that is removed): asking such a node
  /// would leave it a request to take focus whenever a control is next built
  /// with it. Both checks of the routes are needed: [below] is on the root
  /// navigator, and the opener may be in a page of a navigator inside it that
  /// has pushed a page since. An opener outside every route, in the window's
  /// chrome, has none to be covered by.
  static void _giveFocusBack(FocusNode opener, Route<dynamic>? below) {
    if (opener.parent == null || !opener.canRequestFocus) return;
    if (below != null && !below.isCurrent) return;
    final context = opener.context;
    if (context == null || !context.mounted) return;
    if (ModalRoute.isCurrentOf(context) == false) return;
    opener.requestFocus();
  }

  /// A drag has taken the surface out far enough to close it: closes the route
  /// as Back would, and says whether it goes. When something refuses, such as a
  /// `PopScope` that guards unsaved input, the route is still up, even when the
  /// refusal has pushed a route over it, and the surface is let back.
  Future<bool> _closeByDrag() async {
    if (navigator == null || !isCurrent) return false;
    await _closeByPointer();
    return !isActive;
  }

  /// Where a popover opens, as a box in the coordinates of the overlay it is
  /// laid out in: [anchor] as a point, else [anchorRect], moved from the
  /// window's coordinates to the overlay's, which are not the same when the
  /// navigator sits below a title bar. Null for neither.
  Rect? _anchorBox() {
    final point = anchor;
    final box = point != null ? point & Size.zero : anchorRect;
    if (box == null) return null;
    final overlay = navigator?.overlay?.context.findRenderObject();
    if (overlay is! RenderBox || !overlay.attached || !overlay.hasSize) {
      return box;
    }
    return box.shift(-overlay.localToGlobal(Offset.zero));
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final reduced = NfMotion.reduced(context);
    final direction = Directionality.of(context);
    final content = Builder(builder: builder);
    final exitFade = _ExitOpacity(animation, () => _exitFrom);
    // A drag is a pointer dismissal, like a tap on the scrim.
    final dragged = dismissible ? controller : null;
    final Widget page = switch (kind) {
      OverlayKind.bottomSheet => _SheetFrame(
        // The sheet owns the bottom of the window up to its top edge, where it
        // is drawn, above the keyboard: a toast keeps clear of it (1C Ruling
        // 147). A surface that no route presents registers nothing.
        child: NfToastClearance.drawnBottom(
          aboveKeyboard: true,
          child: _slide(
            animation,
            exitFade,
            reduced,
            const Offset(0, 1),
            direction,
            NfSheetSurface.routed(
              title: title,
              subtitle: subtitle,
              end: end,
              animationController: dragged,
              onClosing: _closeByDrag,
              bleed: bleed,
              scrollable: scrollable,
              child: content,
            ),
          ),
        ),
      ),
      OverlayKind.dialog560 => _DialogFrame(
        child: _fadeScale(
          animation,
          reduced,
          NfDialogSurface(
            title: title,
            subtitle: subtitle,
            end: end,
            width: width,
            padding: padding,
            bleed: bleed,
            scrollable: scrollable,
            child: content,
          ),
        ),
      ),
      OverlayKind.sideSheet400 => Align(
        alignment: AlignmentDirectional.centerEnd,
        // The side sheet owns the end of the window up to its edge, where it is
        // drawn (1C Ruling 147).
        child: NfToastClearance.drawnEnd(
          child: _slide(
            animation,
            exitFade,
            reduced,
            const Offset(1, 0),
            direction,
            NfSideSheetSurface.routed(
              title: title,
              subtitle: subtitle,
              width: width,
              animationController: dragged,
              onClosing: _closeByDrag,
              bleed: bleed,
              scrollable: scrollable,
              child: content,
            ),
          ),
        ),
      ),
      OverlayKind.tvPanel720 => Align(
        alignment: AlignmentDirectional.centerEnd,
        // The panel owns the end of the window up to its edge, where it is
        // drawn (1C Ruling 147).
        child: NfToastClearance.drawnEnd(
          child: _slide(
            animation,
            exitFade,
            reduced,
            const Offset(1, 0),
            direction,
            NfTvPanelSurface(
              title: title,
              subtitle: subtitle,
              end: end,
              bleed: bleed,
              scrollable: scrollable,
              child: content,
            ),
          ),
        ),
      ),
      OverlayKind.popover => _popover(
        animation,
        reduced,
        _anchorBox(),
        NfPopoverSurface(
          title: title,
          width: width,
          bleed: bleed,
          scrollable: scrollable,
          child: content,
        ),
      ),
      OverlayKind.fullScreen => FadeTransition(
        opacity: animation,
        child: NfFullScreenSurface(title: title, end: end, child: content),
      ),
    };
    return _NfOverlayPage(
      route: this,
      child: _flat ? NfFlatOverlays(child: page) : page,
    );
  }

  @override
  String get debugLabel => '${super.debugLabel}(${kind.name})';
}

/// [surface] fading in and growing from 96 % to full size about [alignment], and
/// the reverse on the way out. Reduce Motion drops the growth: the widget that
/// scales is still there, held at full size, so that the tree is the same.
Widget _fadeScale(
  Animation<double> animation,
  bool reduced,
  Widget surface, {
  Alignment alignment = Alignment.center,
}) => FadeTransition(
  opacity: animation,
  child: _GrowIn(
    scale: reduced
        ? kAlwaysCompleteAnimation
        : animation.drive(Tween<double>(begin: _enterScale, end: 1)),
    alignment: alignment,
    child: surface,
  ),
);

/// [surface] sliding in from [from], a share of its own size, and out again. It
/// fades as it leaves, by [exitFade], and only then: a finger that drags a sheet
/// down does not make it see-through. Reduce Motion drops the slide and fades
/// both ways by [animation]. The widgets are there either way.
Widget _slide(
  Animation<double> animation,
  Animation<double> exitFade,
  bool reduced,
  Offset from,
  TextDirection direction,
  Widget surface,
) => _SlideIn(
  shown: reduced ? kAlwaysCompleteAnimation : animation,
  from: from,
  direction: direction,
  child: FadeTransition(
    opacity: reduced ? animation : exitFade,
    child: surface,
  ),
);

/// A popover [surface] at [target], growing and fading about it.
Widget _popover(
  Animation<double> animation,
  bool reduced,
  Rect? target,
  Widget surface,
) => _PopoverTransition(
  animation: animation,
  reduced: reduced,
  target: target,
  child: _PopoverFrame(target: target, child: surface),
);

/// Scales [child] about [alignment] by the value of [scale]: what a
/// `ScaleTransition` does, as a widget that is there whether or not it scales,
/// so that the tree does not change shape with Reduce Motion (1C Ruling 18).
class _GrowIn extends AnimatedWidget {
  const _GrowIn({
    required Animation<double> scale,
    required this.alignment,
    required this.child,
  }) : super(listenable: scale);

  final Alignment alignment;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scale = (listenable as Animation<double>).value;
    return Transform(
      transform: Matrix4.diagonal3Values(scale, scale, 1.0),
      alignment: alignment,
      child: child,
    );
  }
}

/// Carries [child] in from [from], a share of its own size, as [shown] goes
/// from 0 to 1, and out as it goes back: what a `SlideTransition` does, as a
/// widget that is there whether or not the slide is, so that the tree does not
/// change shape with Reduce Motion (1C Ruling 18). The x of [from] is toward the
/// end edge, whichever side that is in [direction].
class _SlideIn extends AnimatedWidget {
  const _SlideIn({
    required Animation<double> shown,
    required this.from,
    required this.direction,
    required this.child,
  }) : super(listenable: shown);

  final Offset from;

  final TextDirection direction;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final away = 1 - (listenable as Animation<double>).value;
    final toEnd = direction == TextDirection.ltr ? 1.0 : -1.0;
    return FractionalTranslation(
      translation: Offset(from.dx * away * toEnd, from.dy * away),
      child: child,
    );
  }
}

/// An opacity that is 1 until the route leaves, and then goes from 1 to 0 as the
/// animation goes from where it was when the route began to leave, [from], to 0.
class _ExitOpacity extends Animation<double>
    with AnimationWithParentMixin<double> {
  _ExitOpacity(this.parent, this.from);

  @override
  final Animation<double> parent;

  final ValueGetter<double> from;

  @override
  double get value {
    if (parent.status != AnimationStatus.reverse) return 1.0;
    final start = from();
    return start <= 0 ? 0.0 : clampDouble(parent.value / start, 0.0, 1.0);
  }
}

/// Moves a value from [from] to [to] over [seconds] along [curve].
class _EasedSimulation extends Simulation {
  _EasedSimulation({
    required this.from,
    required this.to,
    required this.seconds,
    required this.curve,
  });

  final double from;

  final double to;

  final double seconds;

  final Curve curve;

  @override
  double x(double time) => time >= seconds
      ? to
      : from + (to - from) * curve.transform(time / seconds);

  // The speed at [time], by a step of a millisecond.
  @override
  double dx(double time) =>
      time >= seconds ? 0 : (x(time + 0.001) - x(time)) / 0.001;

  @override
  bool isDone(double time) => time >= seconds;
}

/// Holds the page of an [NfOverlayRoute]: gives the content the text style a
/// `Material` would, groups it for the focus engine, and gives the overlay its
/// first focus.
class _NfOverlayPage extends StatefulWidget {
  const _NfOverlayPage({required this.route, required this.child});

  final NfOverlayRoute<dynamic> route;

  final Widget child;

  @override
  State<_NfOverlayPage> createState() => _NfOverlayPageState();
}

class _NfOverlayPageState extends State<_NfOverlayPage> {
  /// Whether focus shows, which a key or a remote turns on and a touch turns
  /// off ([InputModality.focusVisible]).
  bool _focusVisible = false;

  /// The focus scope of the route.
  FocusScopeNode? _scope;

  @override
  void initState() {
    super.initState();
    afterFrameFocus(_giveFirstFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _focusVisible = InputModality.of(context).focusVisible;
    final scope = Focus.of(context, scopeOk: true, createDependency: false);
    _scope = scope is FocusScopeNode ? scope : null;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    super.dispose();
  }

  /// Whether focus is on a node inside the route, and not on its scope.
  bool get _focusInside {
    final scope = _scope;
    final focus = FocusManager.instance.primaryFocus;
    return scope != null &&
        focus != null &&
        focus != scope &&
        focus.ancestors.contains(scope);
  }

  /// Gives the overlay its first focus, once the frame that built it is done and
  /// Flutter has applied the autofocus of the content.
  void _giveFirstFocus() {
    if (!mounted) return;
    final route = widget.route;
    final initial = route.initialFocus;
    if (initial != null) {
      initial.requestFocus();
      return;
    }
    // A control inside that autofocuses has focus now.
    if (_focusInside) return;
    // On touch Flutter's dialogs focus nothing, and a field that took focus
    // would open the keyboard.
    if (!_focusVisible) return;
    final engine = FocusEngine.of(context);
    if (engine.requestEntry(_groupId)) return;
    // The request waits for a stop to mount. The route drops it if it closes
    // before, so that it never lands in the next overlay.
    route._waiting = engine;
    FocusManager.instance.addListener(_focusMoved);
  }

  /// Focus has moved. Once it is inside the route, the request has landed: it
  /// is no longer the route's to drop, and a request of someone else's made
  /// since is not either.
  void _focusMoved() {
    if (!_focusInside) return;
    FocusManager.instance.removeListener(_focusMoved);
    widget.route._waiting = null;
  }

  @override
  Widget build(BuildContext context) {
    // An overlay has no `Material` above it, so kit text outside a control
    // would take the app's fallback, a yellow double underline.
    return DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!,
      child: FocusGroup(
        id: _groupId,
        kind: FocusGroupKind.panel,
        entry: FocusEntry.first,
        child: widget.child,
      ),
    );
  }
}

/// Puts a sheet at the bottom of the window, above the keyboard, no taller than
/// 90 % of the room there is.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (height - keyboard) * _sheetMaxHeight,
          ),
          // The keyboard is spent: the content does not pad for it again.
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Puts a dialog in the middle of the window, above the keyboard, 24 dp from
/// the edges of the safe area, so it is no taller or wider than the room there
/// is. On a phone held sideways a camera takes one side alone, and the other
/// keeps as much free: what lies under the dialog is centred in the window too.
class _DialogFrame extends StatelessWidget {
  const _DialogFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safe = MediaQuery.paddingOf(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: keyboard),
      child: SafeArea(
        minimum: EdgeInsets.symmetric(
          horizontal: math.max(safe.left, safe.right),
        ),
        child: Padding(
          padding: EdgeInsets.all(context.nf.spacing.s24),
          child: Center(
            child: MediaQuery.removeViewInsets(
              context: context,
              removeBottom: true,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Grows and fades a popover about its target.
class _PopoverTransition extends StatelessWidget {
  const _PopoverTransition({
    required this.animation,
    required this.reduced,
    required this.target,
    required this.child,
  });

  final Animation<double> animation;

  final bool reduced;

  final Rect? target;

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // The frame's own size: the target is in the coordinates of the overlay
    // the route is laid out in, which is not the window when the navigator
    // sits below a title bar, or beside a rail (1C-17 review).
    builder: (context, frame) {
      final size = frame.biggest;
      final box = target;
      // The point the popover grows from, under the start edge of its target,
      // as an alignment in the frame.
      final at = box == null
          ? null
          : (Directionality.of(context) == TextDirection.ltr
                ? box.bottomLeft
                : box.bottomRight);
      final alignment = at == null || size.isEmpty || !size.isFinite
          ? Alignment.center
          : Alignment(2 * at.dx / size.width - 1, 2 * at.dy / size.height - 1);
      return _fadeScale(animation, reduced, child, alignment: alignment);
    },
  );
}

/// Puts a popover at its target.
class _PopoverFrame extends StatelessWidget {
  const _PopoverFrame({required this.target, required this.child});

  final Rect? target;

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
    delegate: _PopoverLayout(
      target: target,
      textDirection: Directionality.of(context),
      safe: MediaQuery.paddingOf(context),
      margin: context.nf.spacing.s12,
    ),
    child: child,
  );
}

/// Places a popover under its target, its start edge on the target's, or at the
/// start corner of a point, which is a target with no size. On an axis where it
/// would leave the room, which is the window less its safe area and a margin, it
/// flips to the other side of the target (its end edge on the target's, its
/// bottom edge on the target's top), and then it is kept inside the room. With no
/// target it is in the middle.
class _PopoverLayout extends SingleChildLayoutDelegate {
  const _PopoverLayout({
    required this.target,
    required this.textDirection,
    required this.safe,
    required this.margin,
  });

  final Rect? target;

  final TextDirection textDirection;

  final EdgeInsets safe;

  final double margin;

  Rect _room(Size size) => Rect.fromLTRB(
    safe.left + margin,
    safe.top + margin,
    size.width - safe.right - margin,
    size.height - safe.bottom - margin,
  );

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(_room(constraints.biggest).size);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final room = _room(size);
    final at = target;
    if (at == null) {
      return Offset(
        room.left + (room.width - childSize.width) / 2,
        room.top + (room.height - childSize.height) / 2,
      );
    }
    double x;
    if (textDirection == TextDirection.ltr) {
      x = at.left;
      if (x + childSize.width > room.right) x = at.right - childSize.width;
    } else {
      x = at.right - childSize.width;
      if (x < room.left) x = at.left;
    }
    var y = at.bottom;
    if (y + childSize.height > room.bottom) y = at.top - childSize.height;
    return Offset(
      clampDouble(x, room.left, room.right - childSize.width),
      clampDouble(y, room.top, room.bottom - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_PopoverLayout oldDelegate) =>
      target != oldDelegate.target ||
      textDirection != oldDelegate.textDirection ||
      safe != oldDelegate.safe ||
      margin != oldDelegate.margin;
}
