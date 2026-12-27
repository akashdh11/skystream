import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/host_memory.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// How a film plays from servers that behave as those of the web do, with the
/// app's budget and nobody who opens it again: a table with the same rows for
/// every engine. The switches in the address are the test server's
/// (`tool/qoe/README.md`, "The servers a film meets").
///
/// Each leaves a line that begins with `HOST`: how long the first picture took,
/// where the film stood and for how long, and how long each jump took.
final hosts = [
  for (final host in _hosts)
    Check(host.name, minutes: 5, (it) async {
      final film = host.is4k ? 'big4k.mp4' : 'prog.mkv';
      // An hour of it. Each has an address of its own, so that the server counts
      // anew.
      final switches = [
        host.is4k ? 'long=20' : 'long=6',
        if (host.switches.isNotEmpty) host.switches,
        'id=${host.name.hashCode.toRadixString(16)}-$pid',
      ];
      final time = Stopwatch()..start();
      double seconds() => time.elapsedMilliseconds / 1000;
      await it.open('/as/${switches.join(',')}/$film', budget: _appsBudget());
      bool isOver() => it.now.state == PlaybackState.failed;
      await it.until(
        'it plays',
        () => it.now.clock.playing || isOver(),
        atMost: 60,
      );
      final first = seconds();
      final stands = <String>[];
      final jumps = <String>[];
      final ahead = <int>[];
      final due = [...host.jumps];
      ({double since, int? to})? wait;
      var longest = 0.0;
      while (seconds() - first < host.seconds && !isOver()) {
        await waitFor(20);
        final played = seconds() - first;
        final PlayerSnapshot(:clock, :buffered) = it.now;
        if (played >= ahead.length * 10) {
          ahead.add((buffered - clock.now).inSeconds);
        }
        if (wait case (:final since, :final to)?) {
          final isThere = to == null || (it.position - to).abs() < 4;
          if (!clock.playing || !isThere) continue;
          final took = seconds() - since;
          if (to == null) {
            longest = max(longest, took);
            stands.add(
              '${took.toStringAsFixed(1)} at ${(since - first).round()}',
            );
          } else {
            jumps.add(took.toStringAsFixed(1));
          }
          wait = null;
        } else if (due.isNotEmpty && played >= due.first.$1) {
          final to = (it.position + due.removeAt(0).$2).round();
          wait = (since: seconds(), to: to);
          it.seek(to).ignore();
        } else if (!clock.playing) {
          wait = (since: seconds(), to: null);
        }
      }
      if (wait case (:final since, :final to)?) {
        final stood = (seconds() - since).toStringAsFixed(1);
        (to == null ? stands : jumps).add('$stood and not there');
      }
      final asked = await it.asked();
      final answers = <int, int>{};
      for (final one in asked) {
        answers.update(
          one.status ?? 0,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      // The one who runs it collects these lines.
      // ignore: avoid_print
      print(
        'HOST ${host.name} | ${first.toStringAsFixed(1)} s | '
        '${isOver()
            ? 'LOST at ${(seconds() - first).round()} s'
            : stands.isEmpty
            ? 'no stall'
            : 'stalls of ${stands.join(', ')}'}'
        ' | ${jumps.join(', ')} | ahead each 10 s ${ahead.join(' ')} | '
        'answers $answers | ${it.failures.map((it) => '${it.kind.name}${it.recoverable ? '' : ' (last word)'}').join(', ')}',
      );
      if (host.isDead) {
        expect(it.failures.last.kind, FailureKind.expired);
      } else {
        expect(isOver(), isFalse);
        // On a line that is too slow the last look may fall into a pause that
        // has only just begun. A jump has to be over.
        final hasJustBegun =
            wait != null && wait.to == null && seconds() - wait.since < 5;
        if (!hasJustBegun) expect(wait, isNull);
      }
      return {'first': first, 'stood': longest, 'asked': asked.length};
    }),
];

typedef _Host = ({
  String name,
  String switches,
  bool is4k,
  int seconds,
  List<(int, int)> jumps,
  bool isDead,
});

_Host _host(
  String name,
  String switches, {
  bool is4k = false,
  int seconds = 45,
  List<(int, int)> jumps = const [],
  bool isDead = false,
}) => (
  name: name,
  switches: switches,
  is4k: is4k,
  seconds: seconds,
  jumps: jumps,
  isDead: isDead,
);

/// Three presses right after the start, one far on and one back: after so many
/// seconds, by so many.
const _presses = [(1, 10), (2, 10), (3, 10), (14, 600), (26, -300)];
const _slow = 'ttfb=1000,ramp=0-0.4-2-4.5-9.9-13.6MB';

final _hosts = [
  _host('plain', '', jumps: _presses),
  _host('slow start', _slow, jumps: _presses),
  _host('slow start, 4K', _slow, is4k: true, jumps: _presses),
  _host(
    '403 for 45 s at the fourth jump',
    'refuseafter=5,refusewithin=30,refusesecs=45',
    seconds: 100,
    jumps: const [(5, 600), (8, 600), (11, 600), (14, 600)],
  ),
  _host(
    '403 for 45 s while it loads',
    'cut=20M,refuseafter=4,refusesecs=45',
    seconds: 150,
  ),
  _host(
    'a link that runs out after 40 s',
    'expires=40,expirescut=1',
    seconds: 280,
    isDead: true,
  ),
  _host(
    '403 for 20 s while it loads, 4K',
    'cut=100M,refuseafter=3,refusesecs=20',
    is4k: true,
    seconds: 80,
  ),
  _host(
    '429 for 45 s with Retry-After',
    'cut=20M,refuseafter=4,refusesecs=45,refusestatus=429,retryafter=45',
    seconds: 150,
  ),
  _host(
    '503 for 45 s, 4K',
    'cut=60M,refuseafter=4,refusesecs=45,refusestatus=503',
    is4k: true,
    seconds: 100,
  ),
  _host('cut every 20 MB', 'cut=20M', seconds: 60, jumps: _presses),
  _host(
    'cut every 20 MB with a reset, 4K',
    'cut=20M,cutreset=1',
    is4k: true,
    seconds: 60,
  ),
  _host('silent every 20 MB', 'silent=20M', seconds: 90),
  _host('silent every 20 MB, 4K', 'silent=20M', is4k: true, seconds: 90),
  _host('silent once before the first byte', 'silent=0,silents=1'),
  _host('4 Mbit/s for a film of 4.5', 'connrate=4000', seconds: 180),
  _host('one connection at a time', 'maxconns=1', jumps: _presses),
  _host('a new address at each request', 'redirect=1', jumps: _presses),
  _host('no ranges', 'norange=1'),
  _host('no ranges and no length', 'chunked=1'),
];

/// As the app's `buffer_budget_rule.dart` has it on Windows and Linux.
BufferBudget _appsBudget() {
  const mib = 1 << 20;
  final memory = hostMemory();
  var most = ((memory?.total ?? 8192 * mib) ~/ 16).clamp(48 * mib, 1024 * mib);
  if (memory != null && memory.free < 4 * most) most ~/= 2;
  return BufferBudget(
    maxBytes: min(most, 512 * mib),
    minBuffer: const Duration(seconds: 15),
    maxBuffer: const Duration(seconds: 180),
    startBuffer: const Duration(seconds: 1),
    afterRebuffer: const Duration(seconds: 3),
    backBuffer: const Duration(seconds: 30),
    diskCacheBytes: 0,
  );
}
