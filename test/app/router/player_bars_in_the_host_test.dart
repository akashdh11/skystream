// The player's new bars inside the real player route host, whose theme is still
// v2.9's: they bring Nightfall with them, for themselves and for the menu they
// open.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfMenuRow;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press;
import 'package:skystream/features/player/application/chrome_visibility_controller.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart';
import 'package:skystream/features/player/presentation/screen/player_bars.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import 'support/player_host_harness.dart';

const _engine = EngineCapabilities(
  name: 'fake',
  maxRate: 4,
  videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
);

void main() {
  for (final (preset, device) in const [
    (FormFactorPreset.phoneLandscape, DeviceClass.phone),
    (FormFactorPreset.desktop, DeviceClass.desktop),
    (FormFactorPreset.tv, DeviceClass.tv),
  ]) {
    testWidgets('the bars on a ${device.name}', (tester) async {
      final engine = FakePlayerEngine();
      final playback = PlaybackNotifier(engine);
      final chrome = ChromeVisibilityController(isPlaying: () => false);
      final mode = ValueNotifier(ChromeMode.full);
      final seekBar = SeekBarController(
        playback,
        facts: SeekFacts(device: device),
      );
      final focus = PlayerFocus();
      final pressed = <PlayerStop>[];
      await pumpHost(
        tester,
        seen: (_) {},
        preset: preset,
        screen: PlayerBars(
          chrome: chrome,
          mode: mode,
          focus: focus,
          facts: BarFacts(
            device: device,
            engine: _engine,
            hasPrevious: true,
            hasNext: true,
            torrent: true,
            torrentFiles: 3,
            canRotate: true,
            canFullscreen: true,
          ),
          heading: (title: 'Harbour Lights', rest: null),
          seekBar: seekBar,
          onPressed: pressed.add,
          onStep: (_) {},
        ),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(PlayerKeys.bottomBar), findsOneWidget);
      expect(find.text('Harbour Lights'), findsOneWidget);

      final more = find.byWidgetPredicate(
        (widget) => widget is PlayerBarButton && widget.label == 'More',
      );
      if (more.evaluate().isNotEmpty) {
        await tester.tap(more);
        await tester.pumpAndSettle();
        final row = find.byType(NfMenuRow).first;
        expect(tester.takeException(), isNull);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(pressed, hasLength(1));
      }

      await tester.pumpWidget(const SizedBox());
      focus.dispose();
      seekBar.dispose();
      mode.dispose();
      chrome.dispose();
      playback.dispose();
      await engine.dispose();
    });
  }
}
