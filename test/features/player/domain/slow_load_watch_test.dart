import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/slow_load_watch.dart';

void main() {
  late SlowLoadWatch watch;
  setUp(() => watch = SlowLoadWatch());

  bool report(
    double position, {
    required double ahead,
    Object asked = 0,
    bool paused = false,
    bool stalled = false,
    double duration = 6000,
  }) => watch.reported(
    position: _seconds(position),
    buffered: _seconds(position + ahead),
    duration: _seconds(duration),
    asked: asked,
    paused: paused,
    stalled: stalled,
  );

  /// Plays [seconds] from [from] on, four reports a second, with what [ahead]
  /// says of the seconds played by then. It waits where nothing is ahead. The
  /// position of the first report that says so.
  double? play(
    double seconds, {
    required double Function(double played) ahead,
    double from = 0,
    double step = 0.25,
    double duration = 6000,
  }) {
    for (var played = 0.0; played <= seconds; played += step) {
      final left = ahead(played);
      final runsDry = report(
        from + played,
        ahead: math.max(left, 0),
        stalled: left <= 0,
        duration: duration,
      );
      if (runsDry) return from + played;
    }
    return null;
  }

  /// [rate] seconds of the film come for each that is played, without a break.
  double Function(double) evenly(double start, double rate) =>
      (played) => start + played * (rate - 1);

  /// The same in steps of [length] seconds of the film.
  double Function(double) inSteps(double start, double rate, double length) =>
      (played) =>
          start + (played * rate / length).floorToDouble() * length - played;

  test('a film that loads as fast as it plays never runs dry', () {
    expect(play(60, ahead: evenly(2, 1)), isNull);
    watch.startOver();
    expect(play(60, ahead: evenly(2, 3)), isNull);
    watch.startOver();
    expect(play(60, ahead: evenly(4, 0.95)), isNull);
  });

  test('one that loads at a third of its pace does, once little is ahead', () {
    // From 12 s down to 5.
    expect(play(60, ahead: evenly(12, 0.38)), closeTo(7 / 0.62, 0.3));
  });

  test('how often the engine reports makes no difference', () {
    for (final step in [0.05, 0.25, 1.0]) {
      watch.startOver();
      expect(
        play(60, step: step, ahead: evenly(12, 0.38)),
        closeTo(7 / 0.62, step + 0.1),
        reason: 'every $step s',
      );
    }
  });

  test('nor does an engine that loads in steps', () {
    for (final (length, start) in [(4.0, 4.5), (6.0, 6.5), (10.0, 10.5)]) {
      for (final rate in [1.05, 1.3, 2.0]) {
        watch.startOver();
        expect(
          play(120, ahead: inSteps(start, rate, length)),
          isNull,
          reason: 'steps of $length s, at $rate of its pace',
        );
      }
    }
    watch.startOver();
    // The wait comes first.
    expect(play(60, ahead: inSteps(4.5, 0.5, 4)), isNotNull);
  });

  test('a memory that is full by its bytes is no sign', () {
    // Scenes that need up to a third more or less, twelve seconds each.
    double full(double most, double played) =>
        most * (1 + math.sin(played * math.pi / 12) / 3);
    for (final most in [8.0, 12.0, 14.0]) {
      watch.startOver();
      expect(play(300, ahead: (played) => full(most, played)), isNull);
    }
  });

  test('nor is the end of a rest, when an engine begins to load again', () {
    // It rests from 180 s ahead until 15 are left, takes seven more until the
    // first bytes are there, and then loads twice as fast as it plays.
    double ahead(double played) =>
        played <= 172 ? 180 - played : 8 + (played - 172);
    expect(play(240, ahead: ahead), isNull);
  });

  test('the end of the film stops the buffer, and that is no sign', () {
    expect(play(99, ahead: (played) => 100 - played, duration: 100), isNull);
    watch.startOver();
    // One track ends some seconds before the film does.
    expect(
      play(94, ahead: (played) => math.min(20, 95 - played), duration: 100),
      isNull,
    );
  });

  test('a film whose length nobody knows is judged like any other', () {
    expect(play(60, ahead: evenly(2, 1), duration: 0), isNull);
    watch.startOver();
    expect(
      play(60, ahead: evenly(12, 0.38), duration: 0),
      closeTo(7 / 0.62, 0.3),
    );
  });

  test('where nobody tells how far the buffer reaches only a wait says it', () {
    for (final buffered in [null, Duration.zero]) {
      watch.startOver();
      bool at(double position, {bool stalled = false}) => watch.reported(
        position: _seconds(position),
        buffered: buffered,
        duration: _seconds(6000),
        asked: 0,
        paused: false,
        stalled: stalled,
      );
      expect(at(0, stalled: true), isFalse, reason: 'the wait for its start');
      for (var position = 0.0; position <= 20; position += 0.25) {
        expect(at(position), isFalse);
      }
      expect(at(20, stalled: true), isTrue);
    }
  });

  test('a wait in the middle says it at once', () {
    expect(play(1.5, ahead: evenly(1.5, 0.3)), isNull);
    expect(report(1.5, ahead: 0, stalled: true), isTrue);
  });

  test('also where the position had run on a little too far by then', () {
    expect(play(2.25, ahead: evenly(1.8, 0.3)), isNull);
    expect(report(2, ahead: 0, stalled: true), isTrue);
  });

  test('also after the moment in which it isn\'t called a wait yet', () {
    expect(play(1.5, ahead: evenly(1.5, 0.3)), isNull);
    // The engine has nothing left: neither a pause nor a wait so far.
    expect(report(1.75, ahead: 0), isFalse);
    expect(report(1.75, ahead: 0, stalled: true), isTrue);
  });

  test('the wait for the start says nothing', () {
    expect(report(0, ahead: 0, stalled: true), isFalse);
    expect(report(0, ahead: 0.5), isFalse);
    expect(report(0.5, ahead: 0, stalled: true), isFalse);
  });

  test('nor does the wait for the place of a jump, but the next one does', () {
    expect(play(10, ahead: evenly(9, 1)), isNull);
    expect(report(500, ahead: 0, asked: 1, stalled: true), isFalse);
    expect(report(500, ahead: 1, asked: 1), isFalse);
    expect(report(501.5, ahead: 0, asked: 1, stalled: true), isTrue);
  });

  test(
    'it has begun once it has played on from a place, not by coming to it',
    () {
      expect(watch.hasBegun, isFalse);
      report(0, ahead: 0, stalled: true);
      report(0, ahead: 0.5);
      expect(watch.hasBegun, isFalse);
      report(0.75, ahead: 0);
      expect(watch.hasBegun, isTrue);
      report(500, ahead: 0, asked: 1);
      expect(watch.hasBegun, isFalse, reason: 'it waits at the new place');
      report(500, ahead: 0, asked: 1, stalled: true);
      expect(watch.hasBegun, isFalse);
    },
  );

  test('what was played before a jump isn\'t counted after it', () {
    expect(play(3.75, ahead: evenly(6, 0.5)), isNull);
    expect(report(4, ahead: 4, asked: 1), isFalse);
    expect(report(7.75, ahead: 2.1, asked: 1), isFalse);
    expect(report(8, ahead: 2, asked: 1), isTrue);
  });

  test('a step back that the engine took by itself begins anew', () {
    expect(play(3.75, ahead: evenly(6, 0.5)), isNull);
    expect(report(1, ahead: 5), isFalse);
    expect(report(4.75, ahead: 3.1), isFalse);
    expect(report(5, ahead: 3), isTrue);
  });

  test('a pause begins anew', () {
    expect(play(3.75, ahead: evenly(6, 0.5)), isNull);
    expect(report(3.75, ahead: 4, paused: true), isFalse);
    expect(report(4, ahead: 4), isFalse);
    expect(report(7.75, ahead: 2.1), isFalse);
    expect(report(8, ahead: 2), isTrue);
  });

  test('one good stretch doesn\'t cover for a bad one after it', () {
    expect(play(30, ahead: evenly(2, 1.2)), isNull);
    expect(play(10, from: 30, ahead: evenly(8, 0.3)), closeTo(34.5, 0.5));
  });
}

Duration _seconds(double seconds) =>
    Duration(microseconds: (seconds * 1e6).round());
