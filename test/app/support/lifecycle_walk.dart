import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;

/// Reports [states] to the app one after another, as the platform would.
///
/// `AppLifecycleListener` asserts each step, and only a platform message fills
/// in the steps between two states, so a walk lists every one of them:
/// `inactive`, `hidden` and `paused` to leave the foreground, and `hidden`,
/// `inactive` and `resumed` to come back. A widget test starts with no state at
/// all, and the first step may be any state.
///
/// A detached app comes back with `resumed` alone: `AppLifecycleListener` takes
/// `detached` to `resumed`, and asserts on `detached` to `paused`, which the
/// platform's own steps would allow.
void walk(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}
