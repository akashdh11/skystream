import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where Android's fingers come down at another place than the last one lifted,
/// Flutter tells their way there first, as if they had hovered. No test's own
/// tap does that.
Future<void> fingerMovesOverTo(WidgetTester tester, Offset at) =>
    tester.sendEventToBinding(
      PointerHoverEvent(
        kind: PointerDeviceKind.touch,
        position: at,
        synthesized: true,
      ),
    );
