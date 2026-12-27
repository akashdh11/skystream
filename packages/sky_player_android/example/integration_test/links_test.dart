import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/links.dart';
import 'support/live.dart';

const _second = Duration(seconds: 1);

/// What the app gives a weak TV. An emulator on a busy computer plays slower than
/// the channel goes on. With the one second that tests have elsewhere the
/// player would soon be too late for what is sent.
const _weakTv = BufferBudget(
  maxBytes: 48 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 50),
  startBuffer: Duration(milliseconds: 1500),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

/// Links that aren't `http`: a channel over UDP and over RTSP.
void main() {
  useDevice();
  setUpAll(() => tellLinks('start'));
  tearDownAll(() => tellLinks('stop'));

  for (final (name, uri, over) in [
    ('UDP', udpUri, null),
    ('RTSP over its own line', rtspUri('live'), 'tcp'),
    // It begins with the other way, and the server refuses that.
    ('RTSP over UDP', rtspUri('udp'), 'udp'),
  ]) {
    testWidgets(
      '$name: it plays for a minute, comes back after a break of five '
      'seconds, and leaves nothing behind',
      (tester) async {
        if (over != 'tcp') {
          if (await noWayOverUdp() case final why?) return markTestSkipped(why);
        }
        final player = await Harness.start(tester);
        final waited = Stopwatch()..start();
        await player.open(_link(uri), budget: _weakTv);
        final start = await player.until('playing', (it) => it.clock.playing);
        final began = start.clock.now;
        debugPrint('LINKS $name: plays after ${waited.elapsed}');
        expect(start.isLive, isTrue);
        expect(start.isSeekable, isFalse);
        await Future<void>.delayed(_second * 60);
        // Looked at in the end: a busy computer is slow, and all the rest is
        // worth knowing too.
        final went = player.engine.current.clock.now - began;
        final minute = player.said.length;
        debugPrint('LINKS $name: went on by $went in a minute');
        expect(player.engine.current.videoHeight, 720);
        if (over != null) {
          final state = await tellLinks('state');
          expect(state['sessions'], 1);
          expect(state['over'], [over]);
        }

        waited.reset();
        await tellLinks('break', {'secs': '5'});
        // First it plays what it has.
        await player.until(
          'standing',
          (it) => !it.clock.playing,
          limit: _second * 60,
        );
        await _plays(player, 'after the break');
        debugPrint('LINKS $name: back ${waited.elapsed} after the break began');
        expect(
          player.said.whereType<Failed>().where((it) => !it.recoverable),
          isEmpty,
        );
        expect(player.said.whereType<Ended>(), isEmpty);
        if (over != null) {
          // What it still had may have lasted for the whole break.
          await waitUntil(
            () async => (await tellLinks('state'))['sessions'] == 1,
            orSay: () => 'the server has no new session',
          );
          await _plays(player, 'over the new line');
        }

        await player.engine.stop();
        await nothingRuns();
        await waitUntil(
          () async => (await tellLinks('state'))['sessions'] == 0,
          orSay: () => 'the server still has a session',
        );
        // The port, the group and the line are free again at once.
        await player.open(_link(uri), budget: _weakTv);
        await _plays(player, 'once more');
        await player.dispose();
        await nothingRuns();

        expect(player.said.take(minute).whereType<Failed>(), isEmpty);
        expect(went, greaterThan(_second * 50));
        expect(went, lessThan(_second * 63));
        expectSteady(player, name, until: minute);
      },
    );
  }

  testWidgets('a channel that is sent to a group plays', (tester) async {
    if (await noWayOverUdp() case final why?) return markTestSkipped(why);
    final player = await Harness.start(tester);
    final uri = await udpGroupUri();
    // Twice: the group has to be left in between.
    for (final when in ['at first', 'once more']) {
      await player.open(_link(uri), budget: _weakTv);
      await _plays(player, when);
      await player.engine.stop();
      await nothingRuns();
    }
  });

  testWidgets('a server that sends one elsewhere is refused, without a word of '
      'where', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_link(rtspUri('moved')));
    final failed = await player.event<Failed>();
    debugPrint('LINKS moved: $failed');
    expect(failed.recoverable, isFalse);
    expect(failed.message, isNot(contains('10.0.2.2')));
    expect((await tellLinks('state'))['sessions'], 0);
    await player.engine.stop();
    await nothingRuns();
  });
}

/// As the app hands it over. The scheme says how it is played, not the type.
RemoteSource _link(Uri uri) =>
    RemoteSource(uri: uri, mediaType: MediaType.progressive);

Future<void> _plays(Harness player, String when) async {
  final start = await player.until('playing $when', (it) => it.clock.playing);
  final aim = start.clock.now + _second * 3;
  await player.until(
    '3 s on, $when',
    (it) => it.clock.playing && it.clock.now > aim,
  );
}
