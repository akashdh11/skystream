import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

/// The media controls of the system, joined to the engine.
void main() {
  group('a slow mpv:', () => controlsTests(isQuick: false));
  group('a quick mpv:', () => controlsTests(isQuick: true));
}

const film = 'https://a.test/film.mkv';
const next = 'https://a.test/next.mkv';
const third = 'https://a.test/third.mkv';
const channel = 'https://a.test/live.m3u8';
const episode = MediaMetadata(
  title: 'Episode 2',
  subtitle: 'A series',
  hasNext: true,
  hasPrevious: true,
);

/// The film's length in the tests' harness, in seconds.
const length = 600.0;

/// What Windows' own controls do to mpv when they are pressed.
extension on EngineUnderTest {
  void pressPause({required bool isPaused}) => tell(
    (fake) => fake
      ..change('pause', isPaused)
      ..properties['core-idle'] = isPaused,
  );

  /// mpv goes to [time]: it says so before it gets there.
  void jump(double time) => tell((fake) {
    fake
      ..properties['time-pos'] = time
      ..properties['core-idle'] = true
      ..change('eof-reached', time == length)
      ..emit(const MpvSeek());
  });

  void arrive(double time) {
    jump(time);
    tell((fake) => fake.change('eof-reached', false));
    show(time);
  }

  /// There is no chapter behind the last one.
  void pressNext() => jump(length);
  void pressPrevious() => jump(0.25);

  Iterable<RemoteCommand> get commands => events.whereType();
  Iterable<PlaybackState> get states => snapshots.map((it) => it.state);

  /// The places mpv was told to go to.
  Iterable<Object?> get sought => [
    for (final command in fake.commands)
      if (command case ['seek', final time, ...]) time,
  ];
  Iterable<Object> written(String property) => [
    for (final (name, value) in fake.sets)
      if (name == property) value,
  ];
}

void controlsTests({required bool isQuick}) {
  void onLinux(void Function(EngineUnderTest it) body) =>
      EngineUnderTest.run(body, isQuick: isQuick, platform: MpvPlatform.linux);

  /// With an episode that plays at 100 s, and has a neighbour on each side.
  void onWindows(
    void Function(EngineUnderTest it) body, {
    MediaMetadata metadata = episode,
  }) => EngineUnderTest.run(isQuick: isQuick, platform: MpvPlatform.windows, (
    it,
  ) {
    it
      ..ask((engine) => engine.setMediaMetadata(metadata))
      ..open(film, start: seconds(100))
      ..load()
      ..arrive(100)
      ..pass(seconds(3))
      ..told.clear();
    body(it);
  });

  group('a computer that goes to sleep', () {
    void onEach(void Function(EngineUnderTest it) body) {
      for (final platform in [MpvPlatform.windows, MpvPlatform.linux]) {
        EngineUnderTest.run(body, isQuick: isQuick, platform: platform);
      }
    }

    /// It says so, and may sleep when mpv has paused.
    void sleeps(EngineUnderTest it) {
      var maySleep = false;
      it
        ..tell((_) => it.sleep.onSleep().then((_) => maySleep = true))
        ..tell((_) {});
      expect(maySleep, isTrue);
    }

    test('pauses the film first, and says so to the app once', () {
      onEach((it) {
        it.play(film);
        it.told.clear();
        sleeps(it);
        expect(it.fake.properties['pause'], isTrue);
        expect((it.state, it.current.paused), (PlaybackState.ready, true));
        expect(it.commands, const [
          RemoteCommand(RemoteAction.pause, handled: true),
        ]);
      });
    });

    test('leaves the film in its pause when it wakes, until somebody goes '
        'on', () {
      onEach((it) {
        it.play(film);
        sleeps(it);
        it
          ..slept = const Duration(hours: 8)
          ..pass(seconds(30));
        expect(it.current.paused, isTrue);
        it.ask((engine) => engine.play());
        expect(it.current.paused, isFalse);
      });
    });

    test('pauses a film that is still being opened', () {
      onEach((it) {
        it
          ..open(film)
          ..tell((_) => unawaited(it.sleep.onSleep()))
          ..load()
          ..show(0);
        expect((it.state, it.current.paused), (PlaybackState.ready, true));
      });
    });

    test('says nothing of a film that is paused, over or gone', () {
      onEach((it) {
        it
          ..play(film)
          ..ask((engine) => engine.pause())
          ..told.clear();
        sleeps(it);
        it
          ..ask((engine) => engine.play())
          ..playOut();
        sleeps(it);
        it
          ..ask((engine) => engine.stop())
          ..leave(MpvEndFileReason.stop);
        sleeps(it);
        expect(it.commands, isEmpty);
      });
    });

    test('is listened to for as long as there is a film', () {
      onEach((it) {
        it.play(film);
        expect(it.sleep.isWatched, isTrue);
        it
          ..ask((engine) => engine.stop())
          ..leave(MpvEndFileReason.stop);
        expect(it.sleep.isWatched, isFalse);
        it.play(next);
        expect(it.sleep.isWatched, isTrue);
        it.dispose();
        expect(it.sleep.isWatched, isFalse);
      });
    });
  });

  group("a desktop's controls", () {
    test('are told of what opens, plays, stops and ends', () {
      onLinux((it) {
        it.ask(
          (engine) => engine.open(
            sourceOf(film),
            budget: BufferBudget.test,
            metadata: episode,
          ),
        );
        it
          ..load()
          ..show(0)
          ..ask(
            (engine) =>
                engine.setMediaMetadata(const MediaMetadata(title: 'Changed')),
          )
          ..play(next)
          ..ask((engine) => engine.stop())
          ..leave(MpvEndFileReason.stop)
          ..play(film)
          ..ask((engine) => engine.window!.hide())
          ..leave(MpvEndFileReason.stop)
          ..dispose();
        expect(it.controls.told, [
          '"Episode 2"',
          'opened, opening',
          'ready',
          '"Changed"',
          // What was set last goes on.
          'opened, opening',
          'ready',
          'closed',
          'opened, opening',
          'ready',
          'closed',
          'disposed',
        ]);
      });
    });

    test('do not hear that a film is opened again', () {
      onLinux((it) {
        it
          ..play(film)
          ..controls.told.clear()
          ..ask((engine) => engine.playback.reopen(seconds(50)))
          ..load()
          ..show(50);
        expect(it.controls.told, ['buffering', 'ready']);
      });
    });

    test('ask the app, and bring the window to the front', () {
      onLinux((it) {
        it
          ..play(film)
          ..told.clear();
        const command = RemoteCommand(RemoteAction.pause);
        it.controls
          ..onCommand(command)
          ..onRaise();
        it.clock.settle();
        expect(it.commands, [command]);
        expect(it.current.paused, isFalse);
        expect(it.fake.requests, contains('get focused'));
      });
    });
  });

  group("Windows' controls", () {
    test('show the title of the film from before it opens', () {
      onWindows((it) {
        expect(it.written('force-media-title'), [
          'Player',
          'Episode 2 \u2013 A series',
        ]);
        final requests = it.fake.requests;
        expect(
          requests.lastIndexOf('set force-media-title'),
          lessThan(requests.indexOf('command loadfile')),
        );
        // Another mpv gets it, too.
        it
          ..tell((fake) => fake.emit(const MpvShutdown()))
          ..play(next);
        expect(it.fakes, hasLength(2));
        expect(it.written('force-media-title'), ['Episode 2 \u2013 A series']);
      });
    });

    test('offer the neighbours by chapters, in every film', () {
      const both = [
        {'time': 0.25},
        {'time': 0.5},
      ];
      onWindows((it) {
        expect(it.written('chapter-list'), [both]);
        // mpv forgets them with each file.
        it
          ..ask((engine) => engine.playback.reopen(seconds(50)))
          ..load()
          ..show(50);
        expect(it.written('chapter-list'), [both, both]);
        it.play(next);
        expect(it.written('chapter-list'), [both, both, both]);
        // The film has told of more only now.
        it.tell((fake) => fake.change('chapters', 12));
        expect(it.written('chapter-list'), hasLength(4));
        it.tell((fake) => fake.change('chapters', 2));
        expect(it.written('chapter-list'), hasLength(4));

        it.ask(
          (engine) => engine.setMediaMetadata(
            const MediaMetadata(title: 'Episode 1', hasNext: true),
          ),
        );
        expect(it.written('chapter-list').last, [
          {'time': 0.25},
        ]);
        it.ask(
          (engine) =>
              engine.setMediaMetadata(const MediaMetadata(title: 'A film')),
        );
        expect(it.written('chapter-list').last, isEmpty);
      });
    });

    test("leave a film's own chapters where there are no neighbours", () {
      onWindows(metadata: const MediaMetadata(title: 'A film'), (it) {
        it.tell((fake) => fake.change('chapters', 12));
        expect(it.written('chapter-list'), isEmpty);
      });
    });

    test('pause and go on, and the app hears of it', () {
      onWindows((it) {
        it.pressPause(isPaused: true);
        expect(it.commands, [
          const RemoteCommand(RemoteAction.pause, handled: true),
        ]);
        // The snapshot goes first.
        expect(it.told.last, isA<RemoteCommand>());
        expect(it.current.paused, isTrue);
        it
          ..told.clear()
          ..pass(seconds(1))
          ..pressPause(isPaused: false);
        expect(it.commands, [
          const RemoteCommand(RemoteAction.play, handled: true),
        ]);
        expect(it.current.paused, isFalse);
      });
    });

    test('stop the film, and the app hears of it', () {
      onWindows((it) {
        it.leave(MpvEndFileReason.stop);
        expect(it.state, PlaybackState.idle);
        expect(
          it.told.last,
          const RemoteCommand(RemoteAction.stop, handled: true),
        );
      });
    });

    test('move the film with their slider', () {
      onWindows((it) {
        it.jump(300);
        // As with a seek of the app's.
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 300);
        expect(it.told.last, isA<RemoteCommand>());
        it.show(300);
        expect(it.commands, [
          RemoteCommand(
            RemoteAction.seekTo,
            position: seconds(300),
            handled: true,
          ),
        ]);
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(300, 0.1));
        expect(it.sought, isEmpty);
      });
    });

    for (final (name, action) in [
      ('next', RemoteAction.next),
      ('previous', RemoteAction.previous),
    ]) {
      test('ask for the $name one, and the film stays where it was', () {
        onWindows((it) {
          final position = it.position;
          action == RemoteAction.next ? it.pressNext() : it.pressPrevious();
          expect(it.commands, [RemoteCommand(action)]);
          expect(it.sought, [closeTo(position, 0.3)]);
          it
            ..arrive(it.sought.single! as double)
            ..pass(seconds(1));
          expect(it.states, isNot(contains(PlaybackState.ended)));
          expect(it.events.whereType<Ended>(), isEmpty);
          expect(it.state, PlaybackState.ready);
          expect(it.position, closeTo(position + 1, 0.4));
          for (final snapshot in it.snapshots) {
            expect(snapshot.clock.anchor.inSeconds, inInclusiveRange(100, 110));
          }
        });
      });

      test('ask for the $name one once more behind the end', () {
        onWindows((it) {
          it
            ..seek(599)
            ..arrive(599)
            ..playOut();
          expect(it.state, PlaybackState.ended);
          it.told.clear();
          action == RemoteAction.next ? it.pressNext() : it.pressPrevious();
          it.pass(seconds(1));
          // Next goes nowhere from there.
          expect(it.commands, [
            if (action == RemoteAction.previous) RemoteCommand(action),
          ]);
          expect(it.state, PlaybackState.ended);
          expect(it.events.whereType<Ended>(), isEmpty);
        });
      });
    }

    test('let nobody move the film where it or the app says no', () {
      const canSeek = 'user-data/media-controls/can-seek';
      onWindows((it) {
        // Not before the first picture.
        expect(it.written(canSeek), [false, true]);
        it.ask(
          (engine) => engine.setMediaMetadata(
            const MediaMetadata(title: 'Episode 2', canSeek: false),
          ),
        );
        expect(it.written(canSeek), [false, true, false]);
        it.ask((engine) => engine.setMediaMetadata(episode));
        expect(it.written(canSeek).last, isTrue);
        // The next film comes in one answer.
        it.play(next, facts: nowhere);
        expect(it.current.isSeekable, isFalse);
        expect(it.written(canSeek).last, isFalse);
      });
    });

    test('say that a film is over, and that the next one plays', () {
      const isOver = 'user-data/media-controls/is-over';
      onWindows((it) {
        expect(it.written(isOver), isEmpty);
        it
          ..seek(599)
          ..arrive(599)
          ..playOut();
        expect(it.state, PlaybackState.ended);
        expect(it.written(isOver), [true]);
        it.play(next);
        expect(it.written(isOver), [true, false]);
      });
    });

    test('do not repeat or shuffle, whatever is pressed', () {
      onWindows((it) {
        it
          ..tell((fake) => fake.change('loop-file', 'inf'))
          ..tell((fake) => fake.change('shuffle', true));
        expect(it.written('loop-file'), [false]);
        expect(it.written('shuffle'), [false]);
        expect(it.commands, isEmpty);
      });
    });

    test('press nothing where the app or the engine asks', () {
      onWindows((it) {
        it
          ..ask((engine) => engine.pause())
          ..pass(seconds(1))
          ..ask((engine) => engine.play())
          ..seek(200)
          ..arrive(200)
          ..seek(250, mode: SeekMode.keyframe)
          ..arrive(247.5)
          ..ask((engine) => engine.setScrubbing(true))
          ..seek(300)
          ..arrive(298)
          ..ask((engine) => engine.setScrubbing(false))
          ..arrive(300)
          ..ask((engine) => engine.pause())
          ..ask(
            (engine) => engine.configure(
              const EngineOptions(deinterlace: DeinterlaceMode.on),
            ),
          )
          ..arrive(300)
          ..ask((engine) => engine.frameStep())
          ..tell((fake) => fake.change('pause', false))
          ..tell((fake) => fake.change('pause', true))
          ..ask((engine) => engine.playback.reopen(seconds(50)))
          ..load()
          ..arrive(50)
          ..ask((engine) => engine.play())
          ..play(next, start: seconds(20), time: 20)
          ..arrive(20)
          ..ask((engine) => engine.stop());
        expect(it.commands, isEmpty);
      });
    });

    for (final (what, call) in <(String, void Function(EngineUnderTest it))>[
      ('another film', (it) => it.open(third)),
      ('a stop', (it) => it.ask((engine) => engine.stop())),
    ]) {
      test('press nothing when $what comes while one opens', () {
        onWindows((it) {
          // mpv has said yes to it, and still leaves the one before.
          it.open(next);
          final goOn = it.fake.hold(what == 'a stop' ? 'stop' : 'loadfile');
          call(it);
          it
            ..leave(MpvEndFileReason.stop)
            ..tell((fake) => fake.startFile());
          goOn();
          it.clock.settle();
          it
            ..leave(MpvEndFileReason.stop)
            ..pass(seconds(1));
          expect(it.commands, isEmpty);
        });
      });
    }

    for (final (name, press) in <(String, void Function(EngineUnderTest it))>[
      ('Next', (it) => it.pressNext()),
      ('Previous', (it) => it.pressPrevious()),
      ('the slider', (it) => it.jump(300)),
    ]) {
      for (final isBefore in [true, false]) {
        final when = isBefore ? 'right before' : 'right after';
        test('and $name $when the app opens the next film moves neither', () {
          onWindows((it) {
            // mpv takes its time to say where it is.
            final goOn = it.fake.hold('time-pos');
            final load = it.fake.hold('loadfile');
            if (isBefore) press(it);
            it.open(next);
            if (!isBefore) press(it);
            goOn();
            it.clock.settle();
            load();
            it.clock.settle();
            it
              ..load()
              ..show(0)
              ..pass(seconds(1));
            expect(it.sought, isEmpty);
            expect(it.commands, isEmpty);
            expect(it.position, closeTo(1, 0.3));
            // The next press counts.
            it.pressNext();
            expect(it.commands, [const RemoteCommand(RemoteAction.next)]);
          });
        });
      }
    }

    test('press nothing where mpv decodes in another way', () {
      onWindows((it) {
        for (final options in const [
          EngineOptions(decoderMode: DecoderMode.swPlusHw),
          EngineOptions(compressor: AudioCompressor()),
        ]) {
          it.ask((engine) => engine.configure(options));
          // It goes to where it is, and nobody has looked for almost a tick.
          it
            ..arrive((it.fake.properties['time-pos']! as double) + 0.24)
            ..pass(seconds(3));
        }
        expect(it.commands, isEmpty);
      });
    });

    test("count in the app's time, not in that of mpv", () {
      onWindows((it) {
        // A live stream counts on at its edge, where mpv begins anew.
        it
          ..play(
            channel,
            isLive: true,
            time: 90,
            facts: {'duration': 100.0, 'demuxer-cache-state': cacheOf(100)},
          )
          ..pass(seconds(3))
          ..ask((engine) => engine.seekToLiveEdge())
          ..load({'duration': 60.0, 'demuxer-cache-state': cacheOf(60)})
          ..show(50)
          ..pass(seconds(3))
          ..told.clear();
        final ahead = it.position - (it.fake.properties['time-pos']! as double);
        expect(ahead, greaterThan(30));

        it.jump(20);
        final RemoteCommand(:action, :position) = it.commands.single;
        expect(action, RemoteAction.seekTo);
        expect(position!.inMilliseconds / 1000, closeTo(20 + ahead, 0.3));
        it
          ..show(20)
          ..pass(seconds(3))
          ..jump(60);
        expect(it.commands.last, const RemoteCommand(RemoteAction.next));
        expect(it.sought.last, closeTo(23, 0.3));
        expect(it.position, closeTo(23 + ahead, 0.3));
      });
    });

    test('are looked into before a jump shows', () {
      onWindows((it) {
        // mpv takes its time to say where it is.
        final goOn = it.fake.hold('time-pos');
        it
          ..pressNext()
          ..pass(seconds(1));
        expect(it.told, isEmpty);
        goOn();
        it.clock.settle();
        expect(it.commands, [const RemoteCommand(RemoteAction.next)]);
        expect(it.states, isNot(contains(PlaybackState.ended)));
      });
    });
  });
}
