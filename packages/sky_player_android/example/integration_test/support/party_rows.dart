// What a watch party asks of an engine, measured: a small change of speed, a
// jump, pause and play, and a film that is opened paused.
//
// It knows the player's contract alone, so every engine's package can have this
// file as it is. What a package brings: the films of `tool/party/mkparty.sh`, and
// an eye for its screen ([PartyEye]).
//
// Each row prints its figures behind "PARTY", and fails where a party would come
// out of step: it takes less than 200 ms for being together (`PartyFollow.near`).
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Reads what the screen shows, past the engine.
abstract interface class PartyEye {
  /// The number in the picture that stands there now. Null for none.
  Future<int?> number();

  /// Where the picture runs at this very moment, and how fast, by the clock that
  /// it is shown by. Null where nobody can tell: then the rows go without.
  ({Duration place, double rate})? clock();
}

/// An engine of its own for a test, on the screen, and disposed after it.
typedef NewEngine = Future<PlayerEngine> Function(WidgetTester tester);

/// [film] gives the address of one of the films: `24`, `60` or `far`. [lands] is
/// how far from its place an engine lets a jump land, to show a picture sooner.
void partyRows({
  required NewEngine newEngine,
  required PlaybackSource Function(String film) film,
  required PartyEye eye,
  Duration lands = _near,
}) {
  Future<_Watch> start(
    WidgetTester tester,
    String name, {
    int at = 10,
    bool plays = true,
  }) async {
    final watch = _Watch(await newEngine(tester), eye, name);
    await watch.open(film(name), at: _second * at, plays: plays);
    if (plays) await watch.runsFor(_second * 2);
    return watch;
  }

  for (final name in ['24', '60']) {
    testWidgets('party: a little faster and slower, film $name', (
      tester,
    ) async {
      final it = await start(tester, name);
      for (final rate in [1.08, 0.92]) {
        final fast = await it.runAt(rate, const Duration(seconds: 10));
        final even = await it.runAt(1, const Duration(seconds: 3));
        it
          ..say('$rate for 10 s', fast)
          ..say('1 again for 3 s', even);
        for (final run in [fast, even]) {
          expect(run.off.abs(), lessThan(_near), reason: '$run');
          expect(run.stood, lessThan(_near), reason: '$run');
          expect(run.states, {PlaybackState.ready});
        }
      }
      await it.engine.pause();
      await it.stands();
      final (shown, told) = (await it.shown(), it.told);
      it.say('told behind it, against the picture', _ms(told - shown));
      expect((told - shown).abs(), lessThan(_near));
    });
  }

  for (final name in ['24', 'far']) {
    testWidgets('party: a jump, film $name', (tester) async {
      final it = await start(tester, name);
      final took = <Duration>[];
      for (final to in _places) {
        final clock = Stopwatch()..start();
        await it.engine.seekTo(to);
        await it.until('it runs from $to on', () => it.runs && it.told >= to);
        await Future<void>.delayed(_second);
        // What it is behind one that had gone there in no time.
        took.add(to + clock.elapsed - it.place);
      }
      it.say('behind after a jump while it plays', _Figures(took));

      await it.engine.pause();
      await it.stands();
      final (until, seen) = (<Duration>[], <Duration>[]);
      final (picture, told) = (<Duration>[], <Duration>[]);
      for (final to in _places.reversed) {
        final clock = Stopwatch()..start();
        await it.engine.seekTo(to);
        await it.until(
          'it is at $to',
          () => it.isReady && it.told >= to - _second,
        );
        until.add(clock.elapsed);
        await it.shows(to, within: lands);
        seen.add(clock.elapsed);
        await Future<void>.delayed(_second);
        picture.add(await it.shown() - to);
        told.add(it.told - to);
      }
      it
        ..say('paused: told after', _Figures(until))
        ..say('paused: the picture is there after', _Figures(seen))
        ..say('paused: the picture, against the place', _Figures(picture))
        ..say('paused: told, against the place', _Figures(told));
      for (final off in [...picture, ...told]) {
        expect(off.abs(), lessThanOrEqualTo(lands));
      }
    });
  }

  testWidgets('party: pause and play', (tester) async {
    final it = await start(tester, '24');
    final (toldStands, stands, ranOn) = (
      <Duration>[],
      <Duration>[],
      <Duration>[],
    );
    final (toldRuns, runs, late) = (<Duration>[], <Duration>[], <Duration>[]);
    final wrong = <Duration>[];
    for (var turn = 0; turn < 8; turn++) {
      final from = it.place;
      final clock = Stopwatch()..start();
      unawaited(it.engine.pause());
      await it.both(
        clock,
        told: () => it.isReady && !it.engine.current.clock.playing,
        seen: () => eye.clock()?.rate == 0,
        intoTold: toldStands,
        intoSeen: stands,
      );
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final at = await it.shown();
      ranOn.add(at - from);
      wrong.add(it.told - at);

      final again = Stopwatch()..start();
      unawaited(it.engine.play());
      await it.both(
        again,
        told: () => it.runs,
        // The next picture is due.
        seen: () => (eye.clock()?.place ?? Duration.zero) >= at + _picture,
        intoTold: toldRuns,
        intoSeen: runs,
      );
      await Future<void>.delayed(_second * 2);
      late.add(at + again.elapsed - it.place);
    }
    it
      ..say('pause: told after', _Figures(toldStands))
      ..say('pause: the picture stands after', _Figures(stands))
      ..say('pause: the picture ran on by', _Figures(ranOn))
      ..say('told while it stands, against the picture', _Figures(wrong))
      ..say('play: told after', _Figures(toldRuns))
      ..say('play: the next picture after', _Figures(runs))
      ..say('play: behind the call by', _Figures(late));
    for (final off in wrong) {
      expect(off.abs(), lessThan(_near));
    }
  });

  testWidgets('party: opened paused at a place, then play', (tester) async {
    final (ready, seen) = (<Duration>[], <Duration>[]);
    final (picture, told) = (<Duration>[], <Duration>[]);
    final (runs, late) = (<Duration>[], <Duration>[]);
    late final _Watch it;
    for (final (turn, to) in _places.indexed) {
      if (turn == 0) it = _Watch(await newEngine(tester), eye, 'far');
      final clock = Stopwatch()..start();
      await it.open(film('far'), at: to, plays: false);
      ready.add(clock.elapsed);
      await it.shows(to);
      seen.add(clock.elapsed);
      await Future<void>.delayed(_second);
      final at = await it.shown();
      picture.add(at - to);
      told.add(it.told - to);
      final again = Stopwatch()..start();
      unawaited(it.engine.play());
      await it.until('it runs', () => it.runs && it.place >= at + _picture);
      runs.add(again.elapsed);
      await Future<void>.delayed(_second * 2);
      late.add(at + again.elapsed - it.place);
    }
    it
      ..say('opened paused: told after', _Figures(ready))
      ..say('opened paused: the picture is there after', _Figures(seen))
      ..say('opened paused: the picture, against the place', _Figures(picture))
      ..say('opened paused: told, against the place', _Figures(told))
      ..say('then play: the next picture after', _Figures(runs))
      ..say('then play: behind the call by', _Figures(late));
    for (final off in [...picture, ...told]) {
      expect(off.abs(), lessThan(_near));
    }
  });
}

const _second = Duration(seconds: 1);
const _near = Duration(milliseconds: 200);

/// One picture of a film with 24 a second.
const _picture = Duration(microseconds: 1000000 ~/ 24);

/// None is at a key frame, and each is far from the one before.
const _places = [
  Duration(milliseconds: 57300),
  Duration(milliseconds: 21750),
  Duration(milliseconds: 98900),
  Duration(milliseconds: 44050),
  Duration(milliseconds: 79400),
];

String _ms(Duration time) => '${(time.inMicroseconds / 1000).round()} ms';

/// The middle one of some times, and the one that is furthest from nothing.
final class _Figures {
  _Figures(this.all);

  final List<Duration> all;

  @override
  String toString() {
    if (all.isEmpty) return 'nobody can tell';
    final sorted = [...all]..sort();
    final worst = all.reduce((a, b) => a.abs() > b.abs() ? a : b);
    return '${_ms(sorted[sorted.length ~/ 2])}, at worst ${_ms(worst)}';
  }
}

/// How a film ran at a speed.
final class _Run {
  const _Run({
    required this.off,
    required this.toldOff,
    required this.stood,
    required this.toldWrong,
    required this.waited,
    required this.states,
    required this.left,
  });

  /// How much further it came than it should have.
  final Duration off;

  /// The same by what the engine told.
  final Duration toldOff;

  /// The longest that it hardly moved.
  final Duration stood;

  /// The furthest that the told place was from the real one.
  final Duration toldWrong;

  /// How long the engine said that it waits. Whoever is in the party hears that.
  final Duration waited;
  final Set<PlaybackState> states;

  /// The pictures that were left out.
  final int left;

  @override
  String toString() =>
      'came too far by ${_ms(off)} (told: ${_ms(toldOff)}), stood for '
      '${_ms(stood)} at most, told wrong by ${_ms(toldWrong)} at most, waited '
      'for ${_ms(waited)}, '
      '$left pictures left out, ${states.map((it) => it.name).join(', ')}';
}

final class _Watch {
  _Watch(this.engine, this.eye, this.name);

  final PlayerEngine engine;
  final PartyEye eye;
  final String name;

  int get _perSecond => name == '60' ? 60 : 24;

  bool get isReady => engine.current.state == PlaybackState.ready;
  bool get runs => isReady && engine.current.clock.playing;
  Duration get told => engine.current.clock.now;

  /// Where the picture is while it runs. What the engine tells, where nobody else
  /// can say.
  Duration get place => eye.clock()?.place ?? told;

  /// The place of the picture that stands.
  Future<Duration> shown() async {
    final number = await eye.number();
    if (number == null) fail('No picture stands there. $this');
    return Duration(microseconds: 1000000 * number ~/ _perSecond);
  }

  /// Until the picture of [to] stands there.
  Future<void> shows(Duration to, {Duration within = _near}) async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < _second * 30) {
      final number = await eye.number();
      final at = _second * (number ?? -1000) ~/ _perSecond;
      if ((at - to).abs() <= within) return;
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
    fail('The picture of $to never came. $this');
  }

  void say(String what, Object figure) =>
      debugPrint('PARTY ${engine.current.route}, film $name, $what: $figure');

  Future<void> open(
    PlaybackSource source, {
    required Duration at,
    required bool plays,
  }) async {
    await engine.open(
      source,
      start: at,
      autoPlay: plays,
      budget: const BufferBudget(
        maxBytes: 64 << 20,
        minBuffer: Duration(seconds: 15),
        maxBuffer: Duration(seconds: 60),
        startBuffer: _second,
        afterRebuffer: Duration(seconds: 3),
        backBuffer: Duration(seconds: 60),
        diskCacheBytes: 256 << 20,
      ),
    );
    await until(
      'it is open at $at',
      () => isReady && (told - at).abs() < _second * 3 && runs == plays,
    );
  }

  Future<void> until(String what, bool Function() isTrue) async {
    final clock = Stopwatch()..start();
    while (!isTrue()) {
      if (clock.elapsed > _second * 30) fail('Waited until $what. $this');
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
  }

  /// Waits for what the engine tells and for what the eye sees, and notes when
  /// each came.
  Future<void> both(
    Stopwatch clock, {
    required bool Function() told,
    required bool Function() seen,
    required List<Duration> intoTold,
    required List<Duration> intoSeen,
  }) async {
    var (hasTold, hasSeen) = (false, eye.clock() == null);
    await until('it has done as it was told', () {
      if (!hasTold && told()) {
        hasTold = true;
        intoTold.add(clock.elapsed);
      }
      if (!hasSeen && seen()) {
        hasSeen = true;
        intoSeen.add(clock.elapsed);
      }
      return hasTold && hasSeen;
    });
  }

  Future<void> stands() async {
    await until('it stands', () => isReady && !engine.current.clock.playing);
    await Future<void>.delayed(const Duration(milliseconds: 700));
  }

  Future<void> runsFor(Duration time) async {
    await until('it runs', () => runs);
    await Future<void>.delayed(time);
  }

  Future<_Run> runAt(double rate, Duration time) async {
    final dropped = (await engine.stats()).droppedFrames;
    final clock = Stopwatch()..start();
    final (from, toldFrom) = (place, told);
    unawaited(engine.setRate(rate));
    final states = <PlaybackState>{};
    var (last, lastAt, stood, longest) = (from, 0, 0, 0);
    var (wrong, waited) = (Duration.zero, 0);
    while (clock.elapsed < time) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      states.add(engine.current.state);
      final (now, at) = (place, clock.elapsedMicroseconds);
      if (!isReady) waited += at - lastAt;
      final off = told - now;
      if (off.abs() > wrong.abs()) wrong = off;
      final moved = (now - last).inMicroseconds;
      stood = moved < (at - lastAt) / 10 ? stood + at - lastAt : 0;
      longest = max(longest, stood);
      (last, lastAt) = (now, at);
    }
    final should = clock.elapsed * rate;
    final (to, toldTo) = (place, told);
    return _Run(
      off: to - from - should,
      toldOff: toldTo - toldFrom - should,
      stood: Duration(microseconds: longest),
      toldWrong: wrong,
      waited: Duration(microseconds: waited),
      states: states,
      left: (await engine.stats()).droppedFrames - dropped,
    );
  }

  @override
  String toString() =>
      'Film $name: ${engine.current.state.name} at $told, '
      '"${engine.current.route}", the eye: ${eye.clock()}';
}
