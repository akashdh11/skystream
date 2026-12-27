/// On a computer a film begins as loud as the viewer left the one before.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/application/last_volume_provider.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _one = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
];

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// What a player's engine is told of the volume, before anybody touches it and
  /// then for each of the [keys]. It goes up to [loudest].
  Future<List<String>> player(
    WidgetTester tester,
    LastVolume last, {
    List<LogicalKeyboardKey> keys = const [],
    double loudest = 2,
    PlayerSettings settings = const PlayerSettings(),
    DeviceProfile profile = const DeviceProfile(isDesktopOS: true),
  }) async {
    final engine = FakePlayerEngine();
    engine.changeCapabilities(engine.capabilities.copyWith(maxVolume: loudest));
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _one,
      isTv: false,
      profile: profile,
      settings: settings,
      overrides: [lastVolumeProvider.overrideWithValue(last)],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    for (final key in keys) {
      await tester.sendKeyEvent(key);
      await settle(tester);
    }
    final told = [
      for (final call in engine.calls)
        if (call.startsWith('volume:')) call,
    ];
    await tester.pumpWidget(const SizedBox());
    return told;
  }

  const down = LogicalKeyboardKey.arrowDown;
  const mute = LogicalKeyboardKey.keyM;
  const computers = TargetPlatformVariant({
    TargetPlatform.macOS,
    TargetPlatform.windows,
  });

  testWidgets(
    'the next player begins at the volume that was set in the last',
    variant: computers,
    (tester) async {
      final last = LastVolume();
      expect(await player(tester, last, keys: [down, down]), [
        'volume:0.95',
        'volume:0.9',
      ]);
      expect(await player(tester, last), ['volume:0.9']);
    },
  );

  testWidgets(
    'a film after a muted one is muted, and the end of that is no louder than '
    'it was before',
    variant: computers,
    (tester) async {
      final last = LastVolume();
      await player(tester, last, keys: [down, down, mute]);
      expect(await player(tester, last), ['volume:0.0']);
      expect(await player(tester, last, keys: [mute]), [
        'volume:0.0',
        'volume:0.9',
      ]);
    },
  );

  testWidgets(
    'it is never louder than the engine can be, or than Settings allows',
    variant: computers,
    (tester) async {
      final last = LastVolume()..set(1.8);
      expect(await player(tester, last), ['volume:1.8']);
      expect(await player(tester, last, loudest: 1), ['volume:1.0']);
      expect(
        await player(
          tester,
          last,
          settings: const PlayerSettings(maxVolumePercent: 150),
        ),
        ['volume:1.5'],
      );
    },
  );

  testWidgets(
    "a handset's volume is the device's own",
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      final last = LastVolume();
      await player(
        tester,
        last,
        keys: [down, mute],
        profile: const DeviceProfile(),
      );
      expect((last.volume, last.heard), (null, null));
      expect(
        await player(tester, last, profile: const DeviceProfile()),
        isEmpty,
      );
    },
  );
}
