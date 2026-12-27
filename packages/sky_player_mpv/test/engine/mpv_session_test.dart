import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/mpv_session.dart';
import 'package:sky_player_mpv/src/engine/running_mpv.dart';
import 'package:sky_player_mpv/testing.dart';

import 'fake_clock.dart';

/// A session whose every mpv is a fake, and what it told.
final class SessionUnderTest {
  SessionUnderTest({required this._isQuick, this._setUp, this.gate}) {
    session = MpvSession(
      start: _start,
      watched: const ['pause', 'volume'],
      onStarted: started.add,
      onEvent: events.add,
      onLost: (mpv) {
        expect(started, contains(mpv), reason: 'It was up before.');
        lost.add(mpv);
      },
      log: log.add,
    );
  }

  final bool _isQuick;
  final void Function(FakeMpvClient fake)? _setUp;
  late final MpvSession session;

  /// Until this ends, every mpv that was started since it is here hangs.
  Completer<void>? gate;

  /// Every mpv that was started, those that failed included.
  final List<FakeMpvClient> fakes = [];
  final List<RunningMpv> started = [];
  final List<MpvEvent> events = [];
  final List<RunningMpv> lost = [];
  final List<String> log = [];

  FakeMpvClient get fake => fakes.last;

  /// The mpv that is up.
  RunningMpv get mpv => session.running!;

  Future<MpvClient> _start() async {
    final fake = FakeMpvClient()..isQuick = _isQuick;
    fakes.add(fake);
    _setUp?.call(fake);
    await gate?.future;
    return fake.factory(const {});
  }
}

void main() {
  group('a slow mpv:', () => sessionTests(isQuick: false));
  group('a quick mpv:', () => sessionTests(isQuick: true));

  test('an mpv ended as it shows that it is there leaves no timer', () {
    onFakeClock((clock) {
      final client = _Stuck();
      final mpv = RunningMpv(
        client,
        onEvent: (_) {},
        onLost: () => fail('Nobody has lost it.'),
        log: (_) {},
      );
      unawaited(mpv.load('http://host/a.mkv', const {}));
      clock.pass(const Duration(seconds: 6));
      client.version.complete('mpv v0.42.0');
      unawaited(mpv.end());
      clock.settle();
      expect(clock.timers, 0);
    });
  });
}

void sessionTests({required bool isQuick}) {
  /// Runs [body] with a session whose mpv is up.
  void withMpv(void Function(FakeClock clock, SessionUnderTest it) body) =>
      onFakeClock((clock) {
        final it = SessionUnderTest(isQuick: isQuick);
        clock.settle();
        body(clock, it);
      });

  /// What a future has ended with, and whether it has.
  List<T> endOf<T>(Future<T> future) {
    final ends = <T>[];
    unawaited(future.then(ends.add));
    return ends;
  }

  group('a start', () {
    test('happens with the session, once', () {
      withMpv((clock, it) {
        expect(it.fakes, hasLength(1));
        expect(it.started, [it.mpv]);
        final asked = endOf(it.session.mpv());
        clock.settle();
        expect(asked, [it.mpv]);
        expect(it.fakes, hasLength(1));
      });
    });

    test('sends what was set by then before anything else is known', () {
      onFakeClock((clock) {
        final it = SessionUnderTest(isQuick: isQuick);
        unawaited(it.session.keep({'volume': 50.0}));
        unawaited(it.session.keep({'volume': 30.0, 'speed': 2.0}));
        clock.settle();
        expect(it.fake.sets, [('volume', 30.0), ('speed', 2.0)]);
        // So a volume that was never wanted isn't told either.
        expect(
          it.events.whereType<MpvPropertyChange>().map(
            (change) => (change.name, change.value),
          ),
          [('pause', null), ('volume', 30.0)],
        );
      });
    });

    test('that fails is told to the first who asks, and tried again for the '
        'second', () async {
      var fails = true;
      final it = SessionUnderTest(
        isQuick: isQuick,
        setUp: (fake) => fake.startError = fails
            ? const MpvStartException('The player library is missing.')
            : null,
      );
      await pumpEventQueue();
      expect(it.fakes, hasLength(1));
      await expectLater(
        it.session.mpv(),
        throwsA(
          isA<MpvStartException>().having(
            (e) => e.message,
            'message',
            'The player library is missing.',
          ),
        ),
      );
      expect(it.fakes, hasLength(1));

      fails = false;
      expect(await it.session.mpv(), it.started.single);
      expect(it.fakes, hasLength(2));
    });

    test(
      'that fails in a way nobody foresaw has failed all the same',
      () async {
        final it = SessionUnderTest(
          isQuick: isQuick,
          setUp: (_) => throw ArgumentError('no symbol mpv_create'),
        );
        await expectLater(it.session.mpv(), throwsA(isA<MpvStartException>()));
        expect(it.log.single, contains('no symbol mpv_create'));
      },
    );

    for (final option in ['force-window', 'idle', 'vo']) {
      test('without the option $option is none', () async {
        final it = SessionUnderTest(
          isQuick: isQuick,
          setUp: (fake) =>
              fake.refusedOptions = {option: MpvError.optionNotFound},
        );
        await expectLater(it.session.mpv(), throwsA(isA<MpvStartException>()));
        expect(it.fake.isDestroyed, isTrue);
        expect(it.started, isEmpty);
      });
    }

    test('without an option of less weight is one line in the log', () async {
      final it = SessionUnderTest(
        isQuick: isQuick,
        setUp: (fake) => fake.refusedOptions = {
          'osc': MpvError.optionNotFound,
          'load-select': MpvError.optionNotFound,
        },
      );
      expect(await it.session.mpv(), it.started.single);
      expect(it.log, ['mpv has no osc, load-select']);
    });

    test('that takes almost 30 seconds is waited for', () {
      onFakeClock((clock) {
        final gate = Completer<void>();
        final it = SessionUnderTest(isQuick: isQuick, gate: gate);
        final asked = endOf(it.session.mpv());
        clock.pass(const Duration(milliseconds: 29995));
        expect(asked, isEmpty);
        gate.complete();
        clock.settle();
        expect(asked, [it.mpv]);
        expect(clock.timers, 0);
      });
    });

    test('that never ends fails after 30 seconds, and is tried again', () {
      onFakeClock((clock) {
        final it = SessionUnderTest(isQuick: isQuick, gate: Completer());
        final failures = <Object?>[];
        it.session.mpv().then<void>((_) {}, onError: failures.add);
        clock.pass(const Duration(milliseconds: 29995));
        expect(failures, isEmpty);
        clock.pass(const Duration(milliseconds: 5));
        expect(
          failures.single,
          isA<MpvStartException>().having(
            (e) => e.message,
            'message',
            'The player does not start.',
          ),
        );
        expect(clock.timers, 0);

        it.gate = null;
        final asked = endOf(it.session.mpv());
        clock.settle();
        expect(asked, [it.mpv]);
        expect(it.fakes, hasLength(2));
      });
    });

    test('that gives an mpv which has quit by then has lost it', () {
      onFakeClock((clock) {
        final gate = Completer<void>();
        final it = SessionUnderTest(isQuick: isQuick, gate: gate);
        it.fake.emit(const MpvShutdown());
        clock.settle();
        gate.complete();
        clock.settle();
        expect(it.lost, it.started);
        expect(it.lost, hasLength(1));
        it.gate = null;
        final asked = endOf(it.session.mpv());
        clock.settle();
        expect(asked, [it.mpv]);
        expect(it.fakes, hasLength(2));
      });
    });

    test('that ends after all gives an mpv nobody hears of', () {
      onFakeClock((clock) {
        final gate = Completer<void>();
        final it = SessionUnderTest(isQuick: isQuick, gate: gate);
        unawaited(it.session.keep({'volume': 50.0}));
        it.session.mpv().ignore();
        clock.pass(const Duration(seconds: 30));
        it.gate = null;
        unawaited(it.session.mpv());
        clock.settle();
        final mpv = it.mpv;
        it.events.clear();

        gate.complete();
        clock.settle();
        final late = it.fakes.first;
        expect(late.isDestroyed, isTrue);
        expect([...late.requests, ...late.observed], isEmpty);
        expect(it.started, [mpv]);
        expect(it.mpv, mpv);
        expect(it.events, isEmpty);
        expect(it.lost, isEmpty);
        expect(clock.timers, 0);
      });
    });
  });

  group('a setting', () {
    test('reaches the mpv that runs, and the one after it', () {
      withMpv((clock, it) {
        unawaited(it.session.keep({'speed': 1.5}));
        clock.settle();
        expect(it.fake.sets, [('speed', 1.5)]);

        // Only what is new.
        unawaited(it.session.keep({'volume': 80.0}));
        clock.settle();
        expect(it.fake.sets, [('speed', 1.5), ('volume', 80.0)]);

        it.fake.emit(const MpvShutdown());
        clock.settle();
        unawaited(it.session.mpv());
        clock.settle();
        expect(it.fakes, hasLength(2));
        expect(it.fake.sets, [('speed', 1.5), ('volume', 80.0)]);
      });
    });

    test('is kept while no mpv runs', () {
      withMpv((clock, it) {
        it.fake.emit(const MpvShutdown());
        clock.settle();
        final ends = endOf(it.session.keep({'speed': 1.5}));
        clock.settle();
        expect(ends, hasLength(1));
        unawaited(it.session.mpv());
        clock.settle();
        expect(it.fake.sets, [('speed', 1.5)]);
      });
    });
  });

  group('a request', () {
    test('that mpv refuses is not done, and nothing throws', () {
      withMpv((clock, it) {
        it.fake.errors
          ..['seek'] = MpvError.command
          ..['vid'] = MpvError.propertyError
          // What mpv says of a part of a property that has no value.
          ..['video-params/dw'] = MpvError.propertyNotFound;
        final sought = endOf(it.mpv.command(['seek', 5.0]));
        final set = endOf(it.mpv.set('vid', 9));
        final read = endOf(it.mpv.read('duration'));
        final part = endOf(it.mpv.read('video-params/dw'));
        clock.settle();
        expect(sought.single.isDone, isFalse);
        expect(set, [false]);
        expect(read, [null]);
        expect(part, [null]);
        // Those without a value are no news.
        expect(it.log, hasLength(2));
        expect(it.lost, isEmpty);
      });
    });

    test('that nobody waits for may fail as well', () {
      withMpv((clock, it) {
        it.fake.errors['playlist-clear'] = MpvError.command;
        unawaited(it.mpv.command(['playlist-clear']));
        clock.settle();
        it.fake.hold('playlist-clear');
        unawaited(it.mpv.command(['playlist-clear']));
        it.fake.emit(const MpvShutdown());
        clock.settle();
        expect(it.lost, hasLength(1));
      });
    });

    test('to an mpv that has gone ends at once', () {
      withMpv((clock, it) {
        final mpv = it.mpv;
        final letGo = it.fake.hold('duration');
        final before = endOf(mpv.read('duration'));
        it.fake.emit(const MpvShutdown());
        clock.settle();
        expect(before, [null]);
        final after = endOf(mpv.command(['stop']));
        clock.settle();
        expect(after.single.isDone, isFalse);
        expect(it.fake.commands, isEmpty);
        letGo();
        clock.settle();
        expect(clock.timers, 0);
      });
    });
  });

  group('a film', () {
    /// Has mpv open a film, as far as its start.
    MpvEntry open(FakeClock clock, SessionUnderTest it) {
      final loaded = endOf(it.mpv.load('http://host/a.mkv', const {}));
      clock.settle();
      it.fake.startFile();
      clock.settle();
      return loaded.single!;
    }

    test('is opened in place of the last one, with options of its own', () {
      withMpv((clock, it) {
        final loaded = endOf(
          it.mpv.load('http://host/a.mkv', const {'start': '9.000000'}),
        );
        clock.settle();
        expect(it.fake.commands, [
          [
            'loadfile',
            {
              'url': 'http://host/a.mkv',
              'flags': 'replace',
              'options': {'start': '9.000000'},
            },
          ],
        ]);
        final started = endOf(loaded.single!.hasStarted);
        clock.settle();
        expect(started, isEmpty);
        it.fake.startFile();
        clock.settle();
        expect(started, [true]);
        expect(clock.timers, 0);
      });
    });

    test('that mpv does not take on has no entry', () {
      withMpv((clock, it) {
        it.fake.errors['loadfile'] = MpvError.command;
        final loaded = endOf(it.mpv.load('http://host/a.mkv', const {}));
        clock.settle();
        expect(loaded, [null]);
      });
    });

    test('has let go when it has ended, not when mpv answers', () {
      withMpv((clock, it) {
        open(clock, it);
        final left = endOf(it.mpv.unload());
        clock.settle();
        expect(it.fake.commandNames, ['loadfile', 'stop']);
        expect(left, isEmpty);
        it.fake.endFile(MpvEndFileReason.stop);
        clock.settle();
        expect(left, hasLength(1));
        expect(clock.timers, 0);
      });
    });

    test('that has ended by itself keeps nobody waiting', () {
      withMpv((clock, it) {
        open(clock, it);
        it.fake.endFile(MpvEndFileReason.error, error: MpvError.loadingFailed);
        clock.settle();
        final left = endOf(it.mpv.unload());
        clock.settle();
        expect(left, hasLength(1));
      });
    });

    test('that takes the place of one that had not started ends its wait', () {
      withMpv((clock, it) {
        final first = endOf(it.mpv.load('http://host/a.mkv', const {}));
        clock.settle();
        final started = endOf(first.single!.hasStarted);
        final second = endOf(it.mpv.load('http://host/b.mkv', const {}));
        clock.settle();
        expect(started, [false]);
        final itsStart = endOf(second.single!.hasStarted);
        it.fake.startFile();
        clock.settle();
        expect(itsStart, [true]);
      });
    });
  });

  group('an mpv is lost', () {
    test('that quits by itself, and nothing more is heard of it', () {
      withMpv((clock, it) {
        final mpv = it.mpv;
        it.fake.emit(const MpvShutdown());
        clock.settle();
        expect(it.lost, [mpv]);
        expect(mpv.isGone, isTrue);
        expect(it.session.running, isNull);
        expect(it.events.whereType<MpvShutdown>(), isEmpty);
      });
    });

    test('that had more to tell than it could keep, and it is ended', () {
      withMpv((clock, it) {
        it.fake
          ..emit(const MpvQueueOverflow())
          ..emit(const MpvPlaybackRestart());
        clock.settle();
        expect(it.lost, hasLength(1));
        expect(it.events.whereType<MpvPlaybackRestart>(), isEmpty);
        expect(it.fake.isDestroyed, isTrue);
      });
    });

    test('that does not answer for ten seconds', () {
      withMpv((clock, it) {
        it.fake
          ..hold('pause')
          ..hold('mpv-version');
        final set = endOf(it.mpv.set('pause', true));
        clock.pass(const Duration(milliseconds: 4995));
        expect(it.fake.requests, isNot(contains('get mpv-version')));
        clock.pass(const Duration(milliseconds: 5));
        expect(it.fake.requests, contains('get mpv-version'));
        clock.pass(const Duration(milliseconds: 4995));
        expect(it.lost, isEmpty);
        expect(set, isEmpty);
        clock.pass(const Duration(milliseconds: 5));
        expect(it.lost, hasLength(1));
        expect(set, [false]);
        expect(clock.timers, 0);
      });
    });

    test('that answers but keeps its film', () {
      withMpv((clock, it) {
        final loaded = endOf(it.mpv.load('http://host/a.mpd', const {}));
        clock.settle();
        it.fake.startFile();
        clock.settle();
        expect(loaded, hasLength(1));
        final left = endOf(it.mpv.unload());
        // It goes on answering everything.
        for (var second = 0; second < 5; second++) {
          clock.pass(const Duration(seconds: 1));
          unawaited(it.mpv.read('time-pos'));
        }
        clock.pass(const Duration(milliseconds: 995));
        expect(it.fake.requests, contains('get mpv-version'));
        expect(it.lost, isEmpty);
        clock.pass(const Duration(milliseconds: 5));
        expect(it.lost, hasLength(1));
        expect(left, hasLength(1));
        expect(clock.timers, 0);
      });
    });

    test('that answers but keeps its film when another one is opened', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.mpd', const {}));
        clock.settle();
        it.fake.startFile();
        clock.settle();
        final next = endOf(it.mpv.load('http://host/b.mpd', const {}));
        clock.settle();
        final started = endOf(next.single!.hasStarted);
        clock.pass(const Duration(seconds: 6));
        expect(it.lost, hasLength(1));
        expect(started, [false]);
      });
    });

    test('that never begins with a film it has taken on', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.mkv', const {}));
        clock.pass(const Duration(seconds: 6));
        expect(it.lost, hasLength(1));
      });
    });

    test('is ended should it answer after all', () {
      withMpv((clock, it) {
        final letGo = it.fake.hold('stop');
        it.fake.hold('mpv-version');
        unawaited(it.mpv.unload());
        clock.pass(const Duration(seconds: 10));
        expect(it.lost, hasLength(1));
        letGo();
        clock.settle();
        expect(it.fake.isDestroyed, isTrue);
        expect(it.lost, hasLength(1));
      });
    });
  });

  group('an mpv is not lost', () {
    test('that answers late', () {
      withMpv((clock, it) {
        final letGo = [it.fake.hold('pause'), it.fake.hold('mpv-version')];
        final set = endOf(it.mpv.set('pause', true));
        clock.pass(const Duration(milliseconds: 9900));
        for (final carryOut in letGo) {
          carryOut();
        }
        clock.settle();
        expect(set, [true]);
        expect(clock.timers, 0);
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
      });
    });

    test('that has a lot to do, but answers what costs nothing', () {
      withMpv((clock, it) {
        final letGo = it.fake.hold('sub-add');
        final added = endOf(it.mpv.command(['sub-add', '/tmp/a.srt']));
        clock.pass(const Duration(seconds: 60));
        expect(it.lost, isEmpty);
        letGo();
        clock.settle();
        expect(added.single.isDone, isTrue);
        expect(clock.timers, 0);
      });
    });

    test('that was told to stop before it began', () {
      withMpv((clock, it) {
        // Two answers, and no event at all.
        unawaited(it.mpv.load('http://host/a.mkv', const {}));
        final left = endOf(it.mpv.unload());
        clock.settle();
        expect(left, hasLength(1));
        expect(clock.timers, 0);
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
      });
    });

    test('that got another film before it began with one', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.mkv', const {}));
        unawaited(it.mpv.load('http://host/b.mkv', const {}));
        clock.settle();
        it.fake.startFile(); // Of the second one. The first gets none.
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
      });
    });

    test('that takes a while to leave a film', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.mkv', const {}));
        clock.settle();
        it.fake.startFile();
        clock.settle();
        final left = endOf(it.mpv.unload());
        clock.pass(const Duration(milliseconds: 5900));
        it.fake.endFile(MpvEndFileReason.stop);
        clock.settle();
        expect(left, hasLength(1));
        expect(clock.timers, 0);
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
      });
    });

    test('that is told to leave a film while it is late with an answer', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.mkv', const {}));
        clock.settle();
        it.fake.startFile();
        clock.settle();
        final letGo = it.fake.hold('sub-add');
        unawaited(it.mpv.command(['sub-add', '/tmp/a.srt']));
        clock.pass(const Duration(seconds: 4));
        unawaited(it.mpv.unload());
        // Its film has had two seconds by now, not five.
        clock.pass(const Duration(seconds: 2));
        letGo();
        clock.settle();
        expect(it.lost, isEmpty);
        it.fake.endFile(MpvEndFileReason.stop);
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
        expect(clock.timers, 0);
      });
    });

    test('that finds a list, and begins with what is in it', () {
      withMpv((clock, it) {
        unawaited(it.mpv.load('http://host/a.m3u', const {}));
        clock.settle();
        it.fake.startFile();
        clock.settle();
        it.fake.endFile(MpvEndFileReason.redirect);
        clock.settle();
        it.fake.startFile();
        clock.pass(const Duration(seconds: 11));
        expect(it.lost, isEmpty);
        expect(clock.timers, 0);
      });
    });
  });

  group('the end', () {
    test('is over when mpv has gone, and loses nothing', () {
      withMpv((clock, it) {
        final ended = endOf(it.session.end());
        clock.settle();
        expect(ended, hasLength(1));
        expect(it.fake.isDestroyed, isTrue);
        expect(it.lost, isEmpty);
        expect(clock.timers, 0);
      });
    });

    test('during a start waits for nothing, and ends the mpv that comes', () {
      onFakeClock((clock) {
        final gate = Completer<void>();
        final it = SessionUnderTest(isQuick: isQuick, gate: gate);
        unawaited(it.session.keep({'volume': 50.0}));
        clock.settle();
        final ended = endOf(it.session.end());
        clock.settle();
        expect(ended, hasLength(1));
        expect(clock.timers, 0);

        gate.complete();
        clock.settle();
        expect(it.fake.isDestroyed, isTrue);
        expect([...it.fake.requests, ...it.fake.observed], isEmpty);
        expect(it.started, isEmpty);
        expect(clock.timers, 0);
      });
    });

    test('ends an mpv that still takes in its settings', () {
      onFakeClock((clock) {
        final it = SessionUnderTest(
          isQuick: isQuick,
          setUp: (fake) => fake.hold('volume'),
        );
        unawaited(it.session.keep({'volume': 50.0}));
        clock.settle();
        expect(it.fake.sets, [('volume', 50.0)]);
        final ended = endOf(it.session.end());
        clock.settle();
        expect(ended, hasLength(1));
        expect(it.fake.isDestroyed, isTrue);
        expect(it.started, isEmpty);
        expect(clock.timers, 0);
      });
    });
  });
}

/// An mpv that takes on a film, never begins with it, and says that it is there
/// when the test wants it to.
final class _Stuck extends Fake implements MpvClient {
  final version = Completer<Object?>();

  @override
  Stream<MpvEvent> get events => const Stream.empty();

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) async =>
      {'playlist_entry_id': 1};

  @override
  Future<Object?> getProperty(String name) => version.future;

  @override
  Future<void> destroy() async {}
}
