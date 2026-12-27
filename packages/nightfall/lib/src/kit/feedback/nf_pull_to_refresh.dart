import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/animation.dart'
    show AnimationController, Curve, Curves, Simulation;
import 'package:flutter/foundation.dart'
    show AsyncCallback, Listenable, ValueNotifier;
import 'package:flutter/gestures.dart'
    show DragUpdateDetails, PointerDeviceKind;
import 'package:flutter/painting.dart' show AlignmentDirectional, AxisDirection;
import 'package:flutter/rendering.dart' show StackFit;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        CustomPaint,
        IgnorePointer,
        MediaQuery,
        NotificationListener,
        OverscrollIndicatorNotification,
        OverscrollNotification,
        PositionedDirectional,
        RepaintBoundary,
        ScrollEndNotification,
        ScrollMetrics,
        ScrollNotification,
        ScrollStartNotification,
        ScrollUpdateNotification,
        Semantics,
        Size,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        TickerProviderStateMixin,
        Widget,
        defaultScrollNotificationPredicate;
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;
import 'nf_pull_disc.dart';

/// How long the disc takes to its place or back up, and how, as Android's does it.
const Duration _glide = Duration(milliseconds: 200);
const Curve _glideCurve = Curves.easeOutQuart;

/// How long the disc takes to shrink away once the page has answered.
const Duration _shrink = Duration(milliseconds: 150);

/// The arrow before a finger that lets go asks the page, and how soon it is whole
/// after that.
const double _faint = 0.3;
const Duration _inks = Duration(milliseconds: 60);

/// Pull to refresh (plan 3S, decision 14; the owner, 29 December 2026: as in Chrome):
/// a finger that pulls the page down from its top asks for what the page shows again.
///
/// A disc comes down from the page's top edge over [child], the page's scroll view,
/// half as fast as the finger, with an arrow that grows and turns as it goes. The
/// arrow is faint until the finger has gone far enough; from there on it is whole, and
/// letting go asks the page. The disc then goes back to its place, turns until the
/// page has answered, one turn of a spinner at least, and shrinks away. A finger that
/// lets go before that, or goes back, asks nothing, and the disc goes up again
/// (`nf_pull_disc.dart` has the figures). It is a disc of `NfColors.surface3` with the
/// accent's arrow, and has no shadow and no outline.
///
/// The pull is that of a vertical scroll view directly in [child]; a row of cards or a
/// list inside the page starts none. A page that may be shorter than the screen gives
/// its scroll view `AlwaysScrollableScrollPhysics`, or there is nothing to pull.
///
/// ## By touch alone
///
/// A finger or a pen pulls. A mouse and a trackpad don't: a wheel or two
/// fingers that scroll a page back to its top go on past it all the time, and
/// each would ask again. No key does, and a TV gets [child] and nothing else.
/// Those devices need a control of their own for it, a Refresh button say.
///
/// ## While it runs
///
/// The disc stays until [onRefresh]'s future is done, and a pull until then
/// does nothing. What the page shows is the page's own: this keeps [child] as
/// it is. A refresh that fails with an `Exception` ends as one that worked does, and
/// the exception goes no further, so [onRefresh] says itself what the person has to
/// know. An `Error`, a bug, ends it too, and goes on to the app's crash record. A page
/// that goes away in the middle of a refresh lets it be.
///
/// A page that loads by itself, with no pull and no button that says so, is [busy]:
/// the disc grows at its place and turns until it isn't any more.
///
/// A screen reader hears [semanticLabel] once as either starts, from a live region
/// that is there while it runs.
///
/// At rest nothing of it is on the page and it asks for no frame. The disc turns under
/// Reduce Motion too, as every spinner of the kit does: it stands for a real wait
/// (`NfSpinner`). There it comes and goes at once.
class NfPullToRefresh extends StatefulWidget {
  /// Pulls down from the top of [child] call [onRefresh].
  const NfPullToRefresh({
    super.key,
    required this.onRefresh,
    this.busy = false,
    this.edgeOffset,
    this.semanticLabel,
    required this.child,
  });

  /// Asks for the page's content again; the disc goes when its future is
  /// done. It is never called while one of its futures still runs.
  final AsyncCallback onRefresh;

  /// Whether the page loads with no pull, which the disc shows by itself. A pull until
  /// then does nothing.
  final bool busy;

  /// How far below the top of [child] the disc comes out: the height of what
  /// lies over the page there, a header that stays say. Null, the default, is
  /// the system bar's (`MediaQuery.paddingOf`), which is 0 inside a `SafeArea`.
  final double? edgeOffset;

  /// What a screen reader says while a refresh runs, or null for Material's own
  /// word for it, "Refresh", in the person's language.
  final String? semanticLabel;

  /// The page: its scroll view, or a box that holds it and nothing else that
  /// scrolls.
  final Widget child;

  @override
  State<NfPullToRefresh> createState() => _NfPullToRefreshState();
}

/// What the disc does.
enum _Stage {
  /// It isn't there.
  rest,

  /// It goes with the finger.
  pulled,

  /// It goes to its place, or grows there.
  comes,

  /// It turns in its place.
  turns,

  /// It goes up again, or shrinks away.
  goes,
}

class _NfPullToRefreshState extends State<NfPullToRefresh>
    with TickerProviderStateMixin {
  _Stage _stage = _Stage.rest;

  /// Whether a refresh runs: [NfPullToRefresh.onRefresh] was called and its
  /// future is not done.
  bool _running = false;

  /// Whether the scroll that goes on began with a finger at the page's top.
  bool _mayPull = false;

  /// How far the finger has pulled.
  final ValueNotifier<double> _finger = ValueNotifier(0);

  /// The disc on its way by itself, from [_from] to [_to]; how strong its arrow is; and
  /// for how many seconds it has turned.
  late final AnimationController _way = AnimationController(vsync: this);
  late final AnimationController _ink = AnimationController(
    vsync: this,
    duration: _inks,
  );
  late final AnimationController _turn = AnimationController.unbounded(
    vsync: this,
  );
  late final Listenable _moves = Listenable.merge([_finger, _way, _ink, _turn]);
  ({double top, double scale}) _from = (top: 0, scale: 0), _to = _place;
  Curve _curve = _glideCurve;

  /// The arc as the finger let go of it, which turns on from there.
  PullArc _held = kPullNoArc;

  /// The disc's own place, whole.
  static const ({double top, double scale}) _place = (top: kPullRest, scale: 1);

  bool _television = false;

  /// Where the disc comes out, and the screen's size as it did: what lies over the page
  /// may grow while the disc is there, as a header that says what failed, and the disc
  /// stays where it is.
  double _edge = 0;
  Size? _screen;

  /// Whether something runs that the disc stands for.
  bool get _wanted => _running || widget.busy;

  @override
  void initState() {
    super.initState();
    _turn.addListener(_ifDone);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _television = InputModality.televisionOf(context);
    if (widget.busy && _stage == _Stage.rest) _comeAlone();
  }

  @override
  void didUpdateWidget(NfPullToRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && !oldWidget.busy) _comeAlone();
  }

  @override
  void dispose() {
    _finger.dispose();
    _way.dispose();
    _ink.dispose();
    _turn.dispose();
    super.dispose();
  }

  /// Calls the page's refresh and is done with it, however it ends. Nobody waits for
  /// this future, so an error that it lets by, a bug, is unhandled: the app's crash
  /// record hears it.
  Future<void> _refresh() async {
    _running = true;
    try {
      await widget.onRefresh();
    } on Exception {
      // The page says what failed. Here the disc goes, and that is all.
    } finally {
      _running = false;
      if (mounted) _ifDone();
    }
  }

  /// The disc as it is now.
  PullLook _look() {
    if (_stage == _Stage.pulled) {
      return PullLook(
        top: pullTopOf(_finger.value),
        arc: pullArcOf(_finger.value),
        ink: _faint + (1 - _faint) * _ink.value,
      );
    }
    final (:top, :scale) = _now;
    return PullLook(
      top: top,
      scale: scale,
      arc: _stage == _Stage.comes && !_turn.isAnimating
          ? (start: _held.start, sweep: _held.sweep, arrow: 0)
          : _stage == _Stage.goes && !_turn.isAnimating
          ? kPullNoArc
          : turningArcOf(_held, _turn.value),
    );
  }

  /// Where the disc is on its way, and how big.
  ({double top, double scale}) get _now {
    if (_stage == _Stage.pulled) {
      return (top: pullTopOf(_finger.value), scale: 1);
    }
    final part = _curve.transform(_way.value);
    return (
      top: _from.top + (_to.top - _from.top) * part,
      scale: _from.scale + (_to.scale - _from.scale) * part,
    );
  }

  /// Sends the disc from where it is, or from [from], [to] a place, and calls [then]
  /// once it is there. Under Reduce Motion it is there at once.
  void _send(
    _Stage stage, {
    ({double top, double scale})? from,
    required ({double top, double scale}) to,
    required Duration within,
    required Curve curve,
    required void Function() then,
  }) {
    _from = from ?? _now;
    _to = to;
    _curve = curve;
    _stage = stage;
    _way.duration = NfMotion.reduced(context) ? Duration.zero : within;
    unawaited(
      _way.forward(from: 0).then((_) {
        if (mounted && _stage == stage) then();
      }),
    );
  }

  void _startTurning() {
    if (!_turn.isAnimating) _turn.animateWith(_Seconds());
  }

  /// The disc comes for a load that no finger asked for: it grows at its place, or stays
  /// if it is there.
  void _comeAlone() {
    if (_television) return;
    if (_stage case _Stage.pulled || _Stage.comes || _Stage.turns) return;
    final gone = _stage == _Stage.rest;
    if (gone) _held = kPullNoArc;
    _send(
      _Stage.comes,
      from: gone ? (top: kPullRest, scale: 0) : null,
      to: _place,
      within: _glide,
      curve: _glideCurve,
      then: _turns,
    );
    _startTurning();
  }

  void _turns() {
    _stage = _Stage.turns;
    _startTurning();
    _ifDone();
  }

  /// The disc shrinks away once nothing runs any more, after one turn of a spinner at
  /// least: less would only flicker.
  void _ifDone() {
    if (_stage != _Stage.turns || _wanted) return;
    final least = context.nf.motion.spinnerTurn;
    if (_turn.value * Duration.microsecondsPerSecond < least.inMicroseconds) {
      return;
    }
    setState(
      () => _send(
        _Stage.goes,
        to: (top: kPullRest, scale: 0),
        within: _shrink,
        curve: Curves.easeInOut,
        then: _rests,
      ),
    );
  }

  void _rests() {
    _turn.stop();
    setState(() => _stage = _Stage.rest);
  }

  /// Follows the page's own scroll. It is a pull from the page's top on, by a finger that
  /// began there: what the page scrolls itself is none.
  bool _onScroll(ScrollNotification notification) {
    if (!defaultScrollNotificationPredicate(notification) ||
        notification.metrics.axisDirection != AxisDirection.down) {
      return false;
    }
    switch (notification) {
      case ScrollStartNotification(:final dragDetails):
        _mayPull =
            _stage == _Stage.rest &&
            dragDetails != null &&
            notification.metrics.extentBefore == 0 &&
            switch (dragDetails.kind) {
              PointerDeviceKind.mouse || PointerDeviceKind.trackpad => false,
              _ => true,
            };
      case ScrollUpdateNotification(:final dragDetails) ||
          OverscrollNotification(:final dragDetails):
        // A page that goes on by itself: the finger has let go of it.
        dragDetails == null
            ? _letGo()
            : _pull(dragDetails, notification.metrics);
      case ScrollEndNotification():
        _letGo();
    }
    return false;
  }

  void _pull(DragUpdateDetails finger, ScrollMetrics page) {
    final by = finger.primaryDelta ?? 0;
    // The page goes back to its top first.
    if (!_mayPull || by > 0 && page.extentBefore > 0) return;
    final to = math.max(0.0, _finger.value + by);
    if (_stage == _Stage.rest) {
      if (to == 0) return;
      _ink.value = 0;
      setState(() => _stage = _Stage.pulled);
    }
    _finger.value = to;
    pullAsks(to) ? _ink.forward() : _ink.reverse();
  }

  void _letGo() {
    _mayPull = false;
    if (_stage != _Stage.pulled) return;
    final asks = pullAsks(_finger.value);
    if (asks) unawaited(_refresh());
    _held = asks ? pullArcOf(_finger.value) : kPullNoArc;
    setState(
      () => _wanted
          ? _send(
              _Stage.comes,
              to: _place,
              within: _glide,
              curve: _glideCurve,
              then: _turns,
            )
          : _send(
              _Stage.goes,
              to: (top: -kPullDisc, scale: 1),
              within: _glide,
              curve: _glideCurve,
              then: _rests,
            ),
    );
    _finger.value = 0;
  }

  /// The page's own stretch past its top gives way to the disc.
  bool _onStretch(OverscrollIndicatorNotification notification) {
    if (notification.depth == 0 && notification.leading && _mayPull) {
      notification.disallowIndicator();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_television) return widget.child;
    final tokens = context.nf;
    final screen = MediaQuery.sizeOf(context);
    if (_stage == _Stage.rest || screen != _screen) {
      _edge = widget.edgeOffset ?? MediaQuery.paddingOf(context).top;
      _screen = screen;
    }
    final edge = _edge;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: NotificationListener<OverscrollIndicatorNotification>(
            onNotification: _onStretch,
            child: widget.child,
          ),
        ),
        if (_stage != _Stage.rest)
          PositionedDirectional(
            top: edge,
            start: 0,
            end: 0,
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(kPullDisc, kPullMost + kPullDisc),
                    painter: PullDiscPainter(
                      repaint: _moves,
                      look: _look,
                      disc: tokens.colors.surface3,
                      arc: tokens.colors.accent,
                      stroke: tokens.sizes.spinnerStrokeS,
                    ),
                  ),
                ),
              ),
            ),
          ),
        // Over the disc, so a screen reader that explores the page finds the word where
        // it turns, and the page round it as ever. It is empty, so it takes no pointer.
        if (_stage == _Stage.comes || _stage == _Stage.turns)
          PositionedDirectional(
            top: edge + kPullRest,
            start: 0,
            end: 0,
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: Semantics(
                container: true,
                liveRegion: true,
                label:
                    widget.semanticLabel ??
                    MaterialLocalizations.of(context)
                        .refreshIndicatorSemanticLabel,
                child: const SizedBox.square(dimension: kPullDisc),
              ),
            ),
          ),
      ],
    );
  }
}

/// The time as it goes by, in seconds, for as long as it takes.
class _Seconds extends Simulation {
  @override
  double x(double time) => time;

  @override
  double dx(double time) => 1;

  @override
  bool isDone(double time) => false;
}
