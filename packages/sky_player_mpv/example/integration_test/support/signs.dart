import 'dart:io';
import 'dart:math';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// How a film played for a while: how many pictures a second were shown, how many
/// were left out in all, and the bytes of memory in use, second by second.
typedef Played = ({double shown, int dropped, List<int> memory});

/// Plays for some [seconds], and counts.
Future<Played> playAndCount(Trial it, {required int seconds}) async {
  final clock = Stopwatch()..start();
  final first = await it.player.stats();
  var last = first;
  final memory = [ProcessInfo.currentRss];
  // mpv keeps the last 256 pictures only, so it is asked often.
  while (clock.elapsed.inSeconds < seconds) {
    await waitFor(1000);
    last = await it.player.stats();
    memory.add(ProcessInfo.currentRss);
  }
  final passed = clock.elapsedMicroseconds / 1e6;
  final dropped = last.droppedFrames - first.droppedFrames;
  final shown = switch ((first.renderedFrames, last.renderedFrames)) {
    (final from?, final to?) => (to - from).toDouble(),
    // The driver doesn't say. The film has 24 a second.
    _ => 24 * passed - dropped,
  };
  return (shown: shown / passed, dropped: dropped, memory: memory);
}

/// How many MB more there are at the end than at the lowest in the first half: on
/// Windows the first signs take some 200 MB that are given back.
double grownBy(List<int> memory) {
  final lowest = memory.take(memory.length ~/ 2).reduce(min);
  return (memory.last - lowest) / (1 << 20);
}

/// Shows the film's signs, or takes them away.
Future<void> showSigns(Trial it, {required bool on}) => it.player.selectTrack(
  on
      ? it.track(TrackType.text, (_) => true).ref
      : const TrackRef.off(TrackType.text),
);

/// Plays [film], a path, in [pairs] of runs: with its signs and without, and the
/// other way round the next time. Each run is told, and what went wrong.
Future<void> playByTurns(
  NewPlayer newPlayer, {
  required String film,
  required int pairs,
  required Duration atMost,
  required void Function(Map<String, Object> run) tell,
  int seconds = 40,
}) async {
  final clock = Stopwatch()..start();
  for (var pair = 1; pair <= pairs && clock.elapsed < atMost; pair++) {
    final it = Trial(newPlayer);
    try {
      await it.player.open(LocalSource(Uri.file(film)), budget: longBudget);
      await it.untilAt(0);
      for (final on in pair.isOdd ? [true, false] : [false, true]) {
        await showSigns(it, on: on);
        await it.playsOn(10);
        it.forget();
        final played = await playAndCount(it, seconds: seconds);
        tell({
          'pair': pair,
          'signs': on,
          'shown': played.shown,
          'dropped': played.dropped,
          'grown': grownBy(played.memory),
          'stood': it.stoodFor,
          'failures': it.failures.length,
        });
      }
    } on Object catch (error) {
      tell({'pair': pair, 'error': '$error', 'before': '$it'});
    } finally {
      await it.end();
    }
  }
}
