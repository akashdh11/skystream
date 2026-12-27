import 'package:flutter/widgets.dart';

/// For the app's binding: keeps the app awake while its window is hidden behind
/// the player's.
///
/// On Linux Flutter calls an app `hidden` then. It draws no frame any more, and
/// whatever goes by the app's state believes that the viewer has left. Here the
/// viewer is watching, so it counts as `inactive`, which is what Windows says.
mixin BehindPlayer on WidgetsBinding {
  /// Whether the player's window is why the app's is hidden.
  bool Function() isBehindPlayer = () => false;

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    final isAwake = state == AppLifecycleState.hidden && isBehindPlayer();
    super.handleAppLifecycleStateChanged(
      isAwake ? AppLifecycleState.inactive : state,
    );
  }
}
