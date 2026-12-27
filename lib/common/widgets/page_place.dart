/// Keeps a page where a person left it while its rows come and go (plan 3H,
/// Rulings 3H-13, 3H-43 and 3H-45; plan 3S, decision 17; plan 3I, decision 24):
/// Home's, whose synced row comes and goes above its provider rows, and whose
/// rows take the shape of their pictures, and Explore's, where a row that comes
/// back empty goes. Where a person's choice changes all the rows, another provider
/// or a filter, the page starts at its top ([PagePlace.toTop]).
library;

import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, PageGlide, afterFrameFocus;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/rows_kept.dart';

/// Moves a page's offset in the very frame in which a row above what a person
/// looks at comes, goes or changes its height, so that what they look at stays
/// where it is on screen.
///
/// The screen builds with its new rows, and says once in that build how they
/// stood and how they stand now ([keepRows]). The offset is corrected before
/// that frame's layout, as a layout's own correction is
/// (`ScrollPosition.correctBy`), so no frame shows the rows in a wrong place.
/// While focus shows in a row it asks for the focused stop again as well
/// ([refocus]), which ends a glide under way to the old place, and puts the row
/// where its reveal wants it now.
mixin PagePlace<T extends StatefulWidget> on State<T> {
  /// The key of a band that the page always builds, its header: its scrollable is
  /// found from there.
  GlobalKey get pageHeader;

  /// The page's route, and the key that the focus memory knows it by, as the note
  /// round the page heard them (`RouteNote`): null before the page's first build.
  ModalRoute<Object?>? get pageRoute;
  Object? get pageRouteKey;

  /// The page's scrollable, once its position has its offset and its dimensions;
  /// else null.
  ScrollableState? pageScrollable() {
    final scrollable = pageHeader.currentContext
        ?.findAncestorStateOfType<ScrollableState>();
    final position = scrollable?.position;
    if (position == null ||
        !position.hasPixels ||
        !position.hasContentDimensions ||
        !position.hasViewportDimension) {
      return null;
    }
    return scrollable;
  }

  /// Keeps what a person looks at where it is on screen, in the frame being
  /// built, as the page's rows go from [before] to [after] and what lies above
  /// them from [aboveBefore] long to [above], and says whether that takes a
  /// move ([keptMoveOf]). What they look at is the row [kept], as the one with
  /// focus; with none it is the first row in view, under what covers the page's
  /// top for [covered].
  ///
  /// The page never goes past its own ends, which rows that went brought
  /// nearer. Its lower end is reckoned from where it was, which falls short on a
  /// page that all fitted: it had room left that its scroll doesn't tell of. Who
  /// knows the page's length gives [end], the furthest that it can be scrolled.
  bool keepRows({
    required List<PlacedRow> before,
    required List<PlacedRow> after,
    required double aboveBefore,
    required double above,
    double covered = 0,
    String? kept,
    double? end,
  }) {
    final scrollable = pageScrollable();
    if (scrollable == null) return false;
    final position = scrollable.position;
    final pixels = position.pixels;
    final moved = keptMoveOf(
      before: before,
      after: after,
      aboveBefore: aboveBefore,
      above: above,
      line: pixels + covered,
      kept: kept,
    );
    double lengthOf(List<PlacedRow> rows) =>
        rows.fold(0, (length, row) => length + row.height);
    final grown = above + lengthOf(after) - aboveBefore - lengthOf(before);
    final start = position.minScrollExtent;
    final last = math.max(start, end ?? position.maxScrollExtent + grown);
    var to = pixels + moved;
    if (moved < 0) to = math.max(to, start);
    movePage(scrollable, math.min(to, last) - pixels, at: aboveBefore);
    return moved != 0;
  }

  /// Takes the page to its top at once: called as the person's own choice puts
  /// other rows in place of all it shows, before the frame that shows them.
  void toTop() {
    final position = pageScrollable()?.position;
    if (position == null || position.pixels == position.minScrollExtent) return;
    position.jumpTo(position.minScrollExtent);
  }

  /// Whether any of the row [id] of [rows], which start [above] down the page,
  /// is in view as the page stands, under what covers its top for [covered]: a
  /// row with focus that a wheel has scrolled away from isn't what a person
  /// looks at.
  bool rowShows(
    List<PlacedRow> rows,
    String id, {
    required double above,
    double covered = 0,
  }) {
    final position = pageScrollable()?.position;
    return position != null &&
        rowInView(
          rows,
          id,
          above: above,
          line: position.pixels + covered,
          foot: position.pixels + position.viewportDimension,
        );
  }

  /// Moves [scrollable]'s offset by [by] in the frame being built, before its
  /// layout, as something [at] down the page comes or goes, and tells the page's
  /// scroll listeners the new place once the frame is done ([reportMove]). A glide
  /// under way goes on from there ([PageGlide.corrected]).
  void movePage(ScrollableState scrollable, double by, {double at = 0}) {
    if (by == 0) return;
    reportMove(scrollable, scrollable.position.pixels);
    PageGlide.corrected(scrollable.position, by, at: at);
    scrollable.position.correctBy(by);
  }

  /// Whether the frame in progress has a [reportMove] to come.
  bool _reporting = false;

  /// Once the frame is done, tells the page's scroll listeners of the place a
  /// correction in that frame put its offset at, from [before]; a correction
  /// itself tells none. They hear it as a scroll that starts, stands at the new
  /// place and ends (`ScrollPosition.didStartScroll`,
  /// `didUpdateScrollPositionBy` and `didEndScroll`; plan 3H, Ruling 3H-45,
  /// A4), and that moved by nothing: what a person looks at stayed where it was
  /// on screen, so for the shell's chrome it is no scroll, up or down. It goes
  /// by the place alone, so a phone's pill comes back when a correction took the
  /// page to its top. The scroll's end writes the page's offset to its page
  /// storage, so a tab return brings the page back where the move left it.
  /// A page already scrolling hears the place as a step of that scroll, whose
  /// own end writes the storage. A frame that left the page where it was
  /// tells nothing. Of two asked for in one frame the first tells of both.
  void reportMove(ScrollableState scrollable, double before) {
    if (_reporting) return;
    _reporting = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _reporting = false;
      if (!scrollable.mounted) return;
      final position = scrollable.position;
      if (!position.hasPixels || position.pixels == before) return;
      if (position.isScrollingNotifier.value) {
        // Not by the position, which tells it as a step of the finger's: a finger
        // that rests on the page and hasn't moved yet has made none.
        final heard = position.context.notificationContext;
        if (heard == null) return;
        ScrollUpdateNotification(
          metrics: position.copyWith(),
          context: heard,
          scrollDelta: 0,
        ).dispatch(heard);
        return;
      }
      position
        ..didStartScroll()
        ..didUpdateScrollPositionBy(0)
        ..didEndScroll();
    }, debugLabel: 'PagePlace.reportMove');
  }

  /// The stop of the page's route that has focus, or null when focus is on no
  /// stop of it: on the shell's rail, say, or on none.
  ///
  /// It asks the focus tree alone, whether the node that has focus lies in
  /// the page's route's scope, and never the widgets round that node: as a tab
  /// changes, the node may still be the old tab's, whose widgets are going
  /// in the same frame.
  String? focusedHere() {
    final node = FocusManager.instance.primaryFocus;
    final scope = Focus.maybeOf(
      context,
      scopeOk: true,
      createDependency: false,
    )?.nearestScope;
    if (node == null || scope == null || !node.ancestors.contains(scope)) {
      return null;
    }
    return stopIdOf(node);
  }

  /// Focuses [stop], which has focus, again once the frame has laid the rows
  /// out, which reveals it by its band's rule, so the card never sits out of
  /// view ([afterFrameFocus]). Nothing moves once focus has left that stop, nor
  /// while the page's route isn't shown.
  void refocus(String stop) {
    final engine = FocusEngine.of(context);
    afterFrameFocus(() {
      final routeKey = pageRouteKey;
      if (!mounted ||
          routeKey == null ||
          !engine.isShown(pageRoute) ||
          focusedHere() != stop) {
        return;
      }
      engine.focusStop(routeKey, stop);
    });
  }
}
