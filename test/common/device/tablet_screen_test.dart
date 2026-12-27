import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/device/tablet_screen.dart';

void main() {
  /// Asks with a screen and a window of these sizes in dp.
  bool ask(
    WidgetTester tester, {
    required Size screen,
    required Size window,
    String? iosModel,
  }) {
    addTearDown(tester.view.reset);
    addTearDown(tester.view.display.reset);
    tester.view.display
      ..devicePixelRatio = 2
      ..size = screen * 2;
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = window * 2;
    return isTabletScreen(
      iosModel: iosModel,
      dispatcher: tester.platformDispatcher,
    );
  }

  const tablet = Size(1280, 800);
  const phone = Size(411, 891);

  testWidgets('a tablet is one in half of its screen too', (tester) async {
    expect(ask(tester, screen: tablet, window: tablet), isTrue);
    expect(ask(tester, screen: tablet, window: const Size(500, 800)), isTrue);
  });

  testWidgets('a phone is none', (tester) async {
    expect(ask(tester, screen: phone, window: phone), isFalse);
    expect(ask(tester, screen: phone.flipped, window: phone.flipped), isFalse);
    expect(
      ask(tester, screen: phone, window: phone, iosModel: 'iPhone'),
      isFalse,
    );
  });

  testWidgets('an iPad is one whatever its screen says', (tester) async {
    expect(ask(tester, screen: phone, window: phone, iosModel: 'iPad'), isTrue);
  });

  testWidgets('until the screen is known the window says it', (tester) async {
    expect(ask(tester, screen: Size.zero, window: tablet), isTrue);
    expect(ask(tester, screen: Size.zero, window: phone), isFalse);
    expect(ask(tester, screen: Size.zero, window: Size.zero), isFalse);
  });
}
