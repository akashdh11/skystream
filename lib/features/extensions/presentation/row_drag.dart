import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show
        DeviceGestureSettings,
        Drag,
        DragEndDetails,
        DragUpdateDetails,
        GestureBinding,
        ImmediateMultiDragGestureRecognizer,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/hub_list.dart';

/// Rows of a page that a finger or a mouse takes to another place by their grips
/// ([NfExtensionHandle]).
///
/// The one in the hand is a picture over the page, under the pointer. The list has
/// an empty place where it would come to lie, and is laid anew each time that is
/// another one, so what a person sees is what they get. At the view's ends the page
/// scrolls on. Let go, the row glides to its place; the page hears where that is at
/// once ([droppedAt]). A pointer that is taken away by the system puts it back.
///
/// The list is the page's own all along, with its known heights: nothing in it is
/// built for a drag, and only the row that is taken is drawn as a picture.
mixin RowDrag<W extends ConsumerStatefulWidget>
    on HubListPage<W>, TickerProviderStateMixin<W> {
  /// Whether the row of [line] can go to another place now. It is asked of every
  /// line as the row in the hand moves.
  bool canMove(HubLine line);

  /// Which place the row [id] has among those that can move, from 0, as it was
  /// before it was taken; null when it isn't there.
  int? placeOf(String id);

  /// Lays the page's lines anew, with the row in the hand at its place ([inHand]).
  void layLines();

  /// The row [id] was let go at the place [place], from 0, among those that can move.
  void droppedAt(BuildContext context, String id, int place);

  /// How much of the view is covered at its top and at its foot: the page scrolls on
  /// for a row that is held there.
  ({double top, double foot}) get covered;

  _Hand? _hand;

  /// The row in the hand, and the place where it would lie, from 0, among those that
  /// can move; null for none.
  ({String id, int place})? get inHand => switch (_hand) {
    _Hand(isLifted: true, :final id, :final place) => (id: id, place: place),
    _ => null,
  };

  @override
  bool get goByHand => _hand?.isLifted ?? false;

  /// Those that go up to their places. Each lies over the card of the next one still,
  /// which is drawn after it else.
  @override
  bool Function(int index)? get raised => _isRaised;

  bool _isRaised(int index) {
    final line = rowsNow.lines.elementAtOrNull(index);
    return (_slides[line?.id]?.by.value ?? 0) > 0;
  }

  /// Below a finger's own slop, so that the page doesn't scroll in its stead.
  late final ImmediateMultiDragGestureRecognizer _grips =
      ImmediateMultiDragGestureRecognizer(debugOwner: this)
        ..gestureSettings = const DeviceGestureSettings(touchSlop: 4)
        ..onStart = _starts;

  final OverlayPortalController _over = OverlayPortalController(
    debugLabel: 'row in hand',
  );
  EdgeDraggingAutoScroller? _scroller;

  /// The rows that go to their new places, by their ids.
  final Map<String, _Slide> _slides = {};
  Ticker? _sliding;
  Duration _now = Duration.zero;

  /// Brings a row that was let go to its place.
  AnimationController? _glide;

  /// The row whose grip has a pointer that hasn't moved yet, and where that is.
  ({String id, BuildContext row, Offset at})? _asked;

  /// A pointer came down on the grip of the row [id], whose context is [row].
  void take(BuildContext row, String id, PointerDownEvent event) {
    // The last one may be on its way to its place still.
    if (_hand?.isLetGo ?? false) _lies();
    if (_hand != null || isOnTheWay) return;
    _asked = (id: id, row: row, at: event.position);
    _grips.addPointer(event);
  }

  /// What the row [id] is drawn under its place by, on its way there.
  ValueListenable<double>? slideOf(String id) => _slides[id]?.by;

  Drag? _starts(Offset at) {
    final asked = _asked;
    // Of two fingers on two grips the one that came last has its row.
    if (asked == null || asked.at != at) return null;
    _asked = null;
    if (!mounted || _hand != null || !asked.row.mounted) return null;
    letGoOfSearch();
    final hand = _hand = _Hand(this, asked.id, pointer: at);
    // Its picture is that of a frame that is drawn whole.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _lifts(hand, asked.row))
      ..scheduleFrame();
    return hand;
  }

  void _lifts(_Hand hand, BuildContext row) {
    if (!identical(_hand, hand) || !mounted) return;
    final box = row.mounted
        ? row.findAncestorRenderObjectOfType<RenderRepaintBoundary>()
        : null;
    final place = _movable.indexOf(hand.id);
    final scrollable = pageScrollable();
    if (hand.isLetGo ||
        box == null ||
        !box.attached ||
        place < 0 ||
        scrollable == null) {
      _hand = null;
      return;
    }
    final ratio = View.of(context).devicePixelRatio;
    final corner = box.localToGlobal(Offset.zero);
    final line = rowsNow.lines.firstWhere((line) => line.id == hand.id);
    hand
      ..picture = box.toImageSync(pixelRatio: ratio)
      ..size = box.size
      ..left = corner.dx
      ..grip = hand.from.dy - corner.dy
      ..rim = _frameOf(line).top
      ..place = place;
    _scroller = EdgeDraggingAutoScroller(
      scrollable,
      onScrollViewScrolled: () => _follows(hand),
      velocityScalar: 50,
    );
    _over.show();
    setState(() {});
    _follows(hand);
  }

  /// The ids of the rows that can move, in the order they were last laid in.
  List<String> get _movable => [
    for (final line in rowsNow.lines)
      if (canMove(line)) line.id,
  ];

  RenderSliverRowList? get _drawnList {
    final list = rowList.currentContext?.findRenderObject();
    return list is RenderSliverRowList && list.geometry != null && isDrawn
        ? list
        : null;
  }

  /// Where the list's first line starts on the screen, though it may be scrolled out
  /// of it.
  double _startOf(RenderSliverRowList list) =>
      MatrixUtils.transformPoint(list.getTransformTo(null), Offset.zero).dy -
      list.constraints.scrollOffset;

  /// Where the row [id] starts on the screen, within its card; null while nobody can
  /// say.
  double? _topOf(String id) {
    final list = _drawnList;
    final at = rowsNow.lines.indexWhere((line) => line.id == id);
    return list == null || at < 0
        ? null
        : _startOf(list) + list.topOf(at) + _frameOf(rowsNow.lines[at]).top;
  }

  /// What the card adds to the row at the place of [line]: its top and its foot stay
  /// with the first place and the last, whichever row comes there.
  ({double top, double all}) _frameOf(HubLine line) =>
      NfExtensionRow.frameOf(context.nf, line.place);

  /// How high each row that can move is by itself, by its id.
  Map<String, double> _heightsIn(RenderSliverRowList list) => {
    for (final (at, line) in rowsNow.lines.indexed)
      if (canMove(line)) line.id: list.heights[at] - _frameOf(line).all,
  };

  /// A wheel turns over the row in the hand: the page goes on under it.
  void _wheels(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final hand = _hand, position = pageScrollable()?.position;
      if (hand == null || position == null) return;
      position.pointerScroll((event as PointerScrollEvent).scrollDelta.dy);
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _follows(hand))
        ..scheduleFrame();
    });
  }

  /// Takes the row to where its pointer is, and the others out of its way.
  void _follows(_Hand hand) {
    if (!identical(_hand, hand) || !hand.isLifted || hand.isLetGo) return;
    hand.goes();
    final list = _drawnList;
    if (list == null) {
      // It is laid anew in this frame.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _follows(hand))
        ..scheduleFrame();
      return;
    }
    final place = _placeFor(hand, list);
    if (place != hand.place) {
      final before = _topsAt(hand.id, hand.place, list);
      final now = _topsAt(hand.id, place, list);
      hand.place = place;
      for (final MapEntry(key: id, value: top) in now.entries) {
        if (id != hand.id) _slidesFrom(before[id]! - top, id);
      }
      layLines();
    }
    _scrollsFor(hand);
  }

  /// The page scrolls on as soon as the row in [hand] is over the view's edge, for a
  /// thumb doesn't get to the end of a screen. A very high row has to come nearer, and
  /// so has each in a low window.
  void _scrollsFor(_Hand hand) {
    final scroller = _scroller;
    if (scroller == null) return;
    final box = scroller.scrollable.context.findRenderObject()! as RenderBox;
    final view = box.localToGlobal(Offset.zero) & box.size;
    final (:top, :foot) = covered;
    final most = math.max(0.0, (view.height - top - foot) / 3);
    double reach(double edge) => math.min(edge.clamp(24.0, 64.0), most);
    final at = hand.pointer.dy, gone = at - hand.from.dy;
    final over = at - reach(hand.grip) - top;
    final under = at + reach(hand.size.height - hand.grip) + foot;
    // One that is taken where it hangs over the edge has to be moved there first.
    hand
      ..goesUp |= over >= view.top || gone <= -8
      ..goesDown |= under <= view.bottom || gone >= 8;
    scroller.startAutoScrollIfNecessary(
      Rect.fromLTRB(
        hand.left,
        hand.goesUp ? over : at,
        hand.left + 1,
        hand.goesDown ? under : at,
      ),
    );
  }

  /// Which place the row in [hand] is nearest to. It goes by the others alone, so it
  /// is the same wherever the row lies now.
  int _placeFor(_Hand hand, RenderSliverRowList list) {
    final at = hand.pointer.dy - hand.grip + hand.rim - _startOf(list);
    final lines = rowsNow.lines;
    final others = [...(_heightsIn(list)..remove(hand.id)).values];
    var nearest = hand.place, place = 0;
    var least = double.infinity, top = 0.0;
    for (final (index, line) in lines.indexed) {
      if (!canMove(line)) {
        top += list.heights[index];
        continue;
      }
      // Here the row in the hand would start, with so many of the others over it.
      final frame = _frameOf(line);
      final off = (top + frame.top - at).abs();
      if (off < least) {
        least = off;
        nearest = place;
      }
      if (place < others.length) top += others[place] + frame.all;
      place++;
    }
    return nearest;
  }

  /// Where each row that can move starts in [list], within its card, with the row
  /// [id] at [place]. What can't move keeps its line.
  Map<String, double> _topsAt(String id, int place, RenderSliverRowList list) {
    final lines = rowsNow.lines;
    final heights = _heightsIn(list);
    final order = _movable..remove(id);
    final next = (order..insert(math.min(place, order.length), id)).iterator;
    final tops = <String, double>{};
    var top = 0.0;
    for (final (at, line) in lines.indexed) {
      if (!canMove(line)) {
        top += list.heights[at];
        continue;
      }
      final here = (next..moveNext()).current;
      final frame = _frameOf(line);
      tops[here] = top + frame.top;
      top += heights[here]! + frame.all;
    }
    return tops;
  }

  /// Lets the row [id] go to its place from [by] under it.
  void _slidesFrom(double by, String id) {
    if (by == 0 || NfMotion.reduced(context)) return;
    final ticker = _sliding ??= createTicker(_slideOn);
    if (!ticker.isActive) {
      _now = Duration.zero;
      unawaited(ticker.start());
    }
    (_slides[id] ??= _Slide()).starts(by, _now);
  }

  void _slideOn(Duration now) {
    _now = now;
    final NfMotion(standard: length, standardCurve: curve) = context.nf.motion;
    _slides.removeWhere((_, slide) => slide.goesOn(now, length, curve));
    if (_slides.isEmpty) _sliding?.stop();
  }

  /// The pointer has gone. Where it was [cancelled], the row goes back to where it
  /// was taken.
  void _letGo(_Hand hand, {required bool cancelled}) {
    if (!identical(_hand, hand) || hand.isLetGo) return;
    if (!hand.isLifted) {
      hand.isLetGo = true;
      return;
    }
    if (!cancelled && _drawnList == null && !hand.hasWaited) {
      // It went on since the list was laid anew, which shows in the next frame: only
      // then can be said where that is. One frame and no more: under another page the
      // list is laid out no more.
      hand.hasWaited = true;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _letGo(hand, cancelled: false))
        ..scheduleFrame();
      return;
    }
    _follows(hand);
    hand.isLetGo = true;
    _scroller?.stopAutoScroll();
    if (cancelled) {
      hand.place = placeOf(hand.id) ?? hand.place;
      layLines();
    } else {
      droppedAt(context, hand.id, hand.place);
    }
    setState(() {});
    if (NfMotion.reduced(context)) return _lies();
    final motion = context.nf.motion;
    hand.drops(motion.standardCurve);
    final glide = _glide ??= AnimationController(vsync: this)
      ..addListener(_glides)
      ..addStatusListener((status) {
        if (status.isCompleted) _lies();
      });
    unawaited((glide..duration = motion.standard).forward(from: 0));
  }

  void _glides() {
    final hand = _hand;
    if (hand == null) return;
    final top = _topOf(hand.id);
    hand.glides(_glide!.value, top == null ? null : top - hand.rim);
  }

  /// The row lies in its place, or there is none for it any more.
  void _lies() {
    final hand = _hand;
    if (hand == null) return;
    _hand = null;
    _glide?.stop();
    _scroller?.stopAutoScroll();
    _scroller = null;
    if (hand.isLifted) _over.hide();
    // The picture is on the screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => hand.dispose());
    if (!mounted) return;
    layLines();
    setState(() {});
  }

  /// The row in the hand is no row of the list any more, or the list is another one.
  void dropHand() {
    if (_hand != null) _lies();
  }

  /// [child], with the row in the hand over it.
  Widget withHand(Widget child) => OverlayPortal(
    controller: _over,
    overlayChildBuilder: (context) => switch (_hand) {
      final hand? when hand.isLifted => _InHand(hand, onSignal: _wheels),
      _ => const SizedBox.shrink(),
    },
    child: child,
  );

  @override
  void dispose() {
    _grips.dispose();
    _scroller?.stopAutoScroll();
    _sliding?.dispose();
    _glide?.dispose();
    _hand?.dispose();
    _hand = null;
    super.dispose();
  }
}

/// A row on its way to its place from where another one has made room.
final class _Slide {
  /// How far under its place it is drawn.
  final ValueNotifier<double> by = ValueNotifier(0);
  double _from = 0;
  Duration _since = Duration.zero;

  /// Its place is [by] further up than it was, from [now] on: it is drawn where it
  /// was drawn, and goes on from there.
  void starts(double by, Duration now) {
    _since = now;
    this.by.value = _from = this.by.value + by;
  }

  /// Goes to where it is at [now]; it takes [length]. Whether it is there.
  bool goesOn(Duration now, Duration length, Curve curve) {
    final part = ((now - _since).inMicroseconds / length.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    by.value = _from * (1 - curve.transform(part));
    return part == 1;
  }
}

/// A row in a person's hand, or on its way from there to its place.
class _Hand extends ChangeNotifier implements Drag {
  _Hand(this._page, this.id, {required this.pointer}) : from = pointer;

  final RowDrag _page;
  final String id;

  /// Where the pointer came down, and where it is, on the screen.
  final Offset from;
  Offset pointer;

  /// Its picture, once it is lifted.
  ui.Image? picture;
  Size size = Size.zero;

  /// Where it starts on the screen from the left, and how far down it the pointer
  /// has it.
  double left = 0, grip = 0;

  /// How much of the card's top is in its picture, over the row itself.
  double rim = 0;

  /// Its place, once it is lifted.
  int place = 0;

  bool get isLifted => picture != null;
  bool isLetGo = false;

  /// Whether the page may scroll for it to this side: once it was clear of the view's
  /// edge there, or was moved to it.
  bool goesUp = false, goesDown = false;

  /// Its pointer went before the list was laid out, and the next frame was waited for.
  bool hasWaited = false;

  /// Where it is drawn, from the screen's top.
  double top = 0;
  double _dropped = 0;
  Curve _curve = Curves.linear;

  /// It is where its pointer is.
  void goes() {
    top = pointer.dy - grip;
    notifyListeners();
  }

  void drops(Curve curve) {
    _dropped = top;
    _curve = curve;
  }

  /// It is [part] of the way to its place, which starts at [to] now.
  void glides(double part, double? to) {
    if (!isLetGo || to == null) return;
    top = _dropped + (to - _dropped) * _curve.transform(part);
    notifyListeners();
  }

  @override
  void update(DragUpdateDetails details) {
    // The first one says where the pointer came down, and how far it has gone.
    pointer += details.delta;
    _page._follows(this);
  }

  @override
  void end(DragEndDetails details) => _page._letGo(this, cancelled: false);

  @override
  void cancel() => _page._letGo(this, cancelled: true);

  @override
  void dispose() {
    picture?.dispose();
    picture = null;
    super.dispose();
  }
}

/// The row in the hand over the page, on a card of its own.
class _InHand extends StatelessWidget {
  const _InHand(this.hand, {required this.onSignal});

  final _Hand hand;
  final ValueChanged<PointerSignalEvent> onSignal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final corners = BorderRadius.circular(tokens.radii.card);
    final picture = SizedBox.fromSize(
      key: const ValueKey<String>('row-in-hand'),
      size: hand.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: tokens.elevation.popover,
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: corners,
            border: Border.all(color: tokens.colors.outline),
          ),
          child: ClipRRect(
            borderRadius: corners,
            child: RawImage(image: hand.picture, fit: BoxFit.fill),
          ),
        ),
      ),
    );
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: hand.isLetGo,
        child: MouseRegion(
          cursor: SystemMouseCursors.grabbing,
          child: Listener(
            onPointerSignal: onSignal,
            behavior: HitTestBehavior.opaque,
            child: ExcludeSemantics(
              child: ListenableBuilder(
                listenable: hand,
                builder: (context, picture) => Align(
                  alignment: Alignment.topLeft,
                  child: Transform.translate(
                    offset: _here(context, Offset(hand.left, hand.top)),
                    child: picture,
                  ),
                ),
                child: picture,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [at] on the screen, in the overlay.
  static Offset _here(BuildContext context, Offset at) =>
      (Overlay.of(context).context.findRenderObject()! as RenderBox)
          .globalToLocal(at);
}
