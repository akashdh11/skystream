import 'dart:math' as math;
import 'dart:ui' show AppLifecycleState, PointerDeviceKind;

import 'package:flutter/foundation.dart' show ValueListenable, VoidCallback;
import 'package:flutter/gestures.dart' show PointerEvent;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderBox, RenderProxyBox;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart'
    show
        Axis,
        BuildContext,
        Focus,
        MediaQuery,
        ModalRoute,
        MouseRegion,
        RenderObject,
        ScrollPosition,
        Scrollable,
        SingleChildRenderObjectWidget,
        State,
        StatefulWidget,
        TickerMode,
        TickerModeData,
        Widget,
        WidgetsBinding,
        WidgetsBindingObserver;

import '../../input/input_modality.dart' show InputModality, InputModalityScope;
import '../../overlays/nf_overlay_route.dart' show NfOverlayRoute;
import '../../tokens/nf_motion.dart' show NfMotion;
import 'hero_rotation.dart' show HeroPause, HeroRotation;

/// What holds a hero's rotation (Rulings 3C-5 and 3C-10), read by a small
/// widget of its own below the hero's state, so a flip rebuilds none of the
/// hero's content, and holding or releasing a pause asks for no frame. The
/// hero builds it round its band, and gives it what it reads of the hero's
/// state: the [rotation] it holds, and the person's pause, [personPaused]
/// (Ruling 3C-62, m10).
///
/// The kit's own: the barrel does not export it.
///
/// - **person:** a person's pause, while [personPaused] says so: the pause
///   toggle's, on every device but a TV.
/// - **hovered:** a mouse over the hero, from where it comes in to where it
///   leaves. A finger, or a pen that hovers, holds nothing (plan 3S, decision
///   7). It is a pause of its own, so its end leaves the person's held.
/// - **focused:** focus inside the hero, heard by a `Focus` round it that
///   takes none itself, while focus is shown (`InputModality.focusVisibleOf`).
/// - **outOfView:** under half of the hero's height in its vertical scroll
///   view's viewport, read at each position change and after each layout of
///   the hero; with no scroll view, wholly in view.
/// - **tickersOff:** its `TickerMode` off, read as `NfArtwork` reads it, its
///   notifier taken up again as it moves.
/// - **covered:** a kit overlay open (`NfOverlayRoute.openCount`), or its
///   route not the current one, which a page pushed over it turns at once.
/// - **background:** a lifecycle state other than resumed, inactive included,
///   heard as an observer, so a jump from any state to any other is heard; no
///   state yet reads as resumed.
/// - **idle:** a minute with no key or pointer event.
/// - **reducedMotion** and **screenReader:** `NfMotion.reduced` and
///   `MediaQuery.accessibleNavigationOf`.
///
/// The hero holds these itself, and does not lean on the idle signal for the
/// background, the tickers or a covering route.
class HeroPauses extends StatefulWidget {
  /// The pauses of [rotation], round [child], with the person's pause that
  /// [personPaused] says.
  const HeroPauses({
    super.key,
    required this.rotation,
    required this.personPaused,
    required this.child,
  });

  /// The rotation the pauses hold: the hero's.
  final HeroRotation rotation;

  /// Whether a person's pause holds the rotation: the pause toggle's.
  final ValueListenable<bool> personPaused;

  /// The hero's band: what focus comes into, and what its scroll view moves.
  final Widget child;

  @override
  State<HeroPauses> createState() => _HeroPausesState();
}

class _HeroPausesState extends State<HeroPauses> with WidgetsBindingObserver {
  /// How long with no key or pointer event pauses the hero (spec §6).
  static const Duration _idleAfter = Duration(seconds: 60);

  /// Whether focus is inside the hero, and whether focus shows.
  bool _focusInside = false;
  bool _focusVisible = false;

  /// Whether the hero's route is not the current one.
  bool _routeCovered = false;

  /// What the hero's tickers, its idle time and its scroll view say, as last
  /// taken up.
  ValueListenable<TickerModeData>? _tickerMode;
  ValueListenable<bool>? _idle;
  ScrollPosition? _position;

  /// Whether a reading of the hero's place in its viewport waits for the end
  /// of this frame.
  bool _measureDue = false;

  HeroRotation get _rotation => widget.rotation;

  void _pause(HeroPause why, bool held) {
    if (held) {
      _rotation.hold(why);
    } else {
      _rotation.release(why);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pause(
      HeroPause.background,
      _backgrounded(WidgetsBinding.instance.lifecycleState),
    );
    NfOverlayRoute.openCount.addListener(_readCovered);
    widget.personPaused.addListener(_readPerson);
    _readPerson();
  }

  @override
  void didUpdateWidget(HeroPauses oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.personPaused, oldWidget.personPaused)) return;
    oldWidget.personPaused.removeListener(_readPerson);
    widget.personPaused.addListener(_readPerson);
    _readPerson();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _focusVisible = InputModality.focusVisibleOf(context);
    _pause(HeroPause.focused, _focusInside && _focusVisible);
    _pause(HeroPause.reducedMotion, NfMotion.reduced(context));
    _pause(HeroPause.screenReader, MediaQuery.accessibleNavigationOf(context));
    _routeCovered = ModalRoute.isCurrentOf(context) == false;
    _readCovered();
    _takeUpTickerMode();
    final idle = InputModalityScope.idleFor(context, _idleAfter);
    if (!identical(idle, _idle)) {
      _idle?.removeListener(_readIdle);
      _idle = idle..addListener(_readIdle);
    }
    _readIdle();
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_measure);
      _position = position?..addListener(_measure);
    }
    _measureAfterFrame();
  }

  @override
  void activate() {
    super.activate();
    // Taken up with no dependency, so a move tells nothing else.
    _takeUpTickerMode();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NfOverlayRoute.openCount.removeListener(_readCovered);
    widget.personPaused.removeListener(_readPerson);
    _tickerMode?.removeListener(_readTickerMode);
    _idle?.removeListener(_readIdle);
    _position?.removeListener(_measure);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _pause(HeroPause.background, _backgrounded(state));

  /// Every state but resumed pauses, inactive included; no state yet reads as
  /// resumed (Ruling 3C-5; M6).
  static bool _backgrounded(AppLifecycleState? state) =>
      state != null && state != AppLifecycleState.resumed;

  void _readPerson() => _pause(HeroPause.person, widget.personPaused.value);

  /// A pointer came over the hero, or left it. A pen that hovers over the glass
  /// is told of here too, and holds nothing.
  void _hover(PointerEvent event, {required bool over}) {
    if (event.kind == PointerDeviceKind.mouse) _pause(HeroPause.hovered, over);
  }

  void _focusChanged(bool inside) {
    _focusInside = inside;
    _pause(HeroPause.focused, inside && _focusVisible);
  }

  void _takeUpTickerMode() {
    final mode = TickerMode.getValuesNotifier(context);
    if (!identical(mode, _tickerMode)) {
      _tickerMode?.removeListener(_readTickerMode);
      _tickerMode = mode..addListener(_readTickerMode);
    }
    _readTickerMode();
  }

  void _readTickerMode() =>
      _pause(HeroPause.tickersOff, !(_tickerMode?.value.enabled ?? true));

  void _readIdle() => _pause(HeroPause.idle, _idle?.value ?? false);

  void _readCovered() => _pause(
    HeroPause.covered,
    NfOverlayRoute.openCount.value > 0 || _routeCovered,
  );

  /// Reads the hero's place in its viewport once this frame is laid out.
  void _measureAfterFrame() {
    if (_measureDue) return;
    _measureDue = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _measureDue = false;
      if (mounted) _measure();
    });
  }

  /// How much of the hero is in its viewport: its span, from where a reveal
  /// at its top would scroll to, less where the view is, clipped to the
  /// viewport. Under half pauses it. In a frame's build or layout the reading
  /// waits for the frame's end.
  void _measure() {
    if (!mounted) return;
    final position = _position;
    if (position == null) {
      _pause(HeroPause.outOfView, false);
      return;
    }
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _measureAfterFrame();
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        !position.hasPixels ||
        !position.hasViewportDimension) {
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) {
      _pause(HeroPause.outOfView, false);
      return;
    }
    final height = box.size.height;
    final top = viewport.getOffsetToReveal(box, 0).offset - position.pixels;
    final shown =
        math.min(top + height, position.viewportDimension) - math.max(top, 0);
    _pause(HeroPause.outOfView, height > 0 && shown < height / 2);
  }

  /// After a layout of the hero, its place is read again.
  void _laidOut() {
    if (_position != null) _measureAfterFrame();
  }

  @override
  Widget build(BuildContext context) => _LaidOut(
    onLayout: _laidOut,
    child: MouseRegion(
      // It only watches: what lies behind the hero still hears the pointer.
      opaque: false,
      onEnter: (event) => _hover(event, over: true),
      onExit: (event) => _hover(event, over: false),
      child: Focus(
        // Hears focus come into the hero and leave it, without taking focus
        // itself or adding to the semantics.
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: _focusChanged,
        child: widget.child,
      ),
    ),
  );
}

/// Tells [onLayout] after each layout of its child: the hero's place in its
/// viewport is read again after a layout that may have moved it.
class _LaidOut extends SingleChildRenderObjectWidget {
  const _LaidOut({required this.onLayout, required super.child});

  final VoidCallback onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLaidOut(onLayout);

  @override
  void updateRenderObject(BuildContext context, _RenderLaidOut renderObject) =>
      renderObject.onLayout = onLayout;
}

class _RenderLaidOut extends RenderProxyBox {
  _RenderLaidOut(this.onLayout);

  VoidCallback onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}
