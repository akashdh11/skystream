// A server whose lines fall silent, and films that go through the relay, as they
// do then and behind the system's proxy.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/relay_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'hls_test.dart' show wronglyTypedPlaylists;
import 'one_request_test.dart' show oneRequestRows;
import 'support/films.dart';
import 'support/harness.dart';
import 'support/slow_start.dart';

const _second = Duration(seconds: 1);
const _diagnostics = SkyPlayerDarwinDiagnostics();

/// To the engine this is not the device itself.
const _elsewhere = 'film.localhost';

void main() {
  startDeviceTests();

  /// How long the picture stands while so much of [film] plays.
  Future<Duration> stands(Rig rig, Duration film) async {
    final (watch, all) = (Stopwatch(), Stopwatch()..start());
    final end = rig.place + film;
    while (rig.place < end) {
      expect(all.elapsed, lessThan(film * 3), reason: 'at ${rig.place}');
      rig.now.state == PlaybackState.ready ? watch.stop() : watch.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return watch.elapsed;
  }

  testWidgets('every line falls silent after 20 MB: a film stands once', (
    tester,
  ) async {
    final server = await SlowStart.open(await Origin.start('silent'))
      ..host = _elsewhere
      ..isSlowAtFirst = false
      ..hushesAfter = 20 << 20;
    final rig = Rig();
    await rig.show(tester);
    // 20 Mbit/s: eight seconds on each line.
    Future<void> play() async {
      await rig.engine.open(
        RemoteSource(
          uri: server.film('accept/prog_20m.mp4'),
          mediaType: MediaType.progressive,
        ),
        budget: deviceBudget,
      );
      await rig.playsOn(seconds: 1);
    }

    await play();
    final first = await stands(rig, _second * 45);
    debugPrint('SILENT first film: stood $first, ${server.asked}');
    expect(rig.failures, isEmpty);
    expect(first, lessThan(_second * 6));

    // From now on this server is known.
    await play();
    final second = await stands(rig, _second * 45);
    debugPrint('SILENT next film: stood $second');
    expect(rig.failures, isEmpty);
    expect(second, lessThan(_second));
  });

  // Such a server refuses whoever asks whether it is there, for the silent line
  // is its only one, and counts that a second longer.
  testWidgets('it takes one line at a time, and every one falls silent: a film '
      'stands once', (tester) async {
    final origin = await Origin.start('silentone');
    await origin.tell('host', {
      'silent': 20 << 20,
      'maxconns': 1,
      'lingers': 1000,
    });
    final rig = Rig();
    await rig.show(tester);
    await rig.engine.open(
      RemoteSource(
        uri: origin.media('accept/prog_20m.mp4').replace(host: _elsewhere),
        mediaType: MediaType.progressive,
      ),
      budget: deviceBudget,
    );
    await rig.playsOn(seconds: 1);
    final stood = await stands(rig, _second * 45);
    final jump = Stopwatch()..start();
    await rig.seekAndLand(rig.place + _second * 60);
    await rig.playsOn(seconds: 1);
    debugPrint('SILENT on its only line: stood $stood, jump ${jump.elapsed}');
    expect(rig.failures, isEmpty);
    expect(stood, lessThan(_second * 6));
    expect(jump.elapsed, lessThan(_second * 6));
  });

  // It counts the line before for a second more, so a far jump is turned away at
  // first, and its new line comes after some seconds. The jump lands with the
  // first of what that brings, while nothing counts as loaded yet: near the end
  // of one of the film's pieces for the longest. The line isn't silent then, and
  // has to stay. Each host is a server of its own to the engine, which asks one
  // that refuses it more and more slowly. On a simulator no film goes through
  // AVPlayer so.
  testWidgets(
    'it takes one line at a time: a far jump keeps the line that it '
    'has got',
    skip: isSimulator,
    (tester) async {
      final origin = await Origin.start('oneline');
      final rig = Rig();
      await rig.show(tester);
      final jumps = <Duration>[];
      for (final (index, host) in ['one', 'two', 'three'].indexed) {
        await rig.open(
          RemoteSource(
            // An hour of 4K in pieces of 10 s. The server counts the lines of
            // each link alone.
            uri: origin
                .media(
                  'as/long=20,maxconns=1,lingers=1000,seed=$index/big4k.mp4',
                )
                .replace(host: '$host.localhost'),
            mediaType: MediaType.progressive,
          ),
        );
        await rig.playsOn(seconds: 2);
        // Together with its rest the engine hears nothing for 5 s at the second.
        for (final (target, ttfb) in [
          (const Duration(minutes: 30), 0),
          (const Duration(minutes: 10, milliseconds: 9300), 900),
        ]) {
          await origin.tell('host', {'ttfb': ttfb});
          final watch = Stopwatch()..start();
          await rig.seekAndLand(target);
          jumps.add(watch.elapsed);
          await rig.playsOn(seconds: 2);
        }
        await origin.tell('host', {'ttfb': 0});
      }
      final opens = (await origin.requests()).where(
        (it) => it.range == 'bytes=0-' && it.status == 206,
      );
      debugPrint('ONE LINE at a time: jumps $jumps, ${opens.length} opened');
      expect(rig.failures, isEmpty);
      expect(opens, hasLength(3), reason: 'a film was opened anew');
    },
  );

  group('through the relay:', () {
    setUpAll(() => _diagnostics.relayAll(true));
    tearDownAll(() => _diagnostics.relayAll(false));
    oneRequestRows(host: _elsewhere);
    // The relay leads to one address, and their names to others.
    wronglyTypedPlaylists(host: _elsewhere);
  });
}
