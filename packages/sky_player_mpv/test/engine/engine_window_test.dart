import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../osd_host/inputs.dart';
import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const next = 'https://host.example/next.mkv';

/// What the close button is bound to.
const close = 'sky-close';
const frame = WindowFrame(x: 100, y: 60, width: 900, height: 600);

const stoppedWorking = Failed(
  kind: FailureKind.unknown,
  message: 'The player stopped working.',
);
const didNotOpen = Failed(
  kind: FailureKind.unknown,
  message: "The player's window did not open.",
);

void main() {
  for (final platform in [MpvPlatform.windows, MpvPlatform.linux]) {
    for (final isQuick in [false, true]) {
      group('${platform.name}, a ${isQuick ? 'quick' : 'slow'} mpv:', () {
        windowTests(platform: platform, isQuick: isQuick);
      });
    }
  }

  test('on a Mac the engine has neither a window nor a drawing', () {
    EngineUnderTest.run(isQuick: false, (it) {
      expect(it.engine.window, isNull);
      expect(it.engine.osd, isNull);
      expect(it.engine.capabilities.ownsWindow, isFalse);
      expect(it.engine.capabilities.controlsDrawnByEngine, isFalse);
    });
  });
}

void windowTests({required MpvPlatform platform, required bool isQuick}) {
  final isWindows = platform == MpvPlatform.windows;

  void withEngine(
    void Function(EngineUnderTest it) body, {
    void Function(FakeMpvClient fake)? setUp,
  }) => EngineUnderTest.run(
    body,
    platform: platform,
    isQuick: isQuick,
    setUp: setUp,
  );

  EngineWindow windowOf(EngineUnderTest it) => it.engine.window!;
  bool isUp(EngineUnderTest it) => windowOf(it).isVisible;

  /// The values mpv was given for [property].
  List<Object> valuesOf(FakeMpvClient fake, String property) => [
    for (final (name, value) in fake.sets)
      if (name == property) value,
  ];

  /// A look at whether [call] has ended.
  bool Function() watch(
    EngineUnderTest it,
    Future<void> Function(MpvPlayerEngine engine) call,
  ) {
    var hasEnded = false;
    it.ask((engine) => call(engine).whenComplete(() => hasEnded = true));
    return () => hasEnded;
  }

  /// mpv answers nothing any more.
  void hang(FakeMpvClient fake) {
    for (final name in [
      'loadfile',
      'stop',
      'pause',
      'mpv-version',
      'time-pos',
      'duration',
      'demuxer-cache-state',
      'eof-reached',
      'paused-for-cache',
      'title',
      'screen',
      'geometry',
      'force-window',
      'focused',
      'fullscreen',
      'window-minimized',
      'window-maximized',
      'ontop',
      'osd-overlay',
    ]) {
      fake.hold(name);
    }
  }

  test('the engine says that it has a window and draws in it', () {
    withEngine((it) {
      expect(it.engine.capabilities.ownsWindow, isTrue);
      expect(it.engine.capabilities.controlsDrawnByEngine, isTrue);
      expect(it.engine.window, same(it.engine.window));
      // What it learns of FFmpeg changes nothing about that.
      expect(it.events, isEmpty);
    });
    withEngine(setUp: (fake) => fake.properties['ffmpeg-version'] = '8.0', (
      it,
    ) {
      final CapabilitiesChanged(:capabilities) =
          it.events.single as CapabilitiesChanged;
      expect(capabilities.clearKeyMultiKey, isFalse);
      expect(capabilities.ownsWindow, isTrue);
      expect(capabilities.controlsDrawnByEngine, isTrue);
    });
  });

  group('the window', () {
    test('comes up before ready is told', () {
      withEngine((it) {
        final wasUp = <(PlaybackState, bool)>[];
        it.engine.snapshots.listen((now) => wasUp.add((now.state, isUp(it))));
        it
          ..open(film)
          ..load()
          ..pass(seconds(1));
        // mpv brings it up by itself, so a source that is dead never shows one.
        expect(isUp(it), isFalse);
        expect(it.window.client.properties['force-window'], isNull);
        it.show(0);
        expect(wasUp.first, (PlaybackState.opening, false));
        expect(wasUp.last, (PlaybackState.ready, true));
        // From now on mpv keeps it.
        expect(it.fake.properties['force-window'], 'immediate');
      });
    });

    if (isWindows) {
      test('that is still cloaked is waited for', () {
        withEngine((it) {
          it
            ..open(film)
            ..load();
          it.win32.cloaked.add(it.window.window);
          it
            ..show(0)
            ..pass(const Duration(milliseconds: 900));
          expect(it.state, PlaybackState.opening);
          expect(isUp(it), isFalse);
          it.win32.cloaked.clear();
          it.pass(seconds(1));
          expect(it.state, PlaybackState.ready);
          expect(isUp(it), isTrue);
          expect(it.events.whereType<Failed>(), isEmpty);
        });
      });

      test('may be ready before anybody has seen that it is no more', () {
        withEngine((it) {
          it
            ..open(film)
            ..load();
          it.win32.cloaked.add(it.window.window);
          it
            ..tell((_) => it.window.picture())
            ..pass(const Duration(milliseconds: 505));
          // mpv shows it right behind the picture, and says that it plays.
          it.win32.cloaked.clear();
          it
            ..show(0)
            ..pass(seconds(1));
          expect(it.events.whereType<Failed>(), isEmpty);
          expect(it.state, PlaybackState.ready);
        });
      });
    }

    test('is told its place before the film', () {
      withEngine((it) {
        unawaited(windowOf(it).place(frame: frame, title: 'Hollow Peak'));
        it.open(film);
        final requests = it.fake.requests;
        for (final what in ['set title', 'set geometry']) {
          expect(
            requests.indexOf(what),
            inExclusiveRange(-1, requests.indexOf('command loadfile')),
          );
        }
        expect(it.fake.properties['title'], r'$>Hollow Peak');
      });
    });

    test('comes with the sound of a film without a picture', () {
      withEngine((it) {
        it.hasPicture = false;
        it.play(film);
        expect(isUp(it), isTrue);
        expect(it.events, isEmpty);
      });
    });

    test('is waited for, and the film opens until it is there', () {
      withEngine((it) {
        it.hasPicture = false;
        it.window.isSlow = true;
        it
          ..open(film, start: seconds(30))
          ..load({'paused-for-cache': true})
          ..show(30)
          ..pass(seconds(2));
        expect(it.state, PlaybackState.opening);
        expect(it.position, 30);
        expect(isUp(it), isFalse);
        it
          ..told.clear()
          ..tell((_) => it.window.open())
          ..pass(seconds(1));
        // The first `ready` never waits for the buffer.
        expect(it.snapshots.map((it) => it.state).toList(), [
          PlaybackState.ready,
          PlaybackState.buffering,
        ]);
      });
    });

    test('that does not open fails the film', () {
      withEngine((it) {
        it.hasPicture = false;
        it.window.isSlow = true;
        it
          ..open(film)
          ..load()
          ..show(0)
          ..pass(seconds(4.5));
        expect(it.state, PlaybackState.opening);
        it.pass(seconds(1));
        expect(it.state, PlaybackState.failed);
        expect(it.events, [didNotOpen]);
        expect(it.windowEvents, isEmpty);
        expect(it.fake.commandNames.last, 'stop');
        // The next one tries again.
        it
          ..leave(MpvEndFileReason.stop)
          ..window.isSlow = false
          ..play(next);
      });
    });

    test('of a source that dies never comes', () {
      withEngine((it) {
        it
          ..open(film)
          ..start()
          ..leave(MpvEndFileReason.error, error: MpvError.unknownFormat)
          ..pass(seconds(2));
        expect(it.state, PlaybackState.failed);
        expect(isUp(it), isFalse);
        expect(valuesOf(it.fake, 'force-window'), isEmpty);
      });
    });

    for (final (what, deed) in <(String, void Function(EngineUnderTest it))>[
      (
        'dies',
        (it) => it.leave(MpvEndFileReason.error, error: MpvError.unknownFormat),
      ),
      ('is stopped', (it) => it.ask((engine) => engine.stop())),
      ('gives way to another one', (it) => it.open(next)),
    ]) {
      test('of a film that $what before it is up comes no more', () {
        withEngine((it) {
          it.hasPicture = false;
          it.window.isSlow = true;
          it
            ..open(film)
            ..load()
            ..show(0);
          expect(it.fake.properties['force-window'], 'immediate');
          // mpv is at it, and hears only then that nobody wants it any more.
          final goOn = it.fake.hold('force-window');
          deed(it);
          it.tell((_) => it.window.open());
          if (isWindows) expect(isUp(it), isFalse);
          goOn();
          it.pass(seconds(1));
          expect(it.fake.properties['force-window'], 'no');
          expect(isUp(it), isFalse);
          expect(it.windowEvents, isEmpty);
          it.window.isSlow = false;
          it
            ..hasPicture = true
            ..play(next);
        });
      });
    }

    test('a pause made while it opens lands on the film', () {
      withEngine((it) {
        it.hasPicture = false;
        it.window.isSlow = true;
        it
          ..open(film)
          ..load()
          ..show(0)
          ..ask((engine) => engine.pause())
          ..tell((_) => it.window.open());
        expect(it.state, PlaybackState.ready);
        expect(it.current.paused, isTrue);
      });
    });

    test('is waited for by a seek and a reopen too', () {
      withEngine((it) {
        it.hasPicture = false;
        it.window.isSlow = true;
        it
          ..open(film)
          ..load()
          ..pass(seconds(0.3))
          ..seek(50)
          ..show(0)
          ..pass(seconds(1));
        // With the seek still under way it would be `buffering` by now.
        expect(it.state, PlaybackState.opening);
        expect(it.position, 50);
        it
          ..ask((engine) => engine.playback.reopen(seconds(50)))
          ..load()
          ..show(50)
          ..pass(seconds(1));
        expect(it.snapshots.map((it) => it.state).toSet(), {
          PlaybackState.opening,
        });
        it.tell((_) => it.window.open());
        expect(it.state, PlaybackState.ready);
        // The sound has played on meanwhile.
        expect(it.position, 51);
      });
    });

    test('that is slow is not given up for an open that comes meanwhile', () {
      withEngine((it) {
        it.window.isSlow = true;
        final shown = watch(it, (engine) => engine.window!.show());
        it.open(film);
        expect(shown(), isTrue);
        it
          ..load()
          ..pass(seconds(8))
          ..tell((_) => it.window.open());
        expect(isUp(it), isTrue);
        it.show(0);
        expect(it.state, PlaybackState.ready);
      });
    });

    test('stays between two films, after a stop and after a failure', () {
      withEngine((it) {
        it
          ..play(film)
          ..open(next)
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        it
          ..ask((engine) => engine.stop())
          ..leave(MpvEndFileReason.stop);
        expect(it.state, PlaybackState.idle);
        expect(isUp(it), isTrue);
        it
          ..open(film)
          ..start()
          ..leave(MpvEndFileReason.error, error: MpvError.unknownFormat);
        expect(it.state, PlaybackState.failed);
        expect(isUp(it), isTrue);
        expect(it.windowEvents, isEmpty);
        expect(valuesOf(it.fake, 'force-window'), ['immediate']);
      });
    });

    test('comes up when it is asked for, without a film', () {
      withEngine((it) {
        final hasEnded = watch(it, (engine) => engine.window!.show());
        expect(hasEnded(), isTrue);
        expect(isUp(it), isTrue);
        expect(it.told, isEmpty);
      });
    });

    test('is asked for when no mpv is there: one starts', () {
      withEngine((it) {
        it
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..ask((engine) => engine.window!.show());
        expect(it.fakes, hasLength(2));
        expect(isUp(it), isTrue);
      });
    });

    test('is asked for while mpv starts, and a newer open changes nothing', () {
      withEngine((it) {
        it.tell((fake) => fake.emit(const MpvShutdown()));
        final gate = it.gate = Completer();
        it
          ..ask((engine) => engine.window!.show())
          ..open(film);
        gate.complete();
        it.pass(seconds(1));
        expect(it.fakes, hasLength(2));
        expect(isUp(it), isTrue);
        expect(it.state, PlaybackState.opening);
      });
    });

    test('is asked for when none starts: it ends, and nothing fails', () {
      var starts = 0;
      withEngine(
        (it) {
          it.tell((fake) => fake.emit(const MpvShutdown()));
          final hasEnded = watch(it, (engine) => engine.window!.show());
          expect(hasEnded(), isTrue);
          expect(isUp(it), isFalse);
          expect(it.told, isEmpty);
          it.play(film);
        },
        setUp: (fake) {
          if (++starts == 2) {
            fake.startError = const MpvStartException('No player.');
          }
        },
      );
    });

    test('that goes away by itself has failed what was open', () {
      withEngine((it) {
        PlaybackState? heardIn;
        it.engine.window!.events.listen((_) => heardIn = it.state);
        it
          ..play(film)
          ..tell((_) => it.window.close());
        expect(it.windowEvents, [const WindowLost()]);
        expect(heardIn, PlaybackState.failed);
        expect(it.events, [
          const Failed(
            kind: FailureKind.unknown,
            message: "The player's window went away.",
          ),
        ]);
        expect(it.fake.commandNames, contains('stop'));
        it
          ..leave(MpvEndFileReason.stop)
          ..play(next);
        expect(it.windowEvents, hasLength(1));
      });
    });

    test('asks the app when the viewer closes it, and mpv lives on', () {
      withEngine((it) {
        it
          ..play(film)
          ..tell((fake) => fake.emit(told('p--', 'CLOSE_WIN', binding: close)));
        expect(it.windowEvents, [const WindowCloseRequested()]);
        expect(isUp(it), isTrue);
        expect(it.state, PlaybackState.ready);
        expect(it.fakes, hasLength(1));
      });
    });
  });

  group('hide', () {
    test('stops what plays, and the window goes', () {
      withEngine((it) {
        it.play(film);
        final hasEnded = watch(it, (engine) => engine.window!.hide());
        expect(it.fake.commandNames.last, 'stop');
        if (isWindows) expect(it.win32.calls.last, 'hide 42');
        expect(hasEnded(), isFalse);
        it.leave(MpvEndFileReason.stop);
        expect(hasEnded(), isTrue);
        expect(isUp(it), isFalse);
        expect(it.window.isUp, isFalse);
        expect(it.state, PlaybackState.idle);
        expect(it.windowEvents, isEmpty);
        // Then the next film brings it back.
        it.play(next);
      });
    });

    test('ends an open that waits, and nothing comes after it', () {
      withEngine((it) {
        it.play(film);
        // mpv keeps the old film for a while.
        final opened = watch(
          it,
          (engine) => engine.open(sourceOf(next), budget: BufferBudget.test),
        );
        final shown = watch(it, (engine) => engine.window!.show());
        expect((opened(), shown()), (false, false));
        final hidden = watch(it, (engine) => engine.window!.hide());
        expect((opened(), shown()), (true, true));
        it
          ..ask((engine) => engine.play())
          ..seek(10)
          ..ask((engine) => engine.playback.reopen(seconds(10)))
          ..leave(MpvEndFileReason.stop)
          ..pass(seconds(10));
        expect(hidden(), isTrue);
        expect(it.state, PlaybackState.idle);
        expect(isUp(it), isFalse);
        expect(it.window.isUp, isFalse);
        expect(
          it.fake.commandNames.where((name) => name == 'loadfile'),
          hasLength(2),
        );
        expect(it.fakes, hasLength(1));
        it.play(film);
      });
    });

    test('keeps what was asked of the window before it', () {
      withEngine((it) {
        it.play(film);
        unawaited(it.engine.open(sourceOf(next), budget: BufferBudget.test));
        unawaited(windowOf(it).place(fullscreen: true, title: 'Next'));
        it
          ..ask((engine) => engine.window!.hide())
          ..leave(MpvEndFileReason.stop);
        expect(windowOf(it).isFullscreen, isTrue);
        it.play(film);
        expect(it.fake.properties['fullscreen'], isTrue);
        expect(it.fake.properties['title'], r'$>Next');
      });
    });

    test('takes the window off the screen while mpv hangs', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it.open(next);
        final hasEnded = watch(it, (engine) => engine.window!.hide());
        if (isWindows) {
          expect(it.win32.calls.last, 'hide 42');
          expect(isUp(it), isFalse);
        }
        it.pass(seconds(5.5));
        expect(hasEnded(), isTrue);
        expect(it.state, PlaybackState.idle);
        // Nobody has to hear that this one is gone in the end.
        it.pass(seconds(20));
        expect(it.windowEvents, isEmpty);
        expect(it.events, isEmpty);
        it.play(film);
      });
    });

    test('with nothing open lets go of an empty window', () {
      withEngine((it) {
        it.ask((engine) => engine.window!.hide());
        expect(it.told, isEmpty);
        it.ask((engine) => engine.window!.show());
        final hasEnded = watch(it, (engine) => engine.window!.hide());
        expect(hasEnded(), isTrue);
        expect(isUp(it), isFalse);
        expect(it.window.isUp, isFalse);
      });
    });

    test('twice in a row, and an open right behind it', () {
      withEngine((it) {
        it.play(film);
        unawaited(windowOf(it).hide());
        unawaited(windowOf(it).hide());
        it.open(next);
        // First mpv leaves the old film and its window.
        expect(it.fake.commandNames.last, 'stop');
        it.leave(MpvEndFileReason.stop);
        expect(it.fake.commandNames.last, 'loadfile');
        it
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        expect(it.events, isEmpty);
      });
    });
  });

  group('lost:', () {
    test("a lost mpv's window goes, the next open brings one at its place", () {
      withEngine((it) {
        it.window.size = (frame.width, frame.height);
        it
          ..ask((engine) => engine.window!.place(frame: frame))
          ..play(film);
        final [place] = valuesOf(it.fake, 'geometry').take(1).toList();
        hang(it.fake);
        it.pass(seconds(11));
        expect(it.windowEvents, [const WindowLost()]);
        expect(it.events, [stoppedWorking]);
        expect(isUp(it), isFalse);
        if (isWindows) expect(it.win32.calls.last, 'hide 42');
        it.play(next);
        expect(it.fakes, hasLength(2));
        expect(valuesOf(it.fake, 'geometry').first, place);
        expect(it.windowEvents, hasLength(1));
      });
    });

    test('the window of a film that had failed is told', () {
      withEngine((it) {
        it
          ..play(film)
          ..leave(MpvEndFileReason.error, error: MpvError.unknownFormat);
        expect(it.state, PlaybackState.failed);
        expect(it.windowEvents, isEmpty);
        it.tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.windowEvents, [const WindowLost()]);
        expect(it.events, hasLength(1));
      });
    });

    test('a window that goes during a stop is told', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..ask((engine) => engine.stop())
          ..pass(seconds(11));
        expect(it.windowEvents, [const WindowLost()]);
        expect(it.state, PlaybackState.idle);
        expect(it.events, isEmpty);
      });
    });

    test('an mpv that goes behind the end of a film takes its window along, '
        'and the film is over all the same', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut()
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..pass(seconds(6));
        expect(it.state, PlaybackState.ended);
        expect(it.events, [const Ended()]);
        expect(it.windowEvents, [const WindowLost()]);
        expect(isUp(it), isFalse);
        it.play(next);
        expect(isUp(it), isTrue);
      });
    });

    test('an mpv whose window was not up yet takes none along', () {
      withEngine((it) {
        it
          ..open(film)
          ..load()
          ..tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.events, [stoppedWorking]);
        expect(it.windowEvents, isEmpty);
      });
    });

    test('an mpv that an open meets gives way, and the window comes back', () {
      withEngine((it) {
        it
          ..ask((engine) => engine.window!.place(frame: frame, title: 'One'))
          ..play(film);
        hang(it.fake);
        // The app asks for the title first, and that takes its five seconds.
        it
          ..ask((engine) => engine.window!.place(title: 'Two'))
          ..open(next)
          ..pass(seconds(20));
        expect(it.fakes, hasLength(2));
        expect(isUp(it), isTrue);
        expect(it.state, PlaybackState.opening);
        expect(it.fake.properties['title'], r'$>Two');
        it
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        expect(it.windowEvents, isEmpty);
        expect(it.events, isEmpty);
      });
    });

    test('and that one goes before its window is up: now it is told', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it.open(next);
        final gate = it.gate = Completer();
        it.pass(seconds(11));
        expect(it.fakes, hasLength(2));
        it.window.isSlow = true;
        gate.complete();
        it
          ..pass(seconds(1))
          ..tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.windowEvents, [const WindowLost()]);
        expect(it.events, [stoppedWorking]);
        it
          ..gate = null
          ..play(film);
      });
    });

    for (final isStopped in [false, true]) {
      test('and none comes in its place: that is told too'
          '${isStopped ? ', also behind a stop' : ''}', () {
        var starts = 0;
        withEngine(
          (it) {
            final heardIn = <PlaybackState>[];
            it.engine.window!.events.listen((_) => heardIn.add(it.state));
            it.play(film);
            hang(it.fake);
            it.open(next);
            final gate = it.gate = Completer();
            it.pass(seconds(11));
            if (isStopped) it.ask((engine) => engine.stop());
            expect(it.windowEvents, isEmpty);
            gate.complete();
            it.pass(seconds(1));
            expect(it.windowEvents, [const WindowLost()]);
            expect(heardIn, [
              isStopped ? PlaybackState.idle : PlaybackState.failed,
            ]);
            expect(it.events, [
              if (!isStopped)
                const Failed(kind: FailureKind.unknown, message: 'No player.'),
            ]);
            expect(isUp(it), isFalse);
            it
              ..gate = null
              ..play(film);
            expect(isUp(it), isTrue);
          },
          setUp: (fake) {
            if (++starts == 2) {
              fake.startError = const MpvStartException('No player.');
            }
          },
        );
      });
    }
  });

  for (final opens in [false, true]) {
    test('a window that is asked for while a lost mpv has no successor yet '
        'comes up and stays${opens ? ', and a film plays in it' : ''}', () {
      var starts = 0;
      withEngine(
        (it) {
          it.play(film);
          hang(it.fake);
          it.open(next);
          final gate = it.gate = Completer();
          it
            ..pass(seconds(11))
            ..ask((engine) => engine.window!.show());
          if (opens) it.open(film);
          gate.complete();
          it
            ..gate = null
            ..pass(seconds(1));
          if (opens) {
            it
              ..load()
              ..show(0)
              ..pass(seconds(8));
            expect(it.state, PlaybackState.ready);
          }
          expect(isUp(it), isTrue);
          // The film before took its window along.
          expect(it.windowEvents, [if (!opens) const WindowLost()]);
        },
        setUp: (fake) {
          if (++starts == 2) {
            fake.startError = const MpvStartException('No player.');
          }
        },
      );
    });
  }

  group('what the app draws', () {
    test('the size of the screen is known when ready is told', () {
      withEngine((it) {
        it.window.size = null;
        final sizes = <Size>[];
        it.engine.snapshots
            .where((it) => it.state == PlaybackState.ready)
            .listen((_) => sizes.add(it.engine.osd!.size.value));
        it
          ..open(film)
          ..load()
          ..show(0);
        expect(isUp(it), isTrue);
        expect(it.state, PlaybackState.opening);
        it.tell((_) => it.window.resize(1280, 720));
        expect(it.state, PlaybackState.ready);
        expect(sizes.first, const Size(1280, 720));
      });
    });

    test('a size that mpv never tells holds up only one film', () {
      withEngine((it) {
        it.window.size = null;
        it
          ..open(film)
          ..load()
          ..show(0)
          ..pass(seconds(4.5));
        expect(it.state, PlaybackState.opening);
        it.pass(seconds(1));
        expect(it.state, PlaybackState.ready);
        it.play(next);
      });
    });

    test('controls drawn before the first film show with it', () {
      withEngine((it) {
        unawaited(it.engine.osd!.draw(3, 'the title'));
        it
          ..open(film)
          ..load();
        expect(it.fake.commandNames, isNot(contains('osd-overlay')));
        it.show(0);
        final [overlay] = [
          for (final command in it.fake.commands)
            if (command case ['osd-overlay', final Map<Object?, Object?> args])
              args,
        ];
        expect(overlay, containsPair('data', 'the title'));
        expect(overlay, containsPair('res_x', 1280));
        expect(overlay, containsPair('res_y', 720));
      });
    });

    test('another mpv gets it as well', () {
      withEngine((it) {
        it.play(film);
        unawaited(it.engine.osd!.draw(3, 'the title'));
        it
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..play(next);
        expect(it.fake.commandNames, contains('osd-overlay'));
      });
    });

    test('a held key gets its up when mpv goes', () {
      withEngine((it) {
        it
          ..play(film)
          ..tell((fake) => fake.emit(told('d--', 'RIGHT')));
        // It doesn't quit, so only the engine knows that it is lost.
        hang(it.fake);
        it.pass(seconds(11));
        expect(it.inputs.map(words), ['down RIGHT', 'up RIGHT']);
      });
    });

    test('a drag of the window ends in no click', () {
      withEngine((it) {
        it
          ..play(film)
          ..tell(
            (fake) => fake.emit(told('dm-', 'MBTN_LEFT', place: place(5, 5))),
          )
          ..inputs.clear()
          ..ask((engine) => engine.window!.beginDrag());
        expect(it.fake.commandNames.last, 'begin-vo-dragging');
        expect(it.inputs.map(words).take(2), ['leave', 'up MBTN_LEFT']);
      });
    });
  });

  test('beginDrag and frame wait for nothing', () {
    withEngine((it) {
      it.play(film);
      it.fake.hold('loadfile');
      it.open(next);
      WindowFrame? where;
      it
        ..ask((engine) async => where = await engine.window!.frame())
        ..ask((engine) => engine.window!.beginDrag());
      expect(where, isWindows ? isNotNull : isNull);
      expect(it.fake.commandNames.last, 'begin-vo-dragging');
      it.pass(seconds(11));
    });
  });

  test('dispose with the window up ends in order: window, OSD, mpv', () {
    withEngine((it) {
      it
        ..play(film)
        ..tell((fake) => fake.emit(told('d--', 'RIGHT')));
      final ends = <String>[];
      windowOf(it).events.listen(null, onDone: () => ends.add('window'));
      it.engine.osd!.input.listen((_) => ends.add('osd'));
      it.fake.events.listen(null, onDone: () => ends.add('mpv'));
      it.dispose();
      expect(ends, ['window', 'osd', 'mpv']);
      if (isWindows) expect(it.win32.calls.last, 'hide 42');
      expect(it.inputs.map(words).last, 'up RIGHT');
      expect(it.windowEvents, isEmpty);
      expect(isUp(it), isFalse);
    });
  });

  test('after dispose the window and the drawing do nothing', () {
    withEngine((it) {
      it
        ..play(film)
        ..dispose();
      it.fake.requests.clear();
      it.told.clear();
      final window = windowOf(it);
      for (final call in <Future<void> Function()>[
        () => window.place(title: 'A film', fullscreen: true),
        window.show,
        window.hide,
        window.focus,
        window.minimize,
        () => window.setMaximized(true),
        () => window.setFullscreen(true),
        () => window.setStayOnTop(true),
        window.beginDrag,
        window.frame,
        () => it.engine.osd!.draw(1, 'the title'),
        () => it.engine.osd!.setTextInput(true),
        () => it.engine.osd!.setPointerAutoHide(null),
        () => it.engine.osd!.setPictureInsets(rightFraction: 0.25),
      ]) {
        final hasEnded = watch(it, (_) => call());
        expect(hasEnded(), isTrue);
      }
      expect(it.fake.requests, isEmpty);
      expect(it.fakes, hasLength(1));
      expect(it.told, isEmpty);
      expect(it.windowEvents, isEmpty);
    });
  });

  test('mpv gets the folder with the fonts of the controls', () {
    late FakeMpvClient fake;
    final config = MpvEngineConfig(
      clientFactory: (options) => (fake = FakeMpvClient()).factory(options),
      host: MpvHostInfo(
        platform: MpvPlatform.linux,
        programFolder: '/app',
        fileExists: (path) => path.contains('osd_fonts'),
      ),
    );
    unawaited(MpvPlayerEngine(config).dispose());
    expect(
      fake.initialOptions['osd-fonts-dir'],
      '/app/data/flutter_assets/packages/sky_player_mpv/assets/osd_fonts',
    );
  });
}
