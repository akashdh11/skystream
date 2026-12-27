// Keys that come at every moment while the player opens and closes under its real
// host. v2 had to swallow them for as long as what had the focus wasn't laid out
// yet (finding PF-25); here each has to find its way by itself.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';

import '../../features/player/support/neutral_player_harness.dart';
import '../../features/player/support/player_finders.dart';
import '../../features/player/vlc_screen_harness.dart';
import 'support/player_host_harness.dart';

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  for (final (preset, profile) in const [
    (FormFactorPreset.tv, DeviceProfile(isTv: true)),
    (FormFactorPreset.desktop, DeviceProfile(isTv: false, isDesktopOS: true)),
    (FormFactorPreset.phoneLandscape, DeviceProfile(isTv: false)),
  ]) {
    testWidgets('no key is lost on what is not laid out yet: ${preset.name}', (
      tester,
    ) async {
      debugMonotonicMicros = 0;
      addTearDown(() => debugMonotonicMicros = null);
      final engine = FakePlayerEngine();
      await pumpHost(
        tester,
        seen: (_) {},
        preset: preset,
        screen: PlayerScreen(
          item: MultimediaItem(
            title: 'Clip',
            url: 'https://example.com/a.mp4',
            posterUrl: '',
            provider: 'Remote',
          ),
          videoUrl: 'https://example.com/a.mp4',
        ),
        overrides: playerOverrides([
          playerEngineBuilderProvider.overrideWithValue(() => engine),
        ], profile: profile),
      );
      final opener = Focus.of(tester.element(find.text('open')));
      expect(opener.hasPrimaryFocus, isTrue);

      const keys = [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowLeft,
      ];
      var sent = 0;
      Future<void> frames(int count) async {
        for (var i = 0; i < count; i++) {
          final key = keys[sent++ % keys.length];
          await tester.sendKeyEvent(key);
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull, reason: '${key.debugName}');
        }
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await frames(40);
      expect(find.byKey(PlayerKeys.startupView), findsOneWidget);
      await report(tester, engine);
      await frames(40);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);

      final player = find.byType(PlayerScreen);
      if (profile.isTv) {
        // The first one only puts the controls away, and is over by the next.
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        expect(player, findsOneWidget);
        expect(chromeShown(tester), isFalse);
      }
      await tester.binding.handlePopRoute();
      await frames(40);
      expect(player, findsNothing);
      expect(opener.hasPrimaryFocus, isTrue, reason: 'back where it was');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
