/// The run-time diagnostic switch, wired through the real screen.
///
/// It exists for one job: a crash that nobody here can reproduce, where the
/// only instrument is a person running one binary twice. That makes the wiring
/// the part worth testing rather than the flag - a switch that parses correctly
/// and reaches nothing is worse than no switch, because the answer it produces
/// is a confident wrong one.
///
/// It is asserted in both positions. The off case is the one that protects
/// every user who never sets it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/player_debug_flags.dart';

import 'support/engine_driver.dart';
import 'vlc_screen_harness.dart';

void main() => onEveryEngine(_cases);

void _cases() {
  setUp(() {
    installEngineMocks();
    PlayerDiagnostics.environment = const <String, String>{};
    addTearDown(() => PlayerDiagnostics.environment = const <String, String>{});
  });
  tearDown(removeEngineMocks);

  group('SKYSTREAM_NO_VIDEO', () {
    testWidgets(
      'a normal launch paints the video surface',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(tester);
        await settle(tester);

        expect(engineSurface, findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    // The bisection. The engine has to be created and the media set exactly as
    // they always were - a run that suppresses playback along with the picture
    // proves nothing about where a crash lives, because there is no playback
    // left to crash.
    testWidgets(
      'the switch drops the picture and keeps the player',
      variant: texturePlatform,
      (tester) async {
        PlayerDiagnostics.environment = const <String, String>{
          'SKYSTREAM_NO_VIDEO': '1',
        };

        await pumpPlayer(tester);
        await settle(tester);

        expect(
          engineSurface,
          findsNothing,
          reason:
              'an offstage subtree is not painted, so the Texture layer is '
              'never composited and the embedder never asks the plugin for a '
              'pixel buffer',
        );
        expect(
          engineSurfaceAnywhere,
          findsOneWidget,
          reason:
              'an engine may need its surface to play at all, and no player '
              'is not a player with no picture',
        );
        expect(
          enginesMade(),
          1,
          reason: 'the engine still has to exist for audio to be evidence',
        );
        expect(
          engineOpens(),
          isNotEmpty,
          reason: 'and it still has to be given the media',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
