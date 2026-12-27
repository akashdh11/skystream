import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialPage, MaterialRouteTransitionMixin;

/// The page of every route but the player's: a Material page, with the theme's
/// transitions, that a back gesture takes away only while nothing of the app lies
/// over it.
///
/// **Why it isn't a plain Material page.** Android 14 and later tell the app of a
/// back gesture as it begins, and Flutter offers it to each page that can follow
/// the finger. Such a page asks only whether it is the last one of its own
/// navigator. A page in a tab still is that while a dialog, a title or the player
/// lies over the shell, on the root navigator: the gesture closed the page and
/// left the dialog (the owner's word of 27 December 2026).
///
/// **The rule.** A page takes the gesture while it is on top, and so is the page
/// that its navigator stands in, up to the root. A gesture that no page takes goes
/// the way of the Back button once the finger lets go: the router closes what is on
/// top, and what is under it holds still meanwhile.
///
/// All pages have it from here, so no overlay has to think of it. Other pages with
/// a transition of their own for the gesture are banned (`raw-page` in
/// `test/architecture/support/banned_api_rules.dart`).
class AppPage extends MaterialPage<void> {
  const AppPage({
    required super.child,
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
  });

  @override
  Route<void> createRoute(BuildContext context) => _AppPageRoute(page: this);
}

/// As Flutter's own route of a [MaterialPage], but for what [AppPage] says.
class _AppPageRoute extends PageRoute<void>
    with MaterialRouteTransitionMixin<void> {
  _AppPageRoute({required AppPage page})
    : super(settings: page, allowSnapshotting: page.allowSnapshotting);

  AppPage get _page => settings as AppPage;

  @override
  Widget buildContent(BuildContext context) =>
      _OnPage(route: this, child: _page.child);

  @override
  bool get maintainState => _page.maintainState;

  @override
  bool get fullscreenDialog => _page.fullscreenDialog;

  @override
  bool get includeRouteSemantics => _page.includeRouteSemantics;

  @override
  String get debugLabel => '${super.debugLabel}(${_page.name})';

  /// Whether nothing lies over this page: neither in its navigator, nor over the
  /// page which that one stands in.
  bool get _isOnTop => isCurrent && (_OnPage.around(navigator!) ?? true);

  @override
  bool get popGestureEnabled => super.popGestureEnabled && _isOnTop;

  /// Whether a finger pulls this page now.
  bool _isPulled = false;

  @override
  void handleStartBackGesture({double progress = 0}) {
    _isPulled = true;
    super.handleStartBackGesture(progress: progress);
  }

  /// The page stands still from the moment something comes over it.
  @override
  void handleUpdateBackGestureProgress({required double progress}) {
    if (_isOnTop) super.handleUpdateBackGestureProgress(progress: progress);
  }

  /// What has come over the page since the finger went down keeps it there.
  ///
  /// A key's Back can come here too, though no finger went down: Android doesn't
  /// always tell of its start, and Flutter then still asks the page that took the
  /// last gesture. It goes the way of every other key.
  @override
  void handleCommitBackGesture() {
    if (!_isPulled) {
      final back = Router.of(navigator!.context).backButtonDispatcher;
      if (back is RootBackButtonDispatcher) unawaited(back.didPopRoute());
    } else if (_isOnTop) {
      _isPulled = false;
      super.handleCommitBackGesture();
    } else {
      handleCancelBackGesture();
    }
  }

  /// The page goes back to its place, also under what has come over it in its own
  /// navigator: Flutter would leave it where the finger let go.
  @override
  void handleCancelBackGesture() {
    if (!_isPulled) return;
    _isPulled = false;
    if (isActive && !isCurrent) controller!.forward();
    super.handleCancelBackGesture();
  }
}

/// Tells the navigator of a shell's tab which page it stands in.
class _OnPage extends InheritedWidget {
  const _OnPage({required this.route, required super.child});

  final _AppPageRoute route;

  /// Whether nothing lies over the page that [navigator] stands in, or null for
  /// the root's, which stands in none. It is asked as a gesture begins and ends,
  /// and nothing is built again for it.
  static bool? around(NavigatorState navigator) => navigator.context
      .getInheritedWidgetOfExactType<_OnPage>()
      ?.route
      ._isOnTop;

  @override
  bool updateShouldNotify(_OnPage oldWidget) => route != oldWidget.route;
}
