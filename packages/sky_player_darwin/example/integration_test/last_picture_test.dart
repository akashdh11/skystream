// The last picture of a source stays until the next one is there: where the film
// opens again, when it has failed, and from one engine to the other.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/last_picture_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);
const _minutes = Timeout(Duration(minutes: 4));
const _software = 'aether.software';

/// One film for each way it can play, each ten minutes long. A Mac never takes
/// AetherEngine's software route.
final _ways = [
  if (!isSimulator) ('aether.loopback', 'prog.mp4', MediaType.progressive),
  if (Platform.isIOS) (_software, 'prog.mp4', MediaType.progressive),
  ('aether.bypass', 'hls/master.m3u8', MediaType.hls),
  ('mpv', 'dash/manifest.mpd', MediaType.dash),
];

void main() {
  startDeviceTests();

  Future<Rig> open(
    WidgetTester tester,
    Origin origin,
    String path,
    MediaType type, {
    String? route,
  }) async {
    final rig = Rig();
    await rig.show(tester);
    if (route == _software) {
      await rig.engine.configure(
        const EngineOptions(decoderMode: DecoderMode.swPlusHw),
      );
    }
    await rig.engine.open(
      RemoteSource(uri: origin.media(path), mediaType: type),
      budget: deviceBudget,
    );
    await rig.playsOn(seconds: 2);
    return rig;
  }

  void expectStillOn(String route, Rig rig) => expect(
    rig.now.route,
    route,
    reason: 'failures: ${rig.failures.toList()}',
  );

  /// Since [_diagnostics.watchPictures]. It has lain there, and nobody has
  /// seen black. Then the film is there, and the picture has gone.
  Future<void> expectKept(Rig rig, String route) async {
    final seen = (await _diagnostics.pictures())!;
    debugPrint(
      'RECOVERY kept, ${rig.now.route}: black for '
      '${seen.longestBlack.inMilliseconds} ms',
    );
    expect(seen.last, isTrue);
    expect(seen.longestBlack, lessThan(const Duration(milliseconds: 50)));
    expectStillOn(route, rig);
    await _diagnostics.watchPictures();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final now = (await _diagnostics.pictures())!;
    expect(now.last, isFalse);
    expect(now.longestBlack, Duration.zero);
  }

  PlaybackSource sourceOf(Origin origin, String path, MediaType type) =>
      RemoteSource(uri: origin.media(path), mediaType: type);

  for (final (route, path, type) in _ways) {
    testWidgets('stays while its film opens again, $route', (tester) async {
      final origin = await Origin.start('kept');
      final rig = await open(tester, origin, path, type, route: route);
      await origin.tell('host', {'ttfb': 1500});
      await _diagnostics.watchPictures();
      await rig.engine.open(
        sourceOf(origin, path, type),
        start: rig.place,
        keepPicture: true,
        budget: deviceBudget,
      );
      await rig.playsOn(limit: _second * 60);
      await expectKept(rig, route);

      // Nobody has asked for it.
      await _diagnostics.watchPictures();
      await rig.engine.open(sourceOf(origin, path, type), budget: deviceBudget);
      await rig.playsOn(limit: _second * 60);
      final seen = (await _diagnostics.pictures())!;
      debugPrint(
        'RECOVERY not kept, $route: black for '
        '${seen.longestBlack.inMilliseconds} ms',
      );
      expect(seen.last, isFalse);
    }, timeout: _minutes);

    testWidgets('stays when the film has failed, $route', (tester) async {
      final origin = await Origin.start('kept');
      final rig = await open(tester, origin, path, type, route: route);
      await _diagnostics.watchPictures();
      await origin.tell('host', {'errrate': 1, 'errstatus': 404});
      await rig.engine.seekTo(_second * 400);
      await rig.untilFailed(limit: _second * 60);
      // By then the engine is let go.
      await Future<void>.delayed(_second * 12);
      await origin.tell('host', {'errrate': 0, 'ttfb': 700});
      await rig.engine.open(
        sourceOf(origin, path, type),
        start: _second * 400,
        keepPicture: true,
        budget: deviceBudget,
      );
      await rig.playsOn(limit: _second * 60);
      await expectKept(rig, route);
    }, timeout: _minutes);
  }

  testWidgets('stays from one engine to the other', (tester) async {
    final origin = await Origin.start('kept');
    final (first, last) = (_ways.first, _ways.last);
    final rig = await open(tester, origin, first.$2, first.$3);
    for (final (route, path, type) in [last, first]) {
      await _diagnostics.watchPictures();
      await rig.engine.open(
        sourceOf(origin, path, type),
        keepPicture: true,
        budget: deviceBudget,
      );
      await rig.playsOn(limit: _second * 60);
      await expectKept(rig, route);
    }
  }, timeout: _minutes);
}
