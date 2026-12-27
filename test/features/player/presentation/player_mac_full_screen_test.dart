// Full screen on a Mac, where the window takes about a second to get there and
// says so only then.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../../../support/fake_window.dart';
import '../support/player_finders.dart';
import '../support/whole_player.dart';
import '../vlc_screen_harness.dart';

void main() {
  late FakeWindow window;

  setUp(() {
    installEngineMocks();
    window = FakeWindow();
  });
  tearDown(() {
    window.remove();
    removeEngineMocks();
  });

  WholePlayer onMac() => WholePlayer(Seat.desktop, lookingBack: true);

  playerTest(
    'Escape on the way into full screen is the way back out of it, and the '
    'film stays',
    onMac,
    platform: TargetPlatform.macOS,
    (tester, player) async {
      filmControls(tester).press(PlayerStop.fullscreen);
      await tester.pump(const Duration(milliseconds: 300));
      expect(player.view(tester).isFullscreen, isTrue);

      await player.key(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(PlayerKeys.screen), findsOneWidget);
      expect(player.view(tester).isFullscreen, isFalse);
      // The window can take the second change only after the first.
      expect(window.asked, [true]);
      await window.says(fullScreen: true);
      await tester.pump();
      expect(player.view(tester).isFullscreen, isFalse);
      expect(window.asked, [true, false]);
      await window.says(fullScreen: false);
      await settle(tester);
      expect(player.view(tester).isFullscreen, isFalse);

      // Out of full screen Escape leaves the film, as before.
      await player.key(tester, LogicalKeyboardKey.escape);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(PlayerKeys.screen), findsNothing);
    },
  );

  playerTest(
    'who leaves the film while the window still goes into full screen finds '
    'the app out of it',
    onMac,
    platform: TargetPlatform.macOS,
    (tester, player) async {
      filmControls(tester).press(PlayerStop.fullscreen);
      await tester.pump(const Duration(milliseconds: 300));
      filmControls(tester).commands.backFromBar();
      await settle(tester);
      expect(find.byKey(PlayerKeys.screen), findsNothing);
      expect(window.asked, [true]);
      await window.says(fullScreen: true);
      await tester.pump();
      expect(window.asked, [true, false]);
      expect(window.stands, isFalse);
      await window.says(fullScreen: false);
      await tester.pump();
    },
  );

  playerTest(
    'a window that does not go is not counted as full screen for long',
    onMac,
    platform: TargetPlatform.macOS,
    (tester, player) async {
      window.refuses = true;
      filmControls(tester).press(PlayerStop.fullscreen);
      await tester.pump(const Duration(milliseconds: 300));
      expect(player.view(tester).isFullscreen, isTrue);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(player.view(tester).isFullscreen, isFalse);
    },
  );
}
