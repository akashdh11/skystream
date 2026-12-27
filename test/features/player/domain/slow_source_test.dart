import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/slow_source.dart';

const _step = Duration(milliseconds: 500);
const _mbit = 1000 * 1000;

void main() {
  group('a source comes too slowly', () {
    late SlowSourceWatch watch;
    late int asked;

    /// Up to where the film is there.
    late Duration reach;
    setUp(() {
      watch = SlowSourceWatch();
      asked = 0;
      reach = Duration.zero;
    });

    /// [seconds] in which the film plays, or [waits] for more, of which a little
    /// [comes] then. The first moment at which that says that the source is too
    /// slow, counted from here.
    double? goOn(
      num seconds, {
      bool waits = false,
      bool paused = false,
      bool dry = true,
      bool comes = false,
      bool loads = true,
      int? line,
      int? film,
    }) {
      for (var at = Duration.zero; at < _seconds(seconds); at += _step) {
        if (!waits && !paused) reach += _step;
        if (waits && comes) reach += _step ~/ 10;
        final isSlow = watch.reported(
          since: _step,
          asked: asked,
          paused: paused,
          waits: waits,
          runsDry: waits && dry,
          reach: reach,
          loads: loads,
          lineBits: line,
          filmBits: film,
        );
        if (isSlow) return (at + _step).inMilliseconds / 1000;
      }
      return null;
    }

    /// Plays for [plays] and then waits for [waits], in seconds.
    double? oneWait({
      num plays = 60,
      num waits = 3,
      bool dry = true,
      int? line,
      int? film,
    }) {
      expect(goOn(plays, line: line, film: film), isNull);
      return goOn(waits, waits: true, dry: dry, line: line, film: film);
    }

    test('at the third wait within five minutes, and no sooner', () {
      expect(oneWait(), isNull);
      expect(oneWait(), isNull);
      expect(oneWait(), .5);
    });

    test('and not where the first of the three is longer ago', () {
      expect(oneWait(), isNull);
      expect(oneWait(plays: 150), isNull);
      expect(oneWait(plays: 160), isNull);
      // The last three are close together again.
      expect(oneWait(plays: 60), .5);
    });

    test('a film that waits for as long as it likes has waited once', () {
      expect(oneWait(waits: 120), isNull);
    });

    test('a film that goes on for a moment only is still in the same wait', () {
      expect(oneWait(), isNull);
      for (var i = 0; i < 6; i++) {
        expect(oneWait(plays: 2, waits: 1), isNull);
      }
      expect(oneWait(), isNull);
      expect(oneWait(), .5);
    });

    group('a film that stands for half a minute in all', () {
      /// The film gets so little that it goes on for a second and stands for
      /// nine. For how long it has stood when that says it.
      double? crawls({
        int times = 20,
        bool dry = true,
        bool comes = true,
        int? line,
        int? film,
      }) {
        for (var i = 0; i < times; i++) {
          expect(goOn(1, line: line, film: film), isNull);
          final at = goOn(
            9,
            waits: true,
            dry: dry,
            comes: comes,
            line: line,
            film: film,
          );
          if (at != null) return i * 9 + at;
        }
        return null;
      }

      // Past what a film may take to settle.
      setUp(() => goOn(10));

      test(
        'has a source that is too slow, though it never got out of its first '
        'wait',
        () {
          expect(crawls(line: _mbit ~/ 2, film: 5 * _mbit), 30);
          watch.startOver();
          goOn(10);
          expect(crawls(), 30, reason: 'the same without the figures');
        },
      );

      test('also where that is one wait', () {
        expect(goOn(60, waits: true, comes: true), 30);
      });

      test(
        'and not where the line gives enough: it is something else then',
        () {
          expect(crawls(line: 6 * _mbit, film: 5 * _mbit), isNull);
        },
      );

      test('nor where nothing comes in: a silent server is recovery\'s', () {
        expect(goOn(120, waits: true, line: 0, film: 5 * _mbit), isNull);
        watch.startOver();
        goOn(10);
        expect(goOn(120, waits: true), isNull);
      });

      test('nor without the figures where it did not run dry', () {
        expect(crawls(dry: false), isNull);
      });

      test('nor after one dip of twenty seconds', () {
        const film = 5 * _mbit;
        goOn(60, line: 8 * _mbit, film: film);
        expect(goOn(20, waits: true, line: _mbit, film: film), isNull);
        expect(goOn(280, line: 8 * _mbit, film: film), isNull);
        // That is more than five minutes ago, and forgotten.
        goOn(20, line: 8 * _mbit, film: film);
        expect(goOn(20, waits: true, line: _mbit, film: film), isNull);
      });

      test('what it stands after a jump does not count, and what comes later '
          'does', () {
        expect(goOn(20, waits: true, comes: true), isNull);
        asked++;
        expect(goOn(50, waits: true, comes: true), isNull);
        // 20 s from before the jump, and the first ten of these.
        goOn(1);
        expect(goOn(60, waits: true, comes: true), 10);
      });

      test('right after a jump it counts from the first standstill that began '
          'ten seconds later', () {
        goOn(60);
        asked++;
        // 9 s of the jump's own. The next begins after its ten seconds.
        expect(goOn(9, waits: true, comes: true), isNull);
        expect(crawls(), 30);
      });

      test('the same after a pause and after a return', () {
        for (final stop in [
          () => goOn(5, paused: true),
          () => watch.interrupted(),
        ]) {
          watch.startOver();
          goOn(60);
          stop();
          expect(goOn(50, waits: true, comes: true), isNull);
        }
      });
    });

    group('a wait counts for nothing', () {
      // Two that count, so that the next would be the third.
      setUp(() {
        oneWait();
        oneWait();
      });

      test('within ten seconds after a jump or another pick', () {
        goOn(60);
        asked++;
        expect(goOn(3, waits: true), isNull, reason: 'the wait of the jump');
        expect(oneWait(plays: 6), isNull, reason: 'one right after it');
        expect(oneWait(plays: 10), .5);
      });

      test('within ten seconds after a pause, however long that was', () {
        goOn(60);
        goOn(45, paused: true);
        expect(oneWait(plays: 9), isNull);
        expect(oneWait(plays: 10), .5);
      });

      test('within ten seconds after a return, or after anything else that '
          'nobody can hold against the source', () {
        goOn(60);
        watch.interrupted();
        expect(oneWait(plays: 9), isNull);
        expect(oneWait(plays: 10), .5);
      });

      test('where it began before that', () {
        goOn(60);
        asked++;
        // The film was still on its way there.
        expect(goOn(40, waits: true), isNull);
      });
    });

    test('nor one of the first ten seconds of a source', () {
      expect(oneWait(plays: 9), isNull);
      expect(oneWait(), isNull);
      expect(oneWait(), isNull);
      expect(oneWait(), .5);
    });

    test('the waits before the same source opens again count', () {
      oneWait();
      // The third is so long that recovery opens the source again.
      oneWait(waits: 60);
      watch.interrupted();
      expect(oneWait(plays: 5), isNull);
      expect(oneWait(), .5);
    });

    test('another source is judged by itself', () {
      oneWait();
      oneWait();
      watch.startOver();
      expect(oneWait(), isNull);
      expect(oneWait(), isNull);
      expect(oneWait(), .5);
    });

    group('by the figures of the engine', () {
      const film = 8 * _mbit;

      test('where less came than the film needs', () {
        expect(oneWait(line: 5 * _mbit, film: film), isNull);
        expect(oneWait(line: 5 * _mbit, film: film), isNull);
        expect(oneWait(line: 5 * _mbit, film: film), .5);
        expect(watch.lineBits, 5 * _mbit);
      });

      test('and not where it gives enough: it is something else then', () {
        for (var i = 0; i < 6; i++) {
          expect(oneWait(line: 9 * _mbit, film: film), isNull);
        }
      });

      test('a moment without anything is no slow line', () {
        for (var i = 0; i < 2; i++) {
          expect(oneWait(line: 10 * _mbit, film: film), isNull);
        }
        expect(goOn(60, line: 10 * _mbit, film: film), isNull);
        // 10 for 20 s less the wait, and nothing for the wait, is under 8 once
        // that has lasted for more than four seconds.
        expect(goOn(10, waits: true, line: 0, film: film), 4.5);
      });

      test('what the engine says while it rests says nothing of the line', () {
        for (var i = 0; i < 2; i++) {
          expect(oneWait(line: 9 * _mbit, film: film), isNull);
        }
        // It has all it can hold, and fetches nothing.
        expect(goOn(120, loads: false, line: 0, film: film), isNull);
        expect(goOn(3, waits: true, line: 9 * _mbit, film: film), isNull);
      });

      test('not before it has loaded for twenty seconds', () {
        for (var i = 0; i < 2; i++) {
          goOn(60, loads: false);
          goOn(3, waits: true, line: _mbit, film: film);
        }
        goOn(60, loads: false);
        // 6 s of the two before, and 14 of this one.
        expect(goOn(30, waits: true, line: _mbit, film: film), 14);
      });

      test('also where it leaves them out for a moment', () {
        expect(oneWait(line: 9 * _mbit, film: film), isNull);
        for (var i = 0; i < 5; i++) {
          // It ran dry each time, but the line gives enough.
          expect(oneWait(), isNull);
        }
      });

      test('and with one figure alone by the waits', () {
        for (final (line, bits) in [(5 * _mbit, null), (null, film)]) {
          watch = SlowSourceWatch();
          expect(oneWait(line: line, film: bits), isNull);
          expect(oneWait(line: line, film: bits), isNull);
          expect(oneWait(line: line, film: bits), .5);
        }
      });
    });

    test('without the figures only where the film ran dry each time', () {
      expect(oneWait(), isNull);
      expect(oneWait(dry: false), isNull);
      expect(oneWait(), isNull);
      expect(oneWait(), isNull, reason: 'one of the last three was no dry one');
      expect(oneWait(), .5);
      expect(watch.lineBits, isNull);
    });
  });

  group('what is done about it', () {
    late SlowSourcePolicy policy;
    setUp(() => policy = SlowSourcePolicy());

    SlowSourceStep next(
      List<SlowSourceRow> rows, {
      int source = 0,
      bool changesByItself = false,
      bool isAtLowest = false,
      bool picked = false,
      int? line,
      bool goes = true,
    }) {
      final step = policy.next(
        source: source,
        rows: rows,
        changesByItself: changesByItself,
        isAtLowest: isAtLowest,
        isPicked: picked,
        lineBits: line,
      );
      if (goes && step is SlowSourceChanges) policy.went(step);
      return step;
    }

    SlowSourceRow row(
      int? lines, {
      String host = 'a.test',
      int? needs,
      bool usable = true,
      bool alike = true,
      bool torrent = false,
      bool stream = false,
    }) => SlowSourceRow(
      lines: lines,
      host: host,
      needs: needs,
      usable: usable,
      speaksAlike: alike,
      isTorrent: torrent,
      isStream: stream,
    );

    test('nothing where the engine changes the quality by itself', () {
      expect(
        next([row(1080), row(720)], changesByItself: true),
        const SlowSourceStays(),
      );
    });

    group('a stream whose smallest quality comes too slowly', () {
      SlowSourceStep lowest(List<SlowSourceRow> rows, {bool picked = false}) =>
          next(rows, changesByItself: true, isAtLowest: true, picked: picked);

      test(
        'goes on in the next stream from another host, and in no file, which '
        'needs more',
        () {
          expect(
            lowest([
              row(240, stream: true),
              row(720),
              row(720, host: 'b.test'),
              row(1080, stream: true),
              row(1080, host: 'b.test', stream: true, usable: false),
              row(1080, host: 'c.test', stream: true),
            ]),
            const SlowSourceChanges(5, isSmaller: false),
          );
        },
      );

      test(
        'says where the others are when there is no such one, and where it was '
        'picked',
        () {
          final files = [row(240, stream: true), row(720, host: 'b.test')];
          expect(lowest(files), const SlowSourceOffers());
          expect(lowest(files), const SlowSourceStays());
          policy = SlowSourcePolicy();
          final streams = [
            row(240, stream: true),
            row(1080, host: 'b.test', stream: true),
          ];
          expect(lowest(streams, picked: true), const SlowSourceOffers());
        },
      );

      test('is gone back to where the other one has a single quality, and comes too '
          'slowly as well', () {
        final rows = [
          row(360, stream: true),
          row(1080, host: 'b.test', stream: true),
          row(720, host: 'c.test'),
        ];
        expect(lowest(rows), const SlowSourceChanges(1, isSmaller: false));
        expect(
          next(rows, source: 1),
          const SlowSourceChanges(0, isSmaller: true),
        );
        // And there it stays.
        expect(lowest(rows), const SlowSourceOffers());
        expect(lowest(rows), const SlowSourceStays());
      });

      test('is not gone back to where it has failed meanwhile, or the other one has '
          'small ones too', () {
        SlowSourceStep after({bool usable = true, bool isAtLowest = false}) {
          policy = SlowSourcePolicy();
          final rows = [
            row(360, stream: true),
            row(1080, host: 'b.test', stream: true),
            row(720, host: 'c.test'),
            row(720, host: 'd.test', stream: true),
          ];
          lowest(rows);
          rows[0] = row(360, stream: true, usable: usable);
          return next(
            rows,
            source: 1,
            changesByItself: isAtLowest,
            isAtLowest: isAtLowest,
          );
        }

        expect(
          after(usable: false),
          const SlowSourceChanges(2, isSmaller: true),
        );
        expect(
          after(isAtLowest: true),
          const SlowSourceChanges(3, isSmaller: false),
        );
      });

      test(
        'goes to one that says nothing of its height, and to none that calls '
        'itself smaller than 480p',
        () {
          expect(
            lowest([
              row(240, stream: true),
              row(360, host: 'b.test', stream: true),
              row(null, host: 'c.test', stream: true),
            ]),
            const SlowSourceChanges(2, isSmaller: false),
          );
        },
      );
    });

    test('a change that did not come about counts for nothing', () {
      final rows = [row(2160), row(1440), row(1080), row(720)];
      for (var i = 0; i < 5; i++) {
        expect(
          next(rows, goes: false),
          const SlowSourceChanges(1, isSmaller: true),
        );
      }
      // Nothing was there.
      rows[1] = row(1440, usable: false);
      expect(next(rows), const SlowSourceChanges(2, isSmaller: true));
    });

    group('nobody has picked the source:', () {
      test('the next in the list that is smaller', () {
        expect(
          next([row(2160), row(1080), row(720)]),
          const SlowSourceChanges(1, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        // The list goes by the quality that the viewer wants.
        expect(
          next([row(720), row(1080), row(480)], source: 1),
          const SlowSourceChanges(2, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        expect(
          next([row(480), row(720), row(1080)], source: 2),
          const SlowSourceChanges(0, isSmaller: true),
        );
      });

      test('one that is known to fit the line before one of which nobody '
          'knows', () {
        expect(
          next([
            row(2160),
            row(1080),
            row(720, needs: 3 * _mbit),
          ], line: 5 * _mbit),
          const SlowSourceChanges(2, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        // Nobody knows the line either.
        expect(
          next([row(2160), row(1080), row(720, needs: 3 * _mbit)]),
          const SlowSourceChanges(1, isSmaller: true),
        );
      });

      test('one that needs more than 70 % of the line only from another host, '
          'after all the others that are smaller', () {
        final rows = [
          row(2160),
          row(1440, needs: 9 * _mbit),
          row(1080, host: 'b.test', needs: 9 * _mbit),
          row(2160, host: 'c.test'),
        ];
        expect(
          next(rows, line: 10 * _mbit),
          const SlowSourceChanges(2, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        expect(
          next([...rows, row(480)], line: 10 * _mbit),
          const SlowSourceChanges(4, isSmaller: true),
        );
      });

      test('never one that needs more than 70 % of the line of its host', () {
        List<SlowSourceRow> rows(int needs) => [
          row(2160),
          row(1080, needs: needs),
          row(720),
        ];
        expect(
          next(rows(7 * _mbit), line: 10 * _mbit),
          const SlowSourceChanges(1, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        expect(
          next(rows(7 * _mbit + 1), line: 10 * _mbit),
          const SlowSourceChanges(2, isSmaller: true),
        );
      });

      test('where nobody has measured the line, never one that needs more than '
          '70 % of what the slow one needs, but from another host as the last of '
          'the smaller ones', () {
        List<SlowSourceRow> rows(int needs, {String host = 'a.test'}) => [
          row(2160, needs: 10 * _mbit),
          row(1080, host: host, needs: needs),
          row(720),
        ];
        expect(
          next(rows(7 * _mbit)),
          const SlowSourceChanges(1, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        for (final host in ['a.test', 'b.test']) {
          expect(
            next(rows(16 * _mbit, host: host)),
            const SlowSourceChanges(2, isSmaller: true),
          );
          policy = SlowSourcePolicy();
        }
        // With nothing else there is, that host may be quicker.
        expect(
          next(rows(16 * _mbit, host: 'b.test').take(2).toList()),
          const SlowSourceChanges(1, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        expect(
          next(rows(16 * _mbit).take(2).toList()),
          const SlowSourceOffers(),
        );
      });

      test('never one that names another language, but it is among those that '
          'are offered', () {
        expect(
          next([row(1080), row(720, alike: false), row(480)]),
          const SlowSourceChanges(2, isSmaller: true),
        );
        policy = SlowSourcePolicy();
        expect(
          next([
            row(1080),
            row(720, alike: false),
            row(1080, host: 'b.test', alike: false),
          ]),
          const SlowSourceOffers(),
        );
      });

      test(
        'never under 480p, nor one of which nobody knows how tall it is',
        () {
          expect(
            next([row(720), row(360), row(null), row(480)]),
            const SlowSourceChanges(3, isSmaller: true),
          );
          policy = SlowSourcePolicy();
          expect(
            next([row(720), row(360), row(null)]),
            const SlowSourceOffers(),
          );
        },
      );

      test('a few lines more or less are the same height', () {
        expect(
          next([row(1088), row(1080), row(1040, host: 'b.test')]),
          const SlowSourceChanges(2, isSmaller: false),
        );
      });

      test('with no smaller one, the same height from another host', () {
        expect(
          next([
            row(1080),
            row(2160, host: 'b.test'),
            row(1080),
            row(1080, host: 'c.test'),
          ]),
          const SlowSourceChanges(3, isSmaller: false),
        );
      });

      test('never one that has failed, or would begin at its start', () {
        expect(
          next([
            row(1080),
            row(720, usable: false),
            row(1080, host: 'b.test', usable: false),
            row(480),
          ]),
          const SlowSourceChanges(3, isSmaller: true),
        );
      });

      test('with neither, the others are offered, once', () {
        final rows = [row(720), row(1080, host: 'b.test')];
        expect(next(rows), const SlowSourceOffers());
        expect(next(rows), const SlowSourceStays());
      });

      test('and nothing is said where there is no other', () {
        expect(next([row(1080)]), const SlowSourceStays());
        expect(
          next([row(1080), row(720, usable: false)]),
          const SlowSourceStays(),
        );
      });

      test('with a picture of which nobody knows the height too', () {
        expect(next([row(null), row(720)]), const SlowSourceOffers());
      });
    });

    group('it was changed before:', () {
      test('a smaller one that is too slow as well stays, and the others are '
          'offered', () {
        final rows = [row(2160), row(1080), row(720)];
        expect(next(rows), const SlowSourceChanges(1, isSmaller: true));
        expect(next(rows, source: 1), const SlowSourceOffers());
        expect(next(rows, source: 1), const SlowSourceStays());
      });

      test('twice in one film at the most, and never back to one that was too '
          'slow', () {
        final rows = [
          for (final host in ['a.test', 'b.test', 'c.test', 'd.test'])
            row(1080, host: host),
        ];
        expect(next(rows), const SlowSourceChanges(1, isSmaller: false));
        expect(
          next(rows, source: 1),
          const SlowSourceChanges(2, isSmaller: false),
        );
        expect(next(rows, source: 2), const SlowSourceOffers());

        policy = SlowSourcePolicy();
        final two = rows.take(2).toList();
        expect(next(two), const SlowSourceChanges(1, isSmaller: false));
        expect(next(two, source: 1), const SlowSourceOffers());
      });

      test('another film begins anew', () {
        final rows = [row(1080), row(720)];
        expect(next(rows), const SlowSourceChanges(1, isSmaller: true));
        policy.startOver();
        expect(next(rows), const SlowSourceChanges(1, isSmaller: true));
      });
    });

    test('the viewer has picked it: nothing changes, and the others are '
        'offered once for each source', () {
      final rows = [row(1080), row(720), row(480)];
      expect(next(rows, picked: true), const SlowSourceOffers());
      expect(next(rows, picked: true), const SlowSourceStays());
      expect(next(rows, source: 1, picked: true), const SlowSourceOffers());
      // The next that opens by itself is nobody's pick.
      expect(
        next(rows, source: 1),
        const SlowSourceChanges(2, isSmaller: true),
      );
    });

    test('a torrent stays, for more peers may come, and the others are '
        'offered', () {
      final rows = [row(1080, torrent: true), row(720)];
      expect(next(rows), const SlowSourceOffers());
      expect(next(rows), const SlowSourceStays());
    });

    test('nobody gets a torrent without having asked for one, but it is among '
        'those that are offered', () {
      expect(
        next([row(1080), row(720, torrent: true), row(480)]),
        const SlowSourceChanges(2, isSmaller: true),
      );
      policy = SlowSourcePolicy();
      expect(
        next([row(1080), row(720, torrent: true)]),
        const SlowSourceOffers(),
      );
    });
  });
}

Duration _seconds(num seconds) =>
    Duration(milliseconds: (seconds * 1000).round());
