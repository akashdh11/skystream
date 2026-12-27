import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

/// A seek is not a dead source, however long it takes to land.
///
/// Seeking freezes the reported position on purpose: an engine repositions and
/// refills before it reports anything at the new place. The watchdog only
/// asks whether the position moved, so on a slow source that freeze outlasts
/// [kStallRecoverAfter] and the source is declared dead.
///
/// What the viewer saw: skip forward, "Reconnecting", then the media reopened -
/// duration blank, position back at zero, and every audio and subtitle track
/// back at the engine's own choice, because a reopen restores the position and
/// nothing else.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets(
    'a seek that takes longer than the recover threshold is not a dead source',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);

      final opensBefore = engineOpens().length;
      expect(opensBefore, 1, reason: 'one open so far: the media playing');

      // Let the source go quiet for most of the recover window first. This is
      // the ordinary state of a stream that is working hard - the watchdog is
      // already part-wound when the viewer reaches for the scrubber.
      for (var i = 0; i < kStallRecoverAfter.inSeconds - 5; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(engineOpens().length, opensBefore, reason: 'not given up on yet');

      // Now the viewer skips, and the engine says nothing: the freeze being
      // measured.
      await seekPlayback(tester, const Duration(minutes: 10));

      // Ten more seconds of freeze. Measured from before the seek that is past
      // the threshold and the media gets reopened - which restores the
      // position and nothing else, so every audio and subtitle choice reverts.
      // Measured from the seek it is well inside the window.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
      }

      expect(
        engineOpens().length,
        opensBefore,
        reason: 'a seek must not make the player re-open the media',
      );

      await tester.pumpWidget(const SizedBox());
    },
  );
}
