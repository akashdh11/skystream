import 'package:flutter/widgets.dart' show GlobalKey, NavigatorState;

/// The key of the app's root `Navigator`: the one that holds the shell and the
/// routes over it, the player's among them.
///
/// The router is built on this key (`buildAppRouter`), and code outside
/// `lib/app/` reaches the root navigator through it: a bot-check sheet is shown
/// on the root navigator wherever the person is. The key lives in `lib/common/`
/// because that code may not import `lib/app/`.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
