import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderSliver, RenderSliverMultiBoxAdaptor;
import 'package:flutter/widgets.dart';

import '../adaptive/reduce_motion.dart';
import 'focus_group.dart'
    show declaredBandReveal, enclosingFocusGroup, isNearestScrollable;
import 'focus_registry.dart';
import 'page_glide.dart';
import 'reveal_insets.dart';
import 'reveal_policy.dart';

/// Scrolls a widget into view, to where a [RevealPolicy] puts it.
///
/// The focus engine reveals every stop it moves focus to by these rules, and
/// is the only code that brings focus into view. A widget that needs to scroll
/// something into view by a policy of its own calls [reveal].
abstract final class ScrollReveal {
  /// Scrolls the nearest [Scrollable] around [target] so that [target] sits
  /// where [policy] puts it, along the scrollable's axis.
  ///
  /// Every place is measured by the viewport's own maths, from the offset at
  /// which the target's leading edge meets the viewport's, after any pinned
  /// header before it. The leading edge is the one a scroll starts from, in
  /// the scrollable's own axis direction, so a right-to-left row, which
  /// scrolls from the right, needs nothing more.
  /// - [RevealPolicy.focusLine] puts the leading edge `fraction` of the
  ///   viewport's length in from the viewport's leading edge.
  /// - [RevealPolicy.browseKeyline] puts it `dp` in.
  /// - [RevealPolicy.centre] centres the target.
  /// - [RevealPolicy.centreIfClipped] leaves it while all of it is in view,
  ///   and else centres it. A target longer than the viewport is never all in
  ///   view, so it is centred. For these two, a vertical scrollable's view is
  ///   the part of its viewport that no [RevealInsets] says is covered.
  /// - [RevealPolicy.pageStart] scrolls back to offset 0.
  /// - [RevealPolicy.nearPageStart] leaves it while all of it is `inset` in
  ///   from both ends of the viewport, and else goes to the least offset at
  ///   which it is, or, where it is too long for that, puts its leading edge
  ///   `inset` in. With `stays` false it always goes there, and so it does
  ///   while the scrollable still moves, so a glide on its way elsewhere ends.
  ///
  /// The offset is clamped to the scrollable's extents. When [animate], the
  /// scroll glides over [duration] along [curve]; else, or when [duration] is
  /// zero, it jumps. When the offset is the one the scrollable is at, nothing
  /// happens, but a glide under way ends. A target in a pinned header,
  /// whichever way the header grows, is in view wherever the scroll is, so the
  /// policies that place the target leave it where it is;
  /// [RevealPolicy.pageStart] places nothing, and scrolls back to the start
  /// for it too.
  ///
  /// Nothing happens when [target] is in no scrollable or is not laid out.
  static void reveal(
    BuildContext target,
    RevealPolicy policy, {
    required bool animate,
    Duration duration = kFocusRevealDuration,
    Curve curve = kFocusRevealCurve,
  }) {
    final scrollable = Scrollable.maybeOf(target);
    final object = target.findRenderObject();
    if (scrollable == null || object == null || !object.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (viewport == null) return;
    _revealIn(
      scrollable.position,
      viewport,
      object,
      policy,
      covered: _coveredEnds(scrollable, viewport),
      animate: animate,
      duration: duration,
      curve: curve,
    );
  }
}

/// Values that differ by less than this are the same offset or length, in dp,
/// as the traversal's own geometry has it (1D Ruling 17).
const double _epsilon = 1e-6;

/// Scrolls [position], the offset of [viewport], so that [target], which is
/// inside the viewport, sits where [policy] puts it; see [ScrollReveal.reveal].
/// Says whether it scrolled.
///
/// [ScrollReveal.reveal] and the engine's own reveal, [revealStop], both go
/// through it.
bool _revealIn(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target,
  RevealPolicy policy, {
  required _Covered covered,
  required bool animate,
  required Duration duration,
  required Curve curve,
}) {
  if (!_laidOut(position) || (target is RenderBox && !target.hasSize)) {
    return false;
  }
  final wanted = _offsetFor(position, viewport, target, policy, covered);
  if (wanted == null) return false;
  final to = clampDouble(
    wanted,
    position.minScrollExtent,
    position.maxScrollExtent,
  );
  if (to == position.pixels) {
    // Where the policy leaves the scrollable, it stays: a glide that the move
    // before this one began, and that has drawn no frame yet, goes no further.
    if (_moving(position)) position.jumpTo(to);
    return false;
  }
  if (animate && duration > Duration.zero) {
    PageGlide.start(position, to, duration: duration, curve: curve);
  } else {
    position.jumpTo(to);
  }
  return true;
}

/// Whether [position] is on its way somewhere: a glide, or a drag or a fling.
bool _moving(ScrollPosition position) => position.isScrollingNotifier.value;

/// Whether [position] has been laid out: it knows its offset, its extents and
/// the length of its viewport. A scrollable in a route hidden behind an opaque
/// one may never have been.
bool _laidOut(ScrollPosition position) =>
    position.hasPixels &&
    position.hasContentDimensions &&
    position.hasViewportDimension;

/// How much of each end of a viewport is covered, in dp: before the part that
/// shows, from the leading edge, and after it, up to the trailing one.
typedef _Covered = ({double before, double after});

/// How much of [viewport], which [scrollable] scrolls, lies under what the
/// nearest [RevealInsets] says is drawn over the page.
///
/// It is none for a horizontal scrollable, and for a viewport that has no part
/// clear, such as a list that has yet to scroll up from under the pill: that
/// one is revealed by its own edges, and the scrollable round it brings it up.
/// A pinned header's room isn't in it: the reveal takes that off besides, by the
/// header sliver's own `maxScrollObstructionExtent`.
_Covered _coveredEnds(
  ScrollableState scrollable,
  RenderAbstractViewport viewport,
) {
  const none = (before: 0.0, after: 0.0);
  final direction = scrollable.axisDirection;
  if (axisDirectionToAxis(direction) == Axis.horizontal) return none;
  final element = scrollable.context
      .getElementForInheritedWidgetOfExactType<RevealInsets>();
  if (element == null) return none;
  final insets = element.widget as RevealInsets;
  final Object view = viewport;
  final box = element.findRenderObject();
  if (view is! RenderBox || !view.hasSize) return none;
  if (box is! RenderBox || !box.hasSize) return none;
  final start = view.localToGlobal(Offset.zero, ancestor: box).dy;
  final end = start + view.size.height;
  final top = math.max(0.0, insets.top - start);
  final bottom = math.max(0.0, end - (box.size.height - insets.bottom));
  if (top + bottom >= view.size.height) return none;
  return direction == AxisDirection.down
      ? (before: top, after: bottom)
      : (before: bottom, after: top);
}

/// The offset [policy] asks of [position] for [target], before it is clamped;
/// null when the target stays where it is: it is all in view, or all between
/// the insets, and the policy moves only what is not, or it is in a pinned
/// header and the policy places the target. A page start places nothing: it
/// goes back to the start wherever the target is. The policies that centre do
/// it between the [covered] ends.
double? _offsetFor(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target,
  RevealPolicy policy,
  _Covered covered,
) => switch (policy) {
  PageStartReveal() => 0,
  NearPageStartReveal(:final inset, :final stays) => _nearStart(
    position,
    viewport,
    target,
    inset,
    stays: stays,
  ),
  FocusLineReveal(:final fraction) => _placed(
    position,
    viewport,
    target,
    line: fraction * position.viewportDimension,
  ),
  BrowseKeylineReveal(:final dp) => _placed(
    position,
    viewport,
    target,
    line: dp,
  ),
  CentreReveal() => _centred(position, viewport, target, covered),
  CentreIfClippedReveal() => _centred(
    position,
    viewport,
    target,
    covered,
    onlyIfClipped: true,
  ),
};

/// The offset that puts [target]'s leading edge [line] in from [viewport]'s
/// leading edge; null when the target is in a pinned header ([_edgesOf]).
double? _placed(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target, {
  required double line,
}) {
  final lead = _edgesOf(position, viewport, target)?.lead;
  return lead == null ? null : lead - line;
}

/// The offset that centres [target] between the [covered] ends of [viewport];
/// with [onlyIfClipped], null while all of the target is between them.
///
/// Null too when the target is in a pinned header ([_edgesOf]).
double? _centred(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target,
  _Covered covered, {
  bool onlyIfClipped = false,
}) {
  final edges = _edgesOf(position, viewport, target);
  if (edges == null) return null;
  // All of it is in view from the offset that puts its trailing edge on the
  // free part's to the one that puts its leading edge on the free part's. A
  // target longer than that part has no such offset.
  final first = edges.trail + covered.after;
  final last = edges.lead - covered.before;
  final pixels = position.pixels;
  if (onlyIfClipped &&
      pixels >= first - _epsilon &&
      pixels <= last + _epsilon) {
    return null;
  }
  // The offset is linear in the alignment, so the centre, at 0.5, is the
  // midpoint of the two.
  return (first + last) / 2;
}

/// The least offset at which all of [target] is [inset] in from both ends of
/// [viewport]; the one that puts its leading edge [inset] in, where it is too
/// long for the room between; null, when it [stays], while all of it is there
/// already and [position] is at rest, and for a target in a pinned header, as
/// [_placed] has it.
///
/// A position on its way somewhere is sent to the target's own place even
/// while the target is all there: the scroll would carry it out again. That
/// is a Down and an Up faster than the page's glide.
double? _nearStart(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target,
  double inset, {
  required bool stays,
}) {
  final edges = _edgesOf(position, viewport, target);
  if (edges == null) return null;
  final first = edges.trail + inset, last = edges.lead - inset;
  final pixels = position.pixels;
  if (stays &&
      !_moving(position) &&
      pixels >= first - _epsilon &&
      pixels <= last + _epsilon) {
    return null;
  }
  return math.min(first, last);
}

/// The offsets at which [target]'s leading edge meets [viewport]'s, after any
/// pinned header before it, and at which its trailing edge meets the
/// viewport's.
///
/// Null when the target is in a pinned header ([_inPinnedHeader]): it is in
/// view wherever the scroll is, whichever way the header grows. And null when a
/// list no longer knows where it lies ([_hasPlace]).
({double lead, double trail})? _edgesOf(
  ScrollPosition position,
  RenderAbstractViewport viewport,
  RenderObject target,
) {
  if (_inPinnedHeader(viewport, target) || !_hasPlace(viewport, target)) {
    return null;
  }
  final axis = position.axis;
  final lead = viewport.getOffsetToReveal(target, 0, axis: axis).offset;
  final trail = viewport.getOffsetToReveal(target, 1, axis: axis).offset;
  // Flutter before 3.50 gave a target in a pinned header an infinite offset at
  // one edge, which the check above has already answered; an offset that is
  // not finite is never scrolled to.
  if (!lead.isFinite || !trail.isFinite) return null;
  return (lead: lead, trail: trail);
}

/// Whether [target] is in a pinned header of [viewport]: in a sliver of the
/// viewport's own that stops the content scrolling under it, as a pinned
/// `SliverAppBar` does (`SliverGeometry.maxScrollObstructionExtent`). It is
/// the sliver that Flutter's own reveal asks
/// (`RenderViewportBase.getOffsetToReveal`).
///
/// It is asked of the tree, not read from the reveal's offsets. Until Flutter
/// 3.50 those were infinite at one edge for such a target; since #191329 they
/// are the least scroll that keeps the header pinned, which a policy would
/// place the target from, and the page would scroll for a stop that is in
/// view.
///
/// The viewport's sliver is asked whole. A `SliverMainAxisGroup` that holds a
/// pinned header among other slivers counts as pinned as a whole, so a stop in
/// its scrolling part is left where it is too. Flutter's own `isPinned` reads
/// it the same way, and so did 3.47.9's infinities. No such group is in the
/// app or the kit today, and a page puts no stop in one.
bool _inPinnedHeader(RenderAbstractViewport viewport, RenderObject target) {
  var sliver = target;
  for (var at = target.parent; at != null; at = at.parent) {
    if (identical(at, viewport)) {
      return sliver is RenderSliver &&
          (sliver.geometry?.maxScrollObstructionExtent ?? 0) > 0;
    }
    sliver = at;
  }
  return false;
}

/// Whether each list between [target] and [viewport] knows where it lies.
///
/// A row that a list keeps alive after a mouse wheel took it out of view has no
/// place there once rows came or went before it, until it is laid out again,
/// and Flutter throws when asked for it. Such a row is left where it is: focus
/// moves on in it, and the page stays.
bool _hasPlace(RenderAbstractViewport viewport, RenderObject target) {
  for (
    RenderObject? at = target;
    at != null && !identical(at, viewport);
    at = at.parent
  ) {
    final list = at.parent;
    if (list is RenderSliverMultiBoxAdaptor &&
        list.childScrollOffset(at) == null) {
      return false;
    }
  }
  return true;
}

/// Brings [stop], which focus has just moved to, into view: the focus engine's
/// reveal, one for each move it makes.
///
/// It scrolls each [Scrollable] between the stop and its route's own focus
/// scope, the innermost first, once at most. In each one it reveals the band:
/// the outermost box between that scrollable's viewport and the stop that is
/// no longer than what shows of the viewport, such as the card of a row or the
/// row of a page. The stop itself is the band when even it is longer.
///
/// The policy for a band is, in this order:
/// - the one a `BandReveal` declares, the nearest between the stop and the
///   outermost group between the scrollable and the stop, when the
///   scrollable is the one nearest above the group that holds it: a TV
///   grid's first row declares a page start. One above that group counts
///   for nothing, and so does one in a scrollable with no group between it
///   and the stop;
/// - else the `bandReveal` of that outermost group, when the scrollable is
///   the one nearest above that group;
/// - else the `reveal` of the nearest group around the scrollable;
/// - else [RevealPolicy.centreIfClipped].
///
/// Off a TV the page may run under a navigation pill. The two policies that
/// centre keep a band clear of it, by the nearest [RevealInsets].
///
/// So a band policy acts only in the scrollable nearest above its own group:
/// a pager round a tab's page places the page by its own group's `reveal`,
/// else centres it when clipped, whatever the groups in the page say (Ruling
/// 3C-51). A scroll view of two axes is two scrollables round one viewport,
/// so a band policy acts along the nearer axis alone; along the other the
/// band is still revealed, by the `reveal` of the group round that
/// scrollable, else centred if clipped.
///
/// Off a TV ([FocusRegistry.television]) a focus line centres instead, and a
/// browse keyline, a page start or a place near it centres only what is
/// clipped.
///
/// While a screen reader is on, a TV centres the stop itself, whatever the
/// policies say. The reader goes to nothing that is out of sight, and Flutter
/// has no answer to its wish to scroll up or down (heard from TalkBack on
/// Android 16, plan 7C). So where a row lay right under the screen, Down led
/// nowhere. With the stop in the middle, what comes before and after it shows.
///
/// Not for an arrow that the app sees: a reader keeps those for itself, and
/// Android says the same of any other service that looks at the screen, as one
/// that gives a remote's keys other work.
///
/// The reveals jump when the focus change is a request to enter a stop, or a
/// press that is part of a run ([FocusRegistry.revealJumps]), or while Reduce
/// Motion is on ([reduceMotionOf]), and else glide over
/// [FocusRegistry.revealDuration] along [kFocusRevealCurve]. Each reveal that
/// scrolls is counted for the press or the request.
///
/// Internal to nightfall's focus code: the engine's traversal policy calls it
/// when it focuses a stop, or a node inside one.
void revealStop(FocusRegistry registry, StopEntry stop) {
  final context = stop.node.context;
  if (context == null || !context.mounted) return;
  final object = context.findRenderObject();
  if (object == null || !object.attached) return;
  var scrollable = Scrollable.maybeOf(context);
  if (scrollable == null) return;
  final glide =
      !registry.revealJumps &&
      registry.revealDuration > Duration.zero &&
      !reduceMotionOf(context);
  final isRead =
      registry.television &&
      registry.pressDepth == 0 &&
      (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
  // The scrollables at or above the route's own scope are outside the route.
  final routeDepth = _depthOf(stop.root.scope?.context);
  // Each scrollable scrolls the last viewport passed on the way up from the
  // stop to the scrollable's own render object. Two scrollables share one
  // viewport when they scroll its two axes.
  RenderObject? at = object;
  RenderAbstractViewport? viewport;
  while (scrollable != null) {
    final scrollableContext = scrollable.context;
    if (_depthOf(scrollableContext) <= routeDepth) return;
    final top = scrollableContext.findRenderObject();
    for (; at != null; at = at.parent) {
      if (at is RenderAbstractViewport) viewport = at;
      if (identical(at, top)) break;
    }
    if (at == null) return;
    final position = scrollable.position;
    if (viewport != null && _laidOut(position)) {
      final covered = _coveredEnds(scrollable, viewport);
      if (_revealIn(
        position,
        viewport,
        isRead ? object : _bandOf(object, viewport, position, covered),
        isRead
            ? const RevealPolicy.centre()
            : _policyFor(registry, stop, context, scrollableContext),
        covered: covered,
        animate: glide,
        duration: registry.revealDuration,
        curve: kFocusRevealCurve,
      )) {
        registry.countReveal(jumped: !glide);
      }
    }
    scrollable = Scrollable.maybeOf(scrollableContext);
  }
}

/// How deep [context] is in the widget tree, or 0 for none.
int _depthOf(BuildContext? context) => context is Element ? context.depth : 0;

/// The band of [stop] in [viewport], which [position] scrolls: the outermost
/// box on the way up from the stop's render object to the viewport that is no
/// longer than what shows of the viewport along its axis, between the
/// [covered] ends, else the stop's render object.
///
/// In a list, that is the child the list laid out, a card of a row or a band
/// of a page, unless the child is longer than the view: then it is the
/// outermost box inside it that fits, so a long section reveals the row that
/// holds the stop. A scroll view of one child, whose child is all of the
/// scrolled content, reveals the outermost box inside it that fits the same
/// way.
RenderObject _bandOf(
  RenderObject stop,
  RenderAbstractViewport viewport,
  ScrollPosition position,
  _Covered covered,
) {
  final room =
      position.viewportDimension - covered.before - covered.after + _epsilon;
  final vertical = position.axis == Axis.vertical;
  var band = stop;
  for (
    RenderObject? at = stop;
    at != null && !identical(at, viewport);
    at = at.parent
  ) {
    if (at is RenderBox &&
        at.hasSize &&
        (vertical ? at.size.height : at.size.width) <= room) {
      band = at;
    }
  }
  return band;
}

/// [band]'s own `bandReveal`, for the scrollable at [scrollableContext] when
/// that is the one nearest above [band]; else null (Ruling 3C-51).
RevealPolicy? _ownBandReveal(GroupEntry band, BuildContext scrollableContext) {
  final policy = band.bandReveal;
  final context = band.context;
  if (policy == null || context == null || !context.mounted) return null;
  return isNearestScrollable(scrollableContext, context) ? policy : null;
}

/// The policy that places [stop]'s band, [stopContext] being the stop's own
/// context, in the scrollable at [scrollableContext]; see [revealStop].
RevealPolicy _policyFor(
  FocusRegistry registry,
  StopEntry stop,
  BuildContext stopContext,
  BuildContext scrollableContext,
) {
  final around = enclosingFocusGroup(scrollableContext);
  // The groups from the stop up to the one around the scrollable are between
  // the two. A group registered with another engine ends the chain.
  GroupEntry? band;
  for (
    var group = stop.group;
    group != null && !identical(group, around);
    group = group.group
  ) {
    band = group;
  }
  // A `BandReveal` counts only inside the outermost group between the two,
  // and each band policy only in the scrollable nearest above its own group.
  final policy =
      (band == null
          ? null
          : declaredBandReveal(stopContext, band, scrollableContext)) ??
      (band == null ? null : _ownBandReveal(band, scrollableContext)) ??
      around?.reveal ??
      const RevealPolicy.centreIfClipped();
  if (registry.television) return policy;
  return switch (policy) {
    FocusLineReveal() => const RevealPolicy.centre(),
    BrowseKeylineReveal() ||
    PageStartReveal() ||
    NearPageStartReveal() => const RevealPolicy.centreIfClipped(),
    CentreIfClippedReveal() || CentreReveal() => policy,
  };
}
