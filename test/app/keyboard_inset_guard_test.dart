import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/keyboard_inset_guard.dart';

/// On an iPhone and an iPad the engine reckons the keyboard's height from a spring
/// and from the time since it began to move. A busy app is given a frame from
/// before that moment, and the spring then answers with a height far off the
/// screen, or below zero, for that one frame.
void main() {
  late MediaQueryData seen;
  var builds = 0;

  Future<void> pumpUnder(WidgetTester tester) => tester.pumpWidget(
    KeyboardInsetGuard(
      child: Builder(
        builder: (context) {
          builds++;
          seen = MediaQuery.of(context);
          return const SizedBox();
        },
      ),
    ),
  );

  /// The keyboard as the engine tells of it: the home indicator's 34 dp go under
  /// it, and dart:ui takes the keyboard off them.
  void keyboard(WidgetTester tester, double height) {
    final ratio = tester.view.devicePixelRatio;
    tester.view
      ..viewPadding = FakeViewPadding(bottom: 34 * ratio)
      ..padding = FakeViewPadding(
        bottom: (34 - height).clamp(0, double.infinity) * ratio,
      )
      ..viewInsets = FakeViewPadding(bottom: height * ratio);
  }

  setUp(() => builds = 0);

  testWidgets('a keyboard on the screen is left as it is', (tester) async {
    addTearDown(tester.view.reset);
    keyboard(tester, 0);
    await pumpUnder(tester);
    expect(seen.viewInsets.bottom, 0);
    expect(seen.padding.bottom, 34);

    keyboard(tester, 336);
    await tester.pump();
    expect(seen.viewInsets.bottom, 336);
    expect(seen.padding.bottom, 0);
  });

  for (final wild in [-1200.0, 150618.0, double.infinity, double.nan]) {
    testWidgets('a height of $wild is not passed on', (tester) async {
      addTearDown(tester.view.reset);
      keyboard(tester, 120);
      await pumpUnder(tester);

      tester.view
        ..viewInsets = FakeViewPadding(bottom: wild)
        ..padding = FakeViewPadding(bottom: wild.isNaN ? wild : 34 - wild);
      await tester.pump();
      expect(seen.viewInsets.bottom, 120, reason: 'the last one that can be');
      expect(seen.padding.bottom, 0);
      expect(tester.takeException(), isNull);

      keyboard(tester, 336);
      await tester.pump();
      expect(seen.viewInsets.bottom, 336);
    });
  }

  testWidgets('what stands below it is not built anew for that', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    keyboard(tester, 120);
    await pumpUnder(tester);
    final before = builds;
    tester.view.viewInsets = const FakeViewPadding(bottom: -3000);
    await tester.pump();
    expect(builds, before);
  });
}
