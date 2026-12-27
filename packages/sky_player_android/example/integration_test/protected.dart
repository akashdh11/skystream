import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// A film that Widevine protects, which needs a film and a licence server that
/// allow it. So it is no part of the suite, and its addresses are given from
/// outside:
///
///     adb shell setprop debug.sky.film ADDRESS
///     adb shell setprop debug.sky.licence ADDRESS
///
/// Once it has said "PROTECTED take me away" somebody has to press Home, and to
/// start the app again.
///
/// Android's request for a licence can name the app that asks. Look at one on a
/// server of your own first, before another's is asked. And a picture that the
/// hardware protects is black in every screenshot: only the count tells of it.
void main() {
  useDevice();

  testWidgets('a film that Widevine protects', (tester) async {
    final film = Uri.parse(deviceProperty('debug.sky.film'));
    final licence = Uri.parse(deviceProperty('debug.sky.licence'));
    final engine = SkyPlayerPlatform.create();
    final player = Harness.of(engine);
    addTearDown(player.dispose);
    addTearDown(() => SystemChrome.setPreferredOrientations([]));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Builder(builder: engine.buildSurface),
            const Align(
              alignment: Alignment.bottomCenter,
              child: Text('Over the film', style: TextStyle(fontSize: 32)),
            ),
          ],
        ),
      ),
    );

    var before = 0;
    var dropped = 0;
    // Six seconds of it: 144 pictures.
    Future<void> shows(String when) async {
      final from = engine.current.clock.now;
      await player.until(
        '6 s on, $when',
        (it) => it.clock.playing && it.clock.now >= from + _second * 6,
        limit: _second * 45,
      );
      final stats = await engine.stats();
      final shown = (stats.renderedFrames ?? 0) - before;
      debugPrint(
        'PROTECTED $when: $shown shown, ${stats.droppedFrames - dropped} '
        'dropped, by ${stats.videoDecoder}',
      );
      before += shown;
      dropped = stats.droppedFrames;
      expect(shown, greaterThan(100), reason: when);
    }

    await player.open(
      RemoteSource(
        uri: film,
        mediaType: MediaType.dash,
        drm: DrmScheme.widevine,
        licenseUri: licence,
      ),
    );
    await shows('from the start');
    await engine.seekTo(_second * 300);
    await shows('after a jump');
    for (final way in [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.portraitUp,
    ]) {
      await SystemChrome.setPreferredOrientations([way]);
      await shows('turned to ${way.name}');
    }
    debugPrint('PROTECTED take me away');
    await waitUntil(
      () => hasLeft,
      orSay: () => 'nobody took the app away',
      limit: _second * 40,
    );
    await waitUntil(
      () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      orSay: () => 'nobody brought the app back',
      limit: _second * 40,
    );
    await engine.play();
    await shows('back from Home');
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}
