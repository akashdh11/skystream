import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';

/// mpv's reader, as far as the gauge sees it.
class Reader {
  Reader({
    this.isLive = false,
    bool opens = true,
    bool crowded = false,
    double line = 8,
  }) {
    learn(line);
    gauge.restart(now, opens: opens, crowded: crowded);
  }

  final bool isLive;
  final LineSpeed line = LineSpeed();
  late final LineGauge gauge = LineGauge(line);

  int now = 1000 * 1000000;
  double _until = 300;
  double _bytes = 0;
  double _rate = 0;

  double get mbit => line.bitsPerSecond / 1e6;

  /// The film is opened again.
  void reopens() {
    _bytes = 0;
    gauge.restart(now, opens: true);
  }

  /// The line has always carried [mbit].
  void learn(double mbit) {
    for (var second = 0; second < 16; second++) {
      line.learn((mbit * 1e6).round());
    }
  }

  /// For [seconds], [film] seconds of the film and [megabytes] come evenly.
  /// [rate] is what mpv says of the line, in Mbit/s; it keeps its last word.
  void loads(
    double seconds, {
    double? rate,
    double film = 0,
    double megabytes = 0,
    bool waits = false,
    Loading loading = Loading.runs,
  }) {
    _rate = rate ?? _rate;
    final ticks = (seconds * 4).round();
    for (var tick = 0; tick < ticks; tick++) {
      now += 250000;
      _until += film / ticks;
      _bytes += megabytes * 1e6 / ticks;
      gauge.tick(
        now,
        BufferState(
          loading: loading,
          ahead: const Duration(seconds: 30),
          until: Duration(microseconds: (_until * 1e6).round()),
          bytes: _bytes.round(),
          bytesPerSecond: (_rate * 1e6 / 8).round(),
        ),
        isLive: isLive,
        waits: waits,
      );
    }
  }

  void rests(double seconds) => loads(seconds, loading: Loading.rests);

  /// mpv has measured the line, in Mbit/s, for the [number]th time.
  void measured(int number, double mbit) {
    now += 250000;
    gauge.tick(
      now,
      BufferState(
        loading: Loading.rests,
        ahead: const Duration(seconds: 5),
        until: Duration(microseconds: (_until * 1e6).round()),
        bytes: _bytes.round(),
        bytesPerSecond: 0,
        lineRate: (number: number, bytesPerSecond: (mbit * 1e6 / 8).round()),
      ),
      isLive: isLive,
      waits: false,
    );
  }
}

void main() {
  test('until something was loaded it counts on 8 Mbit/s', () {
    expect(LineSpeed().bitsPerSecond, 8000000);
  });

  test('it is the mean of the last sixteen seconds of loading', () {
    final line = LineSpeed();
    for (var second = 1; second <= 8; second++) {
      line.learn(2000000);
    }
    expect(line.bitsPerSecond, 5000000);
    for (var second = 1; second <= 8; second++) {
      line.learn(2000000);
    }
    expect(line.bitsPerSecond, 2000000);
  });

  test(
    'what was measured is told without the guess, from three seconds on',
    () {
      final line = LineSpeed()
        ..learn(20000000)
        ..learn(40000000);
      expect(line.isKnown, isTrue);
      expect(line.measured, isNull);
      expect(line.measuredFor(2), 30000000);
      line.learn(60000000);
      expect(line.measured, 40000000);
      expect(line.bitsPerSecond, lessThan(15000000));
      // A whole load, and what an earlier start of the app has found.
      expect((LineSpeed()..carried(50000000)).measured, 50000000);
      expect((LineSpeed()..recall(50000000)).measured, 50000000);
    },
  );

  test('a line is faster once mpv has measured that three times in a row', () {
    final it = Reader(line: 2);
    // This one is of the film before.
    it.measured(7, 90);
    for (final (number, mbit) in [
      (8, 50.0),
      (9, 2.0),
      (10, 60.0),
      (11, 40.0),
    ]) {
      it.measured(number, mbit);
      // The same is seen at each look until there is a new one.
      it
        ..measured(number, mbit)
        ..measured(number, mbit);
      expect(it.line.bitsPerSecond, 2000000);
    }
    it.measured(12, 45);
    expect(it.line.bitsPerSecond, 40000000);
    // It never says that the line is slow: the server may have had little to send.
    for (var number = 13; number < 20; number++) {
      it.measured(number, 1);
    }
    expect(it.line.bitsPerSecond, 40000000);
  });

  test('a line that has fallen is as slow as it just was, at once', () {
    final line = LineSpeed()..recall(20000000);
    line.fell(3000000);
    expect(line.bitsPerSecond, 3000000);
    line.fell(4000000);
    expect(line.bitsPerSecond, 3000000);
  });

  test('what the line carried at least raises it, and never lowers it', () {
    final line = LineSpeed()..carried(5000000);
    expect(line.bitsPerSecond, 8000000);
    line.carried(9000000);
    expect(line.bitsPerSecond, 9000000);
  });

  test('however fast the line, mpv can take the number', () {
    expect((LineSpeed()..carried(1 << 40)).bitsPerSecond, 1000000000);
    final line = LineSpeed();
    for (var second = 0; second < 16; second++) {
      line.learn(1 << 40);
    }
    expect(line.bitsPerSecond, 1000000000);
  });

  group('it learns', () {
    test('once a second, from the fourth second on', () {
      final reader = Reader()..loads(3, rate: 24, film: 3);
      expect(reader.mbit, 8);
      reader.loads(0.25, film: 0.25);
      expect(reader.mbit, 9);
      reader.loads(3, film: 3);
      expect(reader.mbit, 12);
    });

    test('also while the film time stands still, as at a cut', () {
      final reader = Reader()..loads(4, rate: 24, megabytes: 1);
      expect(reader.mbit, greaterThan(8));
    });

    test('and while the oldest is thrown out as fast as the rest comes', () {
      final reader = Reader()..loads(4, rate: 24, film: 4);
      expect(reader.mbit, greaterThan(8));
    });

    test('nothing where mpv has no number', () {
      final reader = Reader()..loads(30, rate: 0, film: 30);
      expect(reader.mbit, 8);
    });

    test('nothing while nothing comes, and nothing right behind it', () {
      final reader = Reader()..loads(30, rate: 8, film: 30);
      reader.loads(60, rate: 0.5);
      expect(reader.mbit, 8);
      reader.loads(3, film: 3);
      expect(reader.mbit, 8);
      reader.loads(1, film: 1);
      expect(reader.mbit, lessThan(8));
    });

    test('through the short breaks a slow line takes', () {
      final reader = Reader();
      for (var i = 0; i < 20; i++) {
        reader
          ..loads(1.5, rate: 0.5)
          ..loads(0.25, film: 0.25);
      }
      expect(reader.mbit, 0.5);
    });

    test('nothing while the reader rests, and nothing right behind it', () {
      final reader = Reader()..loads(30, rate: 8, film: 30);
      reader.rests(60);
      reader.loads(3, rate: 0.5, film: 3);
      expect(reader.mbit, 8);
    });

    test('nothing right behind a change of quality', () {
      final reader = Reader()..loads(30, rate: 8, film: 30);
      reader.gauge.restart(reader.now);
      reader.loads(3, rate: 0.5, film: 3);
      expect(reader.mbit, 8);
    });

    test('of a live stream only while the picture waits', () {
      final reader = Reader(isLive: true)..loads(60, rate: 2, film: 60);
      expect(reader.mbit, 8);
      reader.loads(20, film: 20, waits: true);
      expect(reader.mbit, 2);
    });

    test('or once it falls behind the clock', () {
      final reader = Reader(isLive: true)..loads(30, rate: 2, film: 18);
      expect(reader.gauge.fallsBehind, isTrue);
      expect(reader.mbit, 2);
    });

    test('also when the end is now the sound, now the picture', () {
      final reader = Reader(isLive: true);
      for (var second = 0; second < 30; second += 2) {
        reader
          ..loads(1.5, rate: 2, film: 1.2)
          ..loads(0.25, film: -0.3)
          ..loads(0.25, film: 0.3);
      }
      expect(reader.gauge.fallsBehind, isTrue);
      expect(reader.mbit, 2);
    });

    test('but not by a stream that begins anew', () {
      final reader = Reader(isLive: true)
        ..loads(10, rate: 2, film: 10)
        ..loads(0.25, film: -20)
        ..loads(20, film: 20);
      expect(reader.gauge.fallsBehind, isFalse);
      expect(reader.mbit, 8);
    });

    test('not between two of its parts', () {
      final reader = Reader(isLive: true);
      for (var part = 0; part < 10; part++) {
        // One that comes in time, and one that only just does.
        for (final takes in [3.0, 5.25]) {
          reader.loads(takes, rate: 2, film: 6);
          expect(reader.gauge.fallsBehind, isFalse);
          reader.loads(6 - takes);
          expect(reader.gauge.fallsBehind, isFalse);
        }
      }
      expect(reader.mbit, 8);
    });

    test('nor by a clock that goes a little slower than ours', () {
      final reader = Reader(isLive: true)..loads(3600, rate: 2, film: 3565);
      expect(reader.gauge.fallsBehind, isFalse);
      expect(reader.mbit, 8);
    });

    test('nor while other qualities load beside it', () {
      final reader = Reader(isLive: true, crowded: true)
        ..loads(30, rate: 2, film: 18, megabytes: 4);
      expect(reader.gauge.fallsBehind, isFalse);
    });
  });

  group('while other qualities load beside it', () {
    test('a low rate says nothing', () {
      final reader = Reader(crowded: true)
        ..loads(20, rate: 1.6, film: 20, megabytes: 8.25);
      expect(reader.gauge.isCrowded, isTrue);
      expect(reader.mbit, 8);
      reader.loads(1, film: 1, megabytes: 0.25);
      expect(reader.gauge.isCrowded, isFalse);
      reader.loads(20, film: 20, megabytes: 4);
      expect(reader.mbit, 1.6);
    });

    test('a high one does', () {
      final reader = Reader(crowded: true)
        ..loads(20, rate: 16, film: 20, megabytes: 1);
      expect(reader.gauge.isCrowded, isTrue);
      expect(reader.mbit, 16);
    });

    test('until they turn out not to', () {
      final reader = Reader(crowded: true);
      reader.gauge.alone();
      reader.loads(20, rate: 1.6, film: 20, megabytes: 1);
      expect(reader.mbit, 1.6);
    });

    test('or are broken off', () {
      final reader = Reader(crowded: true);
      reader.gauge.restart(reader.now);
      expect(reader.gauge.isCrowded, isFalse);
    });
  });

  group('a load that is over in no time shows a fast line', () {
    test('right after an open', () {
      final reader = Reader()
        ..loads(1, film: 10, megabytes: 2.5)
        ..rests(1);
      // 20 Mbit in at most 1.25 s.
      expect(reader.mbit, 16);

      // And again with the next open, from its first bytes on.
      reader
        ..reopens()
        ..loads(0.25, film: 10, megabytes: 2)
        ..rests(0.25);
      expect(reader.mbit, 32);
    });

    test('and when it holds all of a short film', () {
      final reader = Reader()
        ..loads(1, film: 10, megabytes: 2.5)
        ..loads(0.25, loading: Loading.done);
      expect(reader.mbit, 16);
    });

    test('also if the oldest is thrown out meanwhile', () {
      final reader = Reader()
        ..loads(0.5, film: 5, megabytes: 2.5)
        ..loads(0.5, film: 5, megabytes: -1)
        ..rests(0.25);
      expect(reader.mbit, 16);
    });

    test('at the live edge', () {
      final reader = Reader(isLive: true)..loads(0.5, film: 6, megabytes: 1);
      expect(reader.mbit, 8);
      reader.loads(0.75);
      expect(reader.mbit, 8);
      reader.loads(0.25);
      expect(reader.mbit, 16);
      // And with each piece that is made.
      reader.loads(4);
      reader
        ..loads(0.5, film: 6, megabytes: 2)
        ..loads(1);
      expect(reader.mbit, 32);
    });

    test('but not when a film only has a break', () {
      final reader = Reader()
        ..loads(0.5, film: 6, megabytes: 1)
        ..loads(1.5);
      expect(reader.mbit, 8);
    });

    test('not counting what may have come before', () {
      for (final reader in [
        // After a rest,
        Reader()
          ..loads(1, film: 1, megabytes: 0.1)
          ..rests(60),
        // and after a change of quality.
        Reader(opens: false),
      ]) {
        reader
          ..loads(0.25, film: 1, megabytes: 10)
          ..loads(0.25, film: 20, megabytes: 10)
          ..rests(60);
        expect(reader.mbit, 8);
        reader
          ..loads(0.25, film: 1, megabytes: 10)
          ..loads(0.25, film: 20, megabytes: 10)
          ..loads(1, film: 2, megabytes: 6)
          ..rests(0.25);
        // The 48 Mbit behind the first twenty seconds, in 1.75.
        expect(reader.mbit, closeTo(48 / 1.75, 0.1));
      }
    });

    test('a slow start does not lower it', () {
      final reader = Reader()
        ..loads(2, film: 2, megabytes: 0.1)
        ..rests(1);
      expect(reader.mbit, 8);
    });

    test('one of more than sixteen seconds does not, its beginning is too '
        'old', () {
      final short = Reader()
        ..loads(15.75, rate: 0, film: 60, megabytes: 64)
        ..rests(0.25);
      expect(short.mbit, 32);
      final long = Reader()
        ..loads(16, rate: 0, film: 60, megabytes: 64)
        ..rests(0.25);
      expect(long.mbit, 8);
    });

    test('nor does what was loaded before', () {
      final reader = Reader()
        ..loads(1, film: 1, megabytes: 1)
        ..rests(1);
      expect(reader.mbit, 8);
      reader
        ..loads(20, rate: 8, film: 40, megabytes: 20)
        ..reopens()
        ..loads(1, film: 10, megabytes: 1)
        ..rests(1);
      expect(reader.mbit, 8, reason: 'before the stream was opened again');
    });

    test('and one without any time to it says nothing', () {
      final reader = Reader()
        ..loads(1, film: 1, megabytes: 1)
        ..reopens();
      reader.gauge.tick(
        reader.now,
        const BufferState(
          loading: Loading.rests,
          ahead: Duration(seconds: 30),
          until: Duration(seconds: 30),
          bytes: 1000000,
          bytesPerSecond: 0,
        ),
        isLive: false,
        waits: false,
      );
      expect(reader.mbit, 8);
    });
  });

  test('the line is down after two seconds in which nothing came', () {
    final reader = Reader()..loads(10, rate: 8, film: 10);
    expect(reader.gauge.isDown(reader.now), isFalse);
    reader.loads(1.75);
    expect(reader.gauge.isDown(reader.now), isFalse);
    reader.loads(0.25);
    expect(reader.gauge.isDown(reader.now), isTrue);
    reader.loads(0.25, film: 0.25);
    expect(reader.gauge.isDown(reader.now), isFalse);
    reader.rests(60);
    expect(reader.gauge.isDown(reader.now), isFalse);

    reader.loads(60);
    expect(reader.gauge.isDown(reader.now), isTrue);
    reader.reopens();
    expect(reader.gauge.isDown(reader.now), isFalse, reason: 'who knows');
    reader.loads(2);
    expect(reader.gauge.isDown(reader.now), isFalse);
    reader.loads(0.25);
    expect(reader.gauge.isDown(reader.now), isTrue);
  });
}
