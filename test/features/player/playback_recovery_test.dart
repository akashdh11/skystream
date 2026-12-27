import 'package:flutter_test/flutter_test.dart';
import 'package:clock/clock.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;

void main() {
  group('stallActionFor', () {
    StallAction at(
      int seconds, {
      StallAction last = StallAction.none,
      Duration? recoverAfter,
      bool arriving = false,
      bool afterSeek = false,
      int? cameInAgo,
    }) => stallActionFor(
      stalledFor: Duration(seconds: seconds),
      lastAction: last,
      recoverAfter: recoverAfter ?? kStallRecoverAfter,
      arriving: arriving,
      afterSeek: afterSeek,
      cameInAgo: cameInAgo == null ? null : Duration(seconds: cameInAgo),
    );

    test('healthy playback asks for nothing', () {
      expect(at(0), StallAction.none);
      expect(at(3), StallAction.none);
      expect(at(9), StallAction.none);
    });

    // Its own download carries on when the data does, so a stall that ends
    // needs nothing.
    test('a stall is left to the engine until it has lasted too long', () {
      expect(at(10), StallAction.none);
      expect(at(24), StallAction.none);
      expect(at(25), StallAction.recover);
    });

    // The caller ticks once a second.
    test('recovery is asked for once per stall window', () {
      expect(at(30, last: StallAction.recover), StallAction.none);
    });

    test('a stall that "Reconnecting…" stands over recovers in its time', () {
      expect(at(24, last: StallAction.told), StallAction.none);
      expect(at(25, last: StallAction.told), StallAction.recover);
    });

    test('a long freeze escalates at once', () {
      expect(at(600), StallAction.recover);
    });

    test('a torrent gets minutes to seed, not seconds', () {
      expect(at(60, recoverAfter: kTorrentStallRecoverAfter), StallAction.none);
      expect(
        at(181, recoverAfter: kTorrentStallRecoverAfter),
        StallAction.recover,
      );
    });

    group('after a seek, while the film is read through to the place', () {
      final cap = kStallRecoverWhileReadingAfter.inSeconds;

      test('it has minutes', () {
        expect(at(120, afterSeek: true, cameInAgo: 2), StallAction.none);
        expect(at(cap - 1, afterSeek: true, cameInAgo: 2), StallAction.none);
      });

      test('but not for ever', () {
        expect(at(cap, afterSeek: true, cameInAgo: 2), StallAction.recover);
      });

      test('once nothing comes any more the wait counts from there', () {
        expect(at(150, afterSeek: true, cameInAgo: 39), StallAction.none);
        expect(at(150, afterSeek: true, cameInAgo: 40), StallAction.recover);
      });

      test('what came before the seek says nothing', () {
        expect(at(40, afterSeek: true, cameInAgo: 45), StallAction.recover);
      });

      test('a stall without a seek leads through nothing', () {
        expect(at(60, arriving: true, cameInAgo: 1), StallAction.recover);
      });
    });

    // Bytes still arriving mean the source is refilling, not quiet: a 4K
    // remux needs its keyframe run-up and a fresh buffer before it plays again
    // after a seek.
    group('while bytes are still arriving', () {
      test('there is no recovery at the usual deadline', () {
        expect(at(25, arriving: true), StallAction.none);
        expect(at(59, arriving: true), StallAction.none);
      });

      test('but a trickle is still given up on in the end', () {
        expect(
          at(kStallRecoverWhileArrivingAfter.inSeconds, arriving: true),
          StallAction.recover,
        );
      });

      test('a longer deadline of its own still applies', () {
        expect(
          at(60, arriving: true, recoverAfter: kTorrentStallRecoverAfter),
          StallAction.none,
        );
        expect(
          at(181, arriving: true, recoverAfter: kTorrentStallRecoverAfter),
          StallAction.recover,
        );
      });

      test('once they stop, the clock is where it is', () {
        expect(at(30), StallAction.recover);
      });
    });

    // A seek has a keyframe run-up and a fresh buffer to fetch before the
    // picture moves again.
    test('after a seek recovery waits longer', () {
      expect(at(25, afterSeek: true), StallAction.none);
      expect(at(39, afterSeek: true), StallAction.none);
      expect(
        at(kStallRecoverAfterSeek.inSeconds, afterSeek: true),
        StallAction.recover,
      );
      expect(at(41, afterSeek: true, arriving: true), StallAction.none);
    });
  });

  group('nextFailoverIndex', () {
    test('walks forward from the current candidate', () {
      expect(nextFailoverIndex(from: 0, total: 3, tried: {0}), 1);
      expect(nextFailoverIndex(from: 1, total: 3, tried: {0, 1}), 2);
    });

    // The bug this exists for: _start opens the resolver's pick, which is
    // routinely not zero, so a forward-only walk can never reach 0 or 1.
    test('wraps past the end to the candidates before the first pick', () {
      expect(nextFailoverIndex(from: 2, total: 3, tried: {2}), 0);
      expect(nextFailoverIndex(from: 0, total: 3, tried: {2, 0}), 1);
    });

    test('skips candidates already tried', () {
      expect(nextFailoverIndex(from: 1, total: 5, tried: {1, 2, 3}), 4);
    });

    test('gives up once every candidate has had a turn', () {
      expect(nextFailoverIndex(from: 1, total: 3, tried: {0, 1, 2}), isNull);
      expect(nextFailoverIndex(from: 0, total: 1, tried: {0}), isNull);
    });

    test('visits every candidate exactly once and then stops', () {
      const total = 4;
      final tried = <int>{2}; // the resolver's pick, already open
      var current = 2;
      final walk = <int>[];
      while (true) {
        final next = nextFailoverIndex(
          from: current,
          total: total,
          tried: tried,
        );
        if (next == null) break;
        walk.add(next);
        tried.add(next);
        current = next;
      }
      expect(walk, <int>[3, 0, 1]);
    });

    test('an empty candidate list has no next', () {
      expect(
        nextFailoverIndex(from: 0, total: 0, tried: const <int>{}),
        isNull,
      );
    });

    // The reachability check already said these are dead, and a dead source
    // that hangs rather than erroring costs the full stall deadline.
    test('passes over candidates the check found unreachable', () {
      expect(
        nextFailoverIndex(from: 0, total: 4, tried: {0}, unreachable: {1, 2}),
        3,
      );
    });

    // Not dropped: a slow host or one that refuses the probe's requests reads
    // as unreachable and still streams, so it is the last resort, not nothing.
    test('reaches the unreachable ones once nothing else is left', () {
      expect(
        nextFailoverIndex(
          from: 3,
          total: 4,
          tried: {0, 3},
          unreachable: {1, 2},
        ),
        1,
      );
      expect(
        nextFailoverIndex(
          from: 1,
          total: 4,
          tried: {0, 1, 3},
          unreachable: {1, 2},
        ),
        2,
      );
    });

    test('an unreachable candidate that has been tried stays tried', () {
      expect(
        nextFailoverIndex(from: 0, total: 3, tried: {0, 1}, unreachable: {1}),
        2,
      );
      expect(
        nextFailoverIndex(
          from: 2,
          total: 3,
          tried: {0, 1, 2},
          unreachable: {1},
        ),
        isNull,
      );
    });

    // Failing over mid-film resumes where it stopped, and a source whose server
    // ignores byte ranges would start it again from the top.
    test('passes over candidates that cannot seek while there are others', () {
      expect(
        nextFailoverIndex(from: 0, total: 4, tried: {0}, cannotSeek: {1}),
        2,
      );
    });

    test('takes one that cannot seek before one the check found dead', () {
      expect(
        nextFailoverIndex(
          from: 0,
          total: 4,
          tried: {0, 3},
          unreachable: {1},
          cannotSeek: {2},
        ),
        2,
      );
    });
  });

  // Resuming on a source whose server ignores byte ranges plays the film from
  // the top: nothing can jump into it, so the viewer's place is lost.
  group('resumeSourceIndex', () {
    test('keeps the chosen source when it can seek, or nobody knows', () {
      expect(
        resumeSourceIndex(
          preferred: 0,
          total: 3,
          probes: {0: ProbeOutcome.healthy},
        ),
        0,
      );
      expect(
        resumeSourceIndex(
          preferred: 1,
          total: 3,
          probes: const <int, ProbeOutcome>{},
        ),
        1,
      );
    });

    test('moves off one that cannot seek to one found able to', () {
      expect(
        resumeSourceIndex(
          preferred: 0,
          total: 4,
          probes: {
            0: ProbeOutcome.unseekable,
            1: ProbeOutcome.unhealthy,
            2: ProbeOutcome.notVideo,
            3: ProbeOutcome.healthy,
          },
        ),
        3,
      );
    });

    test('stays when none able to seek has been found', () {
      expect(
        resumeSourceIndex(
          preferred: 0,
          total: 3,
          probes: {0: ProbeOutcome.unseekable, 1: ProbeOutcome.trying},
        ),
        0,
      );
    });
  });

  // Where to go when a source being opened turns out unreachable: back to one
  // the check has already vouched for, rather than on down the list.
  group('firstReachableIndex', () {
    test('is the first candidate the check found reachable', () {
      expect(
        firstReachableIndex(
          total: 4,
          probes: {1: ProbeOutcome.healthy, 2: ProbeOutcome.healthy},
          failed: const <int>{},
          except: 3,
        ),
        1,
      );
    });

    test('passes over the one being abandoned and any that failed', () {
      expect(
        firstReachableIndex(
          total: 4,
          probes: {
            0: ProbeOutcome.healthy,
            1: ProbeOutcome.healthy,
            2: ProbeOutcome.healthy,
          },
          failed: const <int>{0},
          except: 1,
        ),
        2,
      );
    });

    test('prefers one that can seek, and still counts one that cannot', () {
      expect(
        firstReachableIndex(
          total: 3,
          probes: {0: ProbeOutcome.unseekable, 1: ProbeOutcome.healthy},
          failed: const <int>{},
          except: 2,
        ),
        1,
      );
      expect(
        firstReachableIndex(
          total: 3,
          probes: {0: ProbeOutcome.unseekable, 1: ProbeOutcome.notVideo},
          failed: const <int>{},
          except: 2,
        ),
        0,
      );
    });

    // A probe still out, or one that got no answer, has vouched for nothing.
    test('is nothing when no candidate has been vouched for', () {
      expect(
        firstReachableIndex(
          total: 3,
          probes: {0: ProbeOutcome.trying, 1: ProbeOutcome.unhealthy},
          failed: const <int>{},
          except: 2,
        ),
        isNull,
      );
    });
  });

  group('renditionCapFor', () {
    test('Auto has no limit of ours', () {
      expect(renditionCapFor(), isNull);
    });

    test('Auto is what the viewer prefers', () {
      expect(renditionCapFor(preferenceHeight: 2160), 2160);
      expect(renditionCapFor(preferenceHeight: 480), 480);
    });

    test('and no more than the device kept up with', () {
      expect(renditionCapFor(heldTo: 1080), 1080);
      expect(renditionCapFor(heldTo: 1080, preferenceHeight: 2160), 1080);
      expect(renditionCapFor(heldTo: 1080, preferenceHeight: 480), 480);
    });

    test('a pick is taken as it is, above both too', () {
      expect(
        renditionCapFor(heldTo: 1080, pick: 2160, preferenceHeight: 720),
        2160,
      );
      expect(renditionCapFor(pick: 360, preferenceHeight: 1080), 360);
    });
  });

  group('the watchdog\'s clock (spec 2: wall-clock time)', () {
    late DateTime now;
    late StallClock stall;

    void timed(String description, void Function() body) {
      test(description, () {
        now = DateTime.utc(2026, 10, 15, 20);
        withClock(Clock(() => now), () {
          stall = StallClock();
          body();
        });
      });
    }

    timed('a jump of 60 s counts as 60 s', () {
      stall.tick(const Duration(seconds: 12));
      now = now.add(const Duration(seconds: 60));

      expect(stall.tick(const Duration(seconds: 12)), isFalse);
      expect(stall.stalledFor, const Duration(seconds: 60));
    });

    timed('a clock that goes back adds nothing', () {
      stall.tick(const Duration(seconds: 12));
      now = now.subtract(const Duration(seconds: 30));

      stall.tick(const Duration(seconds: 12));
      expect(stall.stalledFor, Duration.zero);
    });

    timed('a clock jump while the position moves counts nothing', () {
      stall.tick(const Duration(seconds: 12));
      now = now.add(const Duration(seconds: 30));

      expect(stall.tick(const Duration(seconds: 13)), isTrue);
      expect(stall.stalledFor, Duration.zero);
    });

    timed('a restart counts from itself: ten minutes paused is no stall', () {
      stall.tick(const Duration(seconds: 12));
      // Paused: the watchdog restarts the count on every tick, the last one
      // just before play resumes.
      now = now.add(const Duration(minutes: 10));
      stall.restart();
      now = now.add(const Duration(milliseconds: 600));

      stall.tick(const Duration(seconds: 12));
      expect(stall.stalledFor, const Duration(milliseconds: 600));
    });

    timed('a stall adds up tick by tick, and a move starts it again', () {
      stall.tick(const Duration(seconds: 12));
      for (var i = 0; i < 9; i++) {
        now = now.add(const Duration(seconds: 1));
        stall.tick(const Duration(seconds: 12));
      }
      expect(stall.stalledFor, const Duration(seconds: 9));

      now = now.add(const Duration(seconds: 1));
      stall.tick(const Duration(seconds: 13));
      expect(stall.stalledFor, Duration.zero);
    });

    test('a frozen picture noticed 60 s late recovers at once', () {
      expect(
        stallActionFor(
          stalledFor: const Duration(seconds: 60),
          lastAction: StallAction.none,
        ),
        StallAction.recover,
      );
    });
  });

  group('the end', () {
    test('an end far before the length is a false end, and so is any without '
        'one', () {
      const film = Duration(minutes: 90);
      for (final (length, short, isFalse) in [
        (film, const Duration(seconds: 59), false),
        (film, const Duration(seconds: 61), true),
        (const Duration(minutes: 10), const Duration(seconds: 29), false),
        (const Duration(minutes: 10), const Duration(seconds: 31), true),
        (
          const Duration(seconds: 20),
          const Duration(milliseconds: 1500),
          false,
        ),
        (const Duration(seconds: 20), const Duration(seconds: 3), true),
      ]) {
        expect(
          isFalseEnd(position: length - short, duration: length),
          isFalse,
          reason: '$short of $length',
        );
      }
      expect(isFalseEnd(position: film, duration: Duration.zero), isTrue);
    });
  });

  group('the first frame', () {
    late DateTime now;

    void timed(String description, void Function() body) {
      test(description, () {
        now = DateTime.utc(2026, 10, 15, 20);
        withClock(Clock(() => now), body);
      });
    }

    void pass(int seconds) => now = now.add(Duration(seconds: seconds));

    timed('no progress for 30 s gives up', () {
      final watch = FirstFrameWatch()
        ..sample(const OpeningSample(state: PlaybackPhase.opening));
      pass(29);
      // The same reading again: nothing moved.
      expect(
        watch.sample(const OpeningSample(state: PlaybackPhase.opening)),
        isFalse,
      );
      expect(watch.verdict, FirstFrameVerdict.wait);
      pass(1);
      expect(watch.verdict, FirstFrameVerdict.giveUp);
    });

    timed('progress restarts the 30 s: the state, the buffer', () {
      for (final progress in const [
        OpeningSample(state: PlaybackPhase.buffering),
        OpeningSample(buffered: Duration(milliseconds: 500)),
      ]) {
        final watch = FirstFrameWatch();
        pass(25);
        expect(watch.sample(progress), isTrue, reason: '$progress');
        pass(25);
        expect(watch.verdict, FirstFrameVerdict.wait, reason: '$progress');
        pass(5);
        expect(watch.verdict, FirstFrameVerdict.giveUp, reason: '$progress');
      }
    });

    timed('the same reading again is no progress', () {
      final watch = FirstFrameWatch();
      const reading = OpeningSample(buffered: Duration(seconds: 1));
      expect(watch.sample(reading), isTrue);
      expect(watch.sample(reading), isFalse);
    });

    timed('a film that comes in on the way to its place is progress, too', () {
      final watch = FirstFrameWatch();
      for (var s = 2; s <= 58; s += 2) {
        pass(2);
        final sample = OpeningSample(cameInAt: Duration(seconds: s));
        expect(watch.sample(sample), isTrue);
        expect(watch.sample(sample), isFalse);
      }
      expect(watch.verdict, FirstFrameVerdict.wait);
      pass(2);
      expect(watch.verdict, FirstFrameVerdict.giveUp);
    });

    timed('a start still progressing gives up at 60 s', () {
      final watch = FirstFrameWatch();
      for (var s = 1; s <= 59; s++) {
        pass(1);
        watch.sample(OpeningSample(buffered: Duration(milliseconds: s * 100)));
      }
      expect(watch.verdict, FirstFrameVerdict.wait);
      pass(1);
      watch.sample(const OpeningSample(buffered: Duration(minutes: 1)));
      expect(watch.verdict, FirstFrameVerdict.giveUp);
    });

    timed('torrents keep 3 minutes from the open', () {
      final watch = FirstFrameWatch(torrent: true);
      pass(179);
      expect(watch.verdict, FirstFrameVerdict.wait);
      pass(1);
      expect(watch.verdict, FirstFrameVerdict.giveUp);
    });

    timed('a restart counts from now', () {
      final watch = FirstFrameWatch();
      pass(29);
      watch.restart();
      pass(29);
      expect(watch.verdict, FirstFrameVerdict.wait);
    });
  });
}
