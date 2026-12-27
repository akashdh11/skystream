import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

/// The secondary animation of the route of the tab's root page, and the
/// gesture flag of the navigator that holds it: what the shell's chrome fades
/// with as a page is pushed over the root and popped (Rulings 3B-16 and
/// 3B-52).
///
/// A route's secondary animation is the animation of the route pushed over it,
/// while there is one: it runs from 0 to 1 as a page comes in over the root,
/// back to 0 as the page goes, and a back gesture drives it, iOS's swipe and
/// Android's predictive back alike, since the gesture drives the upper route's
/// own animation. So the chrome follows the push itself, gesture included, with
/// no navigator observer. At rest at the root it is dismissed, and at rest on a
/// pushed page completed.
///
/// The navigator's flag, `NavigatorState.userGestureInProgressNotifier`, says
/// when a back gesture drives that animation: from an iOS swipe's start, or
/// Android's predictive back's, to the end of the motion after it, the settle
/// back or the pop. The page transitions draw the page differently then, and
/// the kit's own builder listens to the same flag (Ruling 3B-52).
///
/// The root page's `TabPage(root: true)` hands its route's animation to the
/// cover ([attach]) as it is built, and takes it back ([detach]) when it goes.
/// The shell owns one cover for its life and puts it round its tabs
/// ([TabRootCoverScope]), so the root of the tab on show holds it: a tab switch
/// builds the new tab's root, which takes it over, before the old tab's root
/// goes, which then finds it held by another and leaves it.
///
/// ## When it notifies
///
/// Only when the holder, the animation or the flag really changes (Ruling
/// 3B-33, M4): the page attaches again each time its route changes its status,
/// as a page is pushed over it and popped, and those say nothing. A [detach]
/// clears without notifying: it runs as the page is disposed, when the tree is
/// locked and no listener may build. The next [attach], or the shell's own
/// rebuild, brings a listener up to date.
///
/// [detach] calls nothing of the [ChangeNotifier], so a page that goes after
/// the shell disposed the cover does no harm.
final class TabRootCover extends ChangeNotifier {
  /// The page that holds the cover, or null when none does.
  Object? _holder;

  /// The animation [_holder] handed over, or null with it.
  Animation<double>? _animation;

  /// The flag [_holder] handed over, or null with it.
  ValueListenable<bool>? _gestures;

  /// The secondary animation of the tab's root route, or null when no root
  /// page holds the cover.
  Animation<double>? get animation => _animation;

  /// Whether a back gesture drives the routes of the navigator that holds the
  /// tab's root route: that navigator's `userGestureInProgressNotifier`, or
  /// null when no root page holds the cover.
  ValueListenable<bool>? get gestures => _gestures;

  /// Hands the cover [animation], the secondary animation of [holder]'s route,
  /// and [gestures], the gesture flag of the navigator that holds the route,
  /// in place of what it held. It notifies when the holder, the animation or
  /// the flag is another than before, and is silent when all three are the
  /// same.
  void attach(
    Object holder,
    Animation<double> animation, {
    required ValueListenable<bool> gestures,
  }) {
    if (identical(holder, _holder) &&
        identical(animation, _animation) &&
        identical(gestures, _gestures)) {
      return;
    }
    _holder = holder;
    _animation = animation;
    _gestures = gestures;
    notifyListeners();
  }

  /// Takes back what [holder] handed over, if it still holds the cover: a page
  /// that a later root took the cover from leaves it as it is. It never
  /// notifies.
  void detach(Object holder) {
    if (!identical(holder, _holder)) return;
    _holder = null;
    _animation = null;
    _gestures = null;
  }
}

/// Puts a [TabRootCover] in the tree, for a root `TabPage` below to find with
/// [maybeOf].
///
/// The shell puts its one cover round its tabs.
class TabRootCoverScope extends InheritedWidget {
  const TabRootCoverScope({
    super.key,
    required this.cover,
    required super.child,
  });

  /// The cover of the tabs below.
  final TabRootCover cover;

  /// The cover above [context], or null when there is none: outside a shell.
  ///
  /// It makes [context] depend on nothing: the shell keeps one cover for as
  /// long as it is in the tree, and what is below it goes with it.
  static TabRootCover? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabRootCoverScope>()?.cover;

  @override
  bool updateShouldNotify(TabRootCoverScope oldWidget) =>
      !identical(cover, oldWidget.cover);
}
