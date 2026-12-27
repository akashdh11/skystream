// The window's full screen for more than one who asks. What one change does to
// the window, and a window that is slow or refuses, is in
// test/app/desktop/full_screen_mode_test.dart.
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/desktop/full_screen_window.dart';

import '../../support/fake_window.dart';

void main() {
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
  late FakeWindow window;

  setUp(() => window = FakeWindow());
  tearDown(() => window.remove());

  testWidgets(
    'macOS: it counts as there from the start, for as long as it goes',
    (tester) async {
      final ahead = <bool?>[];
      void hear() => ahead.add(fullScreenWindow.ahead.value);
      fullScreenWindow.ahead.addListener(hear);
      addTearDown(() => fullScreenWindow.ahead.removeListener(hear));

      final done = fullScreenWindow.put(fullScreen: true);
      await tester.pump();
      expect(
        [ahead, window.asked],
        [
          [true],
          [true],
        ],
      );
      expect(await fullScreenWindow.stands(), isTrue);

      await window.says(fullScreen: true);
      await done;
      expect(ahead, [true, null]);
    },
    variant: macOS,
  );

  testWidgets(
    'macOS: the way back, asked for on the way there, comes after it',
    (tester) async {
      final done = fullScreenWindow.put(fullScreen: true);
      await tester.pump(const Duration(milliseconds: 300));
      final back = fullScreenWindow.put(fullScreen: false);
      await tester.pump();
      expect(window.asked, [true]);
      expect(fullScreenWindow.ahead.value, isFalse);
      expect(await fullScreenWindow.stands(), isFalse);

      await window.says(fullScreen: true);
      await tester.pump();
      expect(window.asked, [true, false]);
      expect(fullScreenWindow.ahead.value, isFalse);
      await window.says(fullScreen: false);
      await Future.wait([done, back]);
      expect(fullScreenWindow.ahead.value, isNull);
    },
    variant: macOS,
  );

  testWidgets(
    'elsewhere it is there when it has answered, and nothing is ahead',
    (tester) async {
      final done = fullScreenWindow.put(fullScreen: true);
      expect(fullScreenWindow.ahead.value, isNull);
      await done;
      expect(window.asked, [true]);
      expect(await fullScreenWindow.stands(), isTrue);
      await fullScreenWindow.put(fullScreen: false);
      expect(window.asked, [true, false]);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  testWidgets(
    'it says of each change that it is through, also where the window says nothing',
    (tester) async {
      final heard = <Future<bool>>[];
      void hear() => heard.add(fullScreenWindow.stands());
      fullScreenWindow.addListener(hear);
      addTearDown(() => fullScreenWindow.removeListener(hear));

      final done = fullScreenWindow.put(fullScreen: true);
      expect(heard, isEmpty, reason: 'it has not answered yet');
      await done;
      expect(await Future.wait(heard), [true]);
      await fullScreenWindow.put(fullScreen: false);
      expect(await Future.wait(heard), [true, false]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
