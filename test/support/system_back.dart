import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// How a person goes back on Android, as the app is told of it.
///
/// The two go different ways through Flutter, so what is right for one says
/// nothing of the other: a button asks the router, and a gesture is offered to
/// each page first (`AppPage`).
enum SystemBack {
  /// The button, a remote's, and every way of an Android before 14.
  button,

  /// The swipe from the edge, of which Android 14 and later tell from its start.
  gesture;

  /// Goes back once, and lets everything settle. With a gesture [halfway] is
  /// called while the finger is still down, in the middle of the screen.
  Future<void> go(WidgetTester tester, {VoidCallback? halfway}) async {
    switch (this) {
      case button:
        await tester.binding.handlePopRoute();
      case gesture:
        await swipe(tester);
        halfway?.call();
        await letGo(tester);
    }
    await tester.pumpAndSettle();
  }

  /// Pulls the finger in from the edge to the middle of the screen, and holds it.
  static Future<void> swipe(WidgetTester tester) async {
    await _tell(tester, 'startBackGesture', 0);
    await tester.pump();
    await _tell(tester, 'updateBackGestureProgress', .5);
    await tester.pump();
  }

  /// Lets go, which goes back, or doesn't when [cancels].
  static Future<void> letGo(WidgetTester tester, {bool cancels = false}) =>
      _tell(tester, cancels ? 'cancelBackGesture' : 'commitBackGesture', null);

  static Future<void> _tell(
    WidgetTester tester,
    String method,
    double? progress,
  ) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.backGesture.name,
    SystemChannels.backGesture.codec.encodeMethodCall(
      MethodCall(
        method,
        progress == null
            ? null
            : {
                'touchOffset': [5.0, 300.0],
                'progress': progress,
                'swipeEdge': 0,
              },
      ),
    ),
    (_) {},
  );
}
