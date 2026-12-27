import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show InputModalityScope, NfContext, PageGlide, reduceMotionOf;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/app/shell/page_on_top.dart';

/// Takes the page on show to its top, where [root] is the app's root navigator:
/// what a tap on iOS's status bar and a second press of the open tab do.
///
/// It finds the lists that show as it is asked, and moves their positions. So no
/// page hands it a controller, and no two pages can come to share one.
///
/// - **The page** is the one on top of [root], and where that holds a navigator
///   of its own, as the shell does for each tab, the one on top of that. Nothing
///   under a dialog, a sheet or another page is reached.
/// - **Its lists** are those that run down the page and lie in no other
///   scrollable. A page may have two side by side, as Settings in a wide window:
///   both go. One that is offstage stays, and so does one that takes no touch, as
///   the window of a CloudStream extension under a dialog of its own.
/// - **The way** is a glide, which a finger on the list ends. From further than
///   [_glides] it jumps that near first, or it would build all that lies between.
///   With less motion it jumps the whole way. A list at its top is left alone.
///
/// The jump spares a list whose rows tell their height, a fixed one or each its
/// own, and a grid. Flutter's list of rows that don't (`SliverList`) finds its
/// way up row by row, and builds each on it, jump or no jump.
void goToPageTop(NavigatorState root) => _listsOn(root).forEach(_goToTop);

/// How far a list glides, in heights of its view.
const double _glides = 1.5;

void _goToTop(ScrollableState list) {
  final position = list.position;
  final top = position.minScrollExtent;
  if (position.pixels <= top) return;
  final context = list.context;
  if (reduceMotionOf(context)) return position.jumpTo(top);
  final near = top + _glides * position.viewportDimension;
  if (position.pixels > near) position.jumpTo(near);
  final motion = context.nf.motion;
  PageGlide.start(
    position,
    top,
    duration: motion.enter,
    curve: motion.standardCurve,
  );
}

/// The lists on show in [navigator] that run down the page.
List<ScrollableState> _listsOn(NavigatorState navigator) {
  final lists = <ScrollableState>[];
  void visit(Element element) {
    if (element.widget
        case Offstage(offstage: true) || IgnorePointer(ignoring: true)) {
      return;
    }
    if (element case StatefulElement(:final state)) {
      if (state is ScrollableState) {
        if (state.axisDirection == AxisDirection.down) lists.add(state);
        return;
      }
      if (state is NavigatorState) return lists.addAll(_listsOn(state));
    }
    element.visitChildElements(visit);
  }

  if (topRouteOf(navigator) case final ModalRoute<Object?> page) {
    page.subtreeContext?.visitChildElements(visit);
  }
  return lists;
}

/// Hears the tap on iOS's status bar, which no other system sends, and takes the
/// page on show to its top ([goToPageTop]).
///
/// It is over the router, so it hears the tap whatever page is on show. While
/// the player is on top it does nothing, as the Back keys do.
class StatusBarPageTop extends ConsumerStatefulWidget {
  const StatusBarPageTop({super.key, required this.child});

  /// The app below: the router.
  final Widget child;

  @override
  ConsumerState<StatusBarPageTop> createState() => _StatusBarPageTopState();
}

class _StatusBarPageTopState extends ConsumerState<StatusBarPageTop>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void handleStatusBarTap() {
    if (ref.read(playerOnTopProvider).value) return;
    // There is none while start-up shows a screen of its own in its place.
    final root = ref
        .read(appRouterProvider)
        .routerDelegate
        .navigatorKey
        .currentState;
    if (root == null) return;
    // It is a touch, though none of the app's pointers. A stop far down, left in
    // focus by a keyboard, would otherwise be revealed again as the page drops it,
    // and hold the page there.
    InputModalityScope.hideFocus(root.context);
    goToPageTop(root);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
