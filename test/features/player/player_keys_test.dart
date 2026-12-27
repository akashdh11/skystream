import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/screen/startup_view.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The ids the other screen tests find the start-up view and the bars by, and
/// the helper that brings the bars back for them.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets(
    'the start-up view and the bars are on screen under their ids',
    variant: texturePlatform,
    (tester) async {
      // A phone has every part: a TV's bars have neither a Back button nor
      // anything in the middle.
      await pumpPlayer(tester, isTv: false);
      expect(find.byKey(PlayerKeys.screen), findsOneWidget);
      expect(find.byKey(PlayerKeys.video), findsOneWidget);
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);

      await sendFirstFrame(tester);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      for (final key in [
        PlayerKeys.controls,
        PlayerKeys.topBar,
        PlayerKeys.backButton,
        PlayerKeys.centreCluster,
        PlayerKeys.bottomBar,
        PlayerKeys.seekBar,
      ]) {
        expect(find.byKey(key), findsOneWidget, reason: '$key');
      }
      expect(PlayerKeys.startupView, openingOverlayKey);
      expect(PlayerKeys.startupRow(2), PlayerStartupView.rowKey(2));

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );

  testWidgets(
    'revealPlayerControls brings the bars back on play/pause without a key',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(chromeShown(tester), isFalse);
      forgetCalls();
      final keys = <KeyEvent>[];
      bool note(KeyEvent event) {
        keys.add(event);
        return false;
      }

      HardwareKeyboard.instance.addHandler(note);
      addTearDown(() => HardwareKeyboard.instance.removeHandler(note));

      await revealPlayerControls(tester);
      await tester.pump();

      expect(chromeShown(tester), isTrue);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        PlayerKeys.playPauseFocus,
      );
      expect(keys, isEmpty, reason: 'what a key does is for its own tests');
      expect((playsAsked(), pausesAsked()), (0, 0));

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );
}
