import 'package:flutter/widgets.dart';

/// Whether a page is on top of the root navigator, and no dialog, sheet or
/// panel: those are pushed without one. What the app says by itself waits for a
/// page, so it never covers what somebody is in the middle of.
bool isRootPageOnTop(BuildContext context) =>
    topRouteOf(Navigator.of(context, rootNavigator: true))?.settings
        is Page<Object?>;

/// The route on top of [navigator], a page or whatever lies over it, or null
/// when it has none. It pops nothing.
Route<Object?>? topRouteOf(NavigatorState navigator) {
  Route<Object?>? top;
  navigator.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}
