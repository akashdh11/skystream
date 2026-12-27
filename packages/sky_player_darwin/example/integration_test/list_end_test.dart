// The end of a film whose playlist lacks its last line, as a channel's does.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/list_end_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/endless.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

void main() {
  startDeviceTests();

  Future<Rig> open(WidgetTester tester, Endless endless, Duration start) async {
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      RemoteSource(uri: endless.listed, mediaType: MediaType.hls),
      start: start,
    );
    return rig;
  }

  // So close to a channel's end AVPlayer never begins by itself.
  testWidgets('it begins right before its end, and ends', (tester) async {
    final endless = await Endless.open(await Origin.start('last-seconds'));
    for (final start in [_second * 51, _second * 56]) {
      final rig = await open(tester, endless, start);
      final watch = Stopwatch()..start();
      await rig.until('it plays', () => rig.plays, limit: _second * 10);
      debugPrint('LIST END from $start: plays after ${watch.elapsed}');
      expect(rig.place, greaterThan(start - _second * 2));
      await rig.until(
        'it is over',
        () => rig.now.state == PlaybackState.ended,
        limit: _second * 40,
      );
      expect(rig.place, greaterThan(_second * 58));
      expect(rig.failures, isEmpty);
      await rig.dispose();
    }
  });

  // The buttons of the small window tell only AVPlayer, and where it has nothing
  // more to play it goes back by itself too.
  testWidgets('a skip back that nobody hears of, right at its end, counts', (
    tester,
  ) async {
    final origin = await Origin.start('skip-back');
    final endless = await Endless.open(origin);
    final rig = await open(tester, endless, _second * 48);
    await rig.until('it is near its end', () => rig.place > _second * 58);
    await const SkyPlayerDarwinDiagnostics().skip(-10);
    await rig.until('it has gone back', () => rig.place < _second * 52);
    final place = rig.place;
    debugPrint('ENDLESS skipped back to $place');
    expect(place, greaterThan(_second * 47));
    // AVPlayer stands for some seconds by itself then.
    await rig.playsOn(seconds: 6, limit: _second * 20);
    expect(rig.place, lessThan(_second * 58));
    expect(rig.failures, isEmpty);
    expect(
      rig.snapshots.map((it) => it.state),
      isNot(contains(PlaybackState.ended)),
    );
    expect(rig.snapshots.where((it) => it.isLive), isEmpty);
  });
}
