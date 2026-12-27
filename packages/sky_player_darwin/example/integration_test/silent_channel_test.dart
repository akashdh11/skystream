// A channel in one long answer whose server falls silent.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/silent_channel_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/endless.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _second = Duration(seconds: 1);

void main() {
  startDeviceTests();

  // Some servers of channels let nobody in twice.
  testWidgets('it stays on its line when that falls silent', (tester) async {
    final endless = await Endless.open(await Origin.start('hushed'))
      ..host = 'film.localhost';
    final rig = Rig();
    await rig.show(tester);
    await rig.open(
      RemoteSource(uri: endless.channel, mediaType: MediaType.progressive),
    );
    await rig.playsOn();
    await rig.until(
      'it is live',
      () => rig.now.isLive,
      limit: const Duration(minutes: 2),
    );
    await rig.playsOn();
    final before = endless.askedForChannel;
    final told = rig.snapshots.length;
    // It has some of the channel ahead, and plays that first.
    endless.hush(const Duration(minutes: 2));
    final watch = Stopwatch()..start();
    await rig.until(
      'it stands',
      () => rig.now.state == PlaybackState.buffering,
      limit: _second * 60,
    );
    debugPrint('ENDLESS silent: it stands after ${watch.elapsed}');
    // Twelve seconds at most were loaded, and nobody looks at a picture that
    // stands without a word.
    expect(watch.elapsed, lessThan(_second * 15));
    // By now AVPlayer has come to the end of what it has, and has paused.
    await Future<void>.delayed(_second * 2);
    expect(rig.now.state, PlaybackState.buffering);
    // One can go back in that, and it plays there.
    final end = rig.place;
    await rig.engine.seekTo(end - _second * 6);
    await rig.playsOn(limit: _second * 5);
    expect(rig.place, lessThan(end));
    // Nobody has asked for that pause.
    expect(rig.snapshots.skip(told).where((it) => it.paused), isEmpty);
    // For this one somebody has.
    await rig.engine.pause();
    await rig.until('it is paused', () => rig.now.paused, limit: _second * 3);
    expect(rig.now.state, PlaybackState.ready);
    await rig.engine.play();
    // The engine asks anew by itself where nothing has come for twenty seconds.
    endless.hush(_second);
    await rig.playsOn(seconds: 8, limit: _second * 40);
    expect(endless.askedForChannel, before);
    expect(rig.failures, isEmpty);
    await rig.dispose();
  });
}
