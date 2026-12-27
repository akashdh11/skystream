import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const next = 'https://host.example/next.mkv';

void main() {
  group('a slow mpv:', () => openTests(isQuick: false));
  group('a quick mpv:', () => openTests(isQuick: true));
}

void openTests({required bool isQuick}) {
  void withEngine(
    void Function(EngineUnderTest it) body, {
    void Function(FakeMpvClient fake)? setUp,
  }) => EngineUnderTest.run(body, isQuick: isQuick, setUp: setUp);

  /// What mpv was told to open.
  List<Map<Object?, Object?>> loads(FakeMpvClient fake) => [
    for (final command in fake.commands)
      if (command case ['loadfile', final Map<Object?, Object?> args]) args,
  ];

  group('open', () {
    test('sends loadfile with replace and the start', () {
      withEngine((it) {
        unawaited(
          it.engine.open(
            sourceOf(film),
            start: seconds(90),
            autoPlay: false,
            budget: BufferBudget.test,
          ),
        );
        // At once, before mpv knows of it.
        expect(it.current.state, PlaybackState.opening);
        expect(it.current.paused, isTrue);
        expect(it.position, 90);
        expect(it.fake.commands, isEmpty);

        it.clock.settle();
        final load = loads(it.fake).single;
        expect(load['url'], film);
        expect(load['flags'], 'replace');
        expect(load['options'], containsPair('start', '90.000000'));
        expect(it.fake.sets, [('pause', true)]);
      });
    });

    test('ends when mpv has begun, not when it plays', () {
      withEngine((it) {
        var hasEnded = false;
        it.ask(
          (engine) => engine
              .open(sourceOf(film), budget: BufferBudget.test)
              .whenComplete(() => hasEnded = true),
        );
        expect(hasEnded, isFalse);
        it.start();
        expect(hasEnded, isTrue);
        expect(it.state, PlaybackState.opening);
      });
    });

    test('is ready with the first picture, and the clock runs', () {
      withEngine((it) {
        it
          ..open(film, start: seconds(90))
          ..load()
          ..pass(seconds(0.3));
        // A loaded file is still opening until the first picture.
        expect(it.state, PlaybackState.opening);
        expect(it.position, 90);
        expect(it.current.isSeekable, isTrue);

        it.show(89.5);
        expect(it.state, PlaybackState.ready);
        expect(it.current.duration, seconds(600));
        expect(it.position, 89.5);
        expect(it.current.clock.playing, isTrue);
        expect(it.current.route, 'mpv');
        expect(it.events, isEmpty);
      });
    });

    for (final (what, facts) in [
      ('a film', {'video-params/dw': 1920, 'video-params/dh': 1080}),
      (
        'sound alone',
        {
          'audio-params': {'samplerate': 48000},
        },
      ),
    ]) {
      test('of $what is ready with the first picture, and what follows is '
          'buffering until the first buffer is full', () {
        withEngine((it) {
          it
            ..open(film)
            ..load({...facts, 'paused-for-cache': true})
            ..pass(seconds(1));
          expect(it.state, PlaybackState.opening);
          it
            ..told.clear()
            ..show(0)
            ..pass(seconds(3));
          expect(it.snapshots.map((it) => it.state), [
            PlaybackState.ready,
            PlaybackState.buffering,
          ]);
          expect(it.current.clock.playing, isFalse);

          it.tell(
            (fake) => fake
              ..change('paused-for-cache', false)
              ..change('core-idle', false),
          );
          expect(it.state, PlaybackState.ready);
          expect(it.current.clock.playing, isTrue);
        });
      });
    }

    test('of two quick ones only the second gets to mpv', () {
      withEngine((it) {
        unawaited(it.engine.open(sourceOf(film), budget: BufferBudget.test));
        it.open(next);
        expect(loads(it.fake).map((load) => load['url']), [next]);
      });
    });

    test('takes the place of one that mpv has yet to begin with', () {
      withEngine((it) {
        var hasEnded = false;
        it
          ..ask(
            (engine) => engine
                .open(sourceOf(film), budget: BufferBudget.test)
                .whenComplete(() => hasEnded = true),
          )
          ..open(next)
          ..load()
          ..show(0);
        expect(hasEnded, isTrue);
        expect(loads(it.fake).map((load) => load['url']), [film, next]);
        expect(it.state, PlaybackState.ready);
      });
    });

    test('hears nothing of what mpv still says of the old file', () {
      withEngine((it) {
        it.play(film, time: 100);
        final letGo = it.fake.hold('loadfile');
        it.told.clear();
        it.open(next);
        // The old one ends by itself, just now.
        it
          ..playOut()
          ..land(599)
          ..leave(MpvEndFileReason.eof);
        letGo();
        it.clock.settle();
        expect(it.state, PlaybackState.opening);
        expect(it.position, 0);
        expect(it.current.duration, Duration.zero);
        expect(it.current.isSeekable, isFalse);
        expect(it.events, isEmpty);

        it
          ..load({'duration': 50.0})
          ..show(0);
        expect(it.current.duration, seconds(50));
        expect(it.events, isEmpty);
      });
    });

    test('does not have a paused film play on for a moment', () {
      withEngine((it) {
        it
          ..play(film)
          ..ask((engine) => engine.pause());
        final letGo = it.fake.hold('loadfile');
        it.open(next);
        expect(it.fake.sets, [('pause', false), ('pause', true)]);
        // The viewer wants it to play, and sees that.
        expect(it.current.paused, isFalse);
        letGo();
        it.clock.settle();
        expect(it.fake.sets.last, ('pause', false));
      });
    });

    test('and a pause right behind it is seen', () {
      withEngine((it) {
        it
          ..play(film)
          ..ask((engine) => engine.pause());
        final letGo = it.fake.hold('pause');
        it
          ..open(next)
          ..ask((engine) => engine.pause())
          ..start();
        // mpv tells only what is another value than the one it told last. This
        // one goes to false and back in between.
        letGo();
        it.clock.settle();
        it
          ..load()
          ..show(0);
        expect(it.fake.properties['pause'], isTrue);
        expect(it.current.paused, isTrue);
        expect(it.current.clock.playing, isFalse);
      });
    });

    test('without autoPlay stands at its first picture, until play', () {
      withEngine((it) {
        it
          ..open(film, autoPlay: false)
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        expect(it.current.paused, isTrue);
        expect(it.current.clock.playing, isFalse);
        it.ask((engine) => engine.play());
        expect(it.current.paused, isFalse);
        expect(it.current.clock.playing, isTrue);
      });
    });

    test('and play after it with autoPlay false plays the new source', () {
      withEngine((it) {
        it.play(film);
        unawaited(
          it.engine.open(
            sourceOf(next),
            autoPlay: false,
            budget: BufferBudget.test,
          ),
        );
        it.ask((engine) => engine.play());
        it
          ..load()
          ..show(0);
        expect(it.fake.sets, [
          ('pause', false),
          ('pause', true),
          ('pause', false),
        ]);
        expect(it.current.paused, isFalse);
      });
    });

    test('has a pause made meanwhile land on the new source', () {
      withEngine((it) {
        it
          ..play(film)
          ..open(next)
          ..ask((engine) => engine.pause());
        // It waits for the new file.
        expect(it.fake.sets, [('pause', false), ('pause', false)]);
        it.start();
        expect(it.fake.sets.last, ('pause', true));
      });
    });

    test('has the picks made meanwhile win', () {
      withEngine((it) {
        it
          ..open(film)
          ..ask((engine) => engine.playback.pick({'aid': 3}))
          ..ask((engine) => engine.playback.pick({'aid': 2, 'sid': 'no'}))
          ..start();
        expect(it.fake.sets, [('pause', false)]);
        it.load();
        expect(it.fake.sets.skip(1), [('aid', 2), ('sid', 'no')]);

        // What is picked later goes out at once.
        it.ask((engine) => engine.playback.pick({'aid': 1}));
        expect(it.fake.sets.last, ('aid', 1));

        // And nothing of that is left for the next film.
        it
          ..open(next)
          ..load();
        expect(it.fake.sets.last, ('pause', false));
      });
    });

    test('of an address that is a list plays its first entry only', () {
      withEngine((it) {
        it
          ..open('https://host.example/list.pls')
          ..start()
          ..leave(MpvEndFileReason.redirect);
        expect(it.state, PlaybackState.opening);
        expect(it.fake.commandNames, ['loadfile', 'playlist-clear']);
        it
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        expect(it.fake.commandNames, ['loadfile', 'playlist-clear']);
      });
    });
  });

  group('an open fails', () {
    test('when mpv cannot start, and completes', () {
      var isBroken = true;
      withEngine(
        setUp: (fake) => fake.startError = isBroken
            ? const MpvStartException('The player library is missing.')
            : null,
        (it) {
          var hasEnded = false;
          it.ask(
            (engine) => engine
                .open(sourceOf(film), budget: BufferBudget.test)
                .then((_) => hasEnded = true),
          );
          expect(hasEnded, isTrue);
          expect(it.state, PlaybackState.failed);
          expect(it.events, [
            const Failed(
              kind: FailureKind.unknown,
              message: 'The player library is missing.',
            ),
          ]);
          expect(it.clock.timers, 0);

          // The next one tries again.
          isBroken = false;
          it.play(next);
          expect(it.fakes, hasLength(2));
        },
      );
    });

    test('when mpv does not start within 30 seconds, and completes', () {
      withEngine((it) {
        it.tell((fake) => fake.emit(const MpvShutdown()));
        // The next one hangs.
        it.gate = Completer();
        var hasEnded = false;
        it
          ..ask(
            (engine) => engine
                .open(sourceOf(film), budget: BufferBudget.test)
                .then((_) => hasEnded = true),
          )
          ..pass(seconds(29.95));
        expect(hasEnded, isFalse);
        expect(it.state, PlaybackState.opening);
        it.pass(seconds(0.05));
        expect(hasEnded, isTrue);
        expect(it.state, PlaybackState.failed);
        expect(it.events, [
          const Failed(
            kind: FailureKind.unknown,
            message: 'The player does not start.',
          ),
        ]);
        expect(it.clock.timers, 0);

        // The next open tries again.
        it
          ..gate = null
          ..play(next);
        expect(it.fakes, hasLength(3));
      });
    });

    test('when the player must not open it, and the last film ends', () {
      withEngine((it) {
        it
          ..play(film)
          ..open('edl://host.example/a');
        expect(it.state, PlaybackState.failed);
        final failure = it.events.single as Failed;
        expect(failure.kind, FailureKind.unsupported);
        expect(it.fake.commandNames, ['loadfile', 'stop']);
        it.leave(MpvEndFileReason.stop);
      });
    });

    test('when mpv does not take it on', () {
      withEngine((it) {
        it.fake.errors['loadfile'] = MpvError.invalidParameter;
        it.open(film);
        expect(it.state, PlaybackState.failed);
        expect(it.events.single, isA<Failed>());
        expect(it.fake.commandNames, ['loadfile', 'stop']);
      });
    });

    test('when nothing comes of it, and says why without an address', () {
      withEngine((it) {
        void loseConnection() => it
          ..start()
          ..told.clear()
          // The line comes in one go with the end of the file, and behind it.
          ..fake.emit(
            const MpvLogMessage(
              prefix: 'curl',
              level: 'error',
              text: 'Connection refused: $film?token=1',
            ),
          )
          ..leave(MpvEndFileReason.error, error: MpvError.loadingFailed);
        it.open(film);
        loseConnection();
        // It is worth another try.
        it.pass(seconds(1.25));
        expect(it.told, isEmpty);
        loseConnection();
        expect(it.told, [
          isA<PlayerSnapshot>().having(
            (it) => it.state,
            'state',
            PlaybackState.failed,
          ),
          const Failed(
            kind: FailureKind.network,
            message: 'Connection refused: https://…',
          ),
        ]);
        expect(it.clock.timers, 0);
      });
    });

    test('for a list with nothing in it', () {
      withEngine((it) {
        it
          ..open('https://host.example/list.pls')
          ..start()
          ..tell(
            (fake) => fake.emit(
              const MpvEndFile(entryId: 1, reason: MpvEndFileReason.redirect),
            ),
          );
        expect((it.events.single as Failed).kind, FailureKind.source);
      });
    });

    test('for a list that names itself', () {
      withEngine((it) {
        it
          ..open('https://host.example/list.pls')
          ..start()
          ..leave(MpvEndFileReason.stop);
        expect((it.events.single as Failed).kind, FailureKind.source);
      });
    });

    test('not for what the film before it did', () {
      withEngine((it) {
        it
          ..play(film)
          ..open(next)
          ..tell(
            (fake) => fake.emit(
              const MpvLogMessage(
                prefix: 'curl',
                level: 'error',
                text: 'The old one broke off',
              ),
            ),
          )
          ..start()
          ..leave(MpvEndFileReason.error, error: MpvError.unknownFormat);
        expect(it.events, [
          const Failed(
            kind: FailureKind.source,
            message: 'unrecognized file format',
          ),
        ]);
      });
    });

    test('and then play, pause and a seek start nothing', () {
      withEngine((it) {
        it
          ..play(film)
          ..leave(MpvEndFileReason.error, error: MpvError.loadingFailed);
        final failed = it.current;
        it.fake.requests.clear();
        it
          ..ask((engine) => engine.play())
          ..ask((engine) => engine.pause())
          ..seek(5)
          ..ask((engine) => engine.seekToLiveEdge())
          ..pass(seconds(2));
        expect(it.current, failed);
        expect(it.fake.requests, isEmpty);
        expect(it.events, hasLength(1));
      });
    });
  });

  group('the end', () {
    test('comes once, and stays', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut();
        expect(it.state, PlaybackState.ended);
        expect(it.current.clock.playing, isFalse);
        expect(it.position, 600);
        expect(it.clock.timers, 0);
        it
          ..ask((engine) => engine.play())
          ..ask((engine) => engine.pause())
          ..leave(MpvEndFileReason.eof)
          ..pass(seconds(2));
        expect(it.state, PlaybackState.ended);
        expect(it.current.duration, seconds(600));
        expect(it.events, [const Ended()]);
      });
    });

    test('does not come again when mpv seeks by itself behind it', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut()
          // A setting has changed, so mpv goes over the last of it again.
          ..tell((fake) => fake.change('eof-reached', false))
          ..land(599.5);
        expect(it.state, PlaybackState.ended);
        it.playOut();
        expect(it.events, [const Ended()]);
        expect(it.clock.timers, 0);
      });
    });

    test('is decided before it is shown', () {
      withEngine((it) {
        it.play(film, time: 300);
        final letGo = it.fake.hold('eof-reached');
        // The line that explains it comes behind it.
        it.tell(
          (fake) => fake
            ..change('eof-reached', true)
            ..emit(
              const MpvLogMessage(
                prefix: 'curl',
                level: 'error',
                text: 'HTTP error 403',
              ),
            ),
        );
        expect(it.state, PlaybackState.ready);
        letGo();
        it.clock.settle();
        expect(it.state, PlaybackState.failed);
        expect((it.events.single as Failed).kind, FailureKind.expired);
        expect(
          it.snapshots.map((it) => it.state),
          isNot(contains(PlaybackState.ended)),
        );
      });
    });

    test('comes again only once the film is there again', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut()
          ..seek(60);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 60);
        it
          ..tell((fake) => fake.change('eof-reached', false))
          ..land(60);
        expect(it.state, PlaybackState.ready);
        expect(it.events, [const Ended()]);
        // The clock runs again, too.
        it.pass(seconds(1));
        expect(it.position, closeTo(61, 0.1));

        it
          ..seek(599)
          ..land(599)
          ..playOut();
        expect(it.events, [const Ended(), const Ended()]);
      });
    });
  });

  group('the picture', () {
    test('tells its size behind the snapshot that has it', () {
      withEngine((it) {
        it
          ..open(film)
          ..told.clear()
          ..load({'video-params/dw': 1920, 'video-params/dh': 800})
          ..show(0);
        final at = it.told.indexOf(const VideoSizeChanged(1920, 800));
        expect(
          it.told.take(at).last,
          isA<PlayerSnapshot>()
              .having((it) => it.videoWidth, 'width', 1920)
              .having((it) => it.videoHeight, 'height', 800),
        );
        expect(it.events, hasLength(1));

        it.tell(
          (fake) => fake
            ..change('video-params/dw', 640)
            ..change('video-params/dh', 480),
        );
        it.pass(seconds(1));
        expect(it.events.skip(1), [const VideoSizeChanged(640, 480)]);
      });
    });

    test('keeps a size told while other answers are on their way', () {
      withEngine((it) {
        it.open(film);
        // The last of what is asked when the file is loaded.
        final letGo = it.fake.hold('file-format');
        it
          ..load()
          ..tell(
            (fake) => fake
              ..change('video-params/dw', 1920)
              ..change('video-params/dh', 1080),
          );
        letGo();
        it.clock.settle();
        it.show(0);
        expect(it.current.videoWidth, 1920);
        expect(it.current.videoHeight, 1080);
      });
    });

    test('tells what decodes it, and what does so instead', () {
      withEngine((it) {
        const video = {
          'id': 1,
          'type': 'video',
          'selected': true,
          'decoder': 'hevc',
        };
        it.play(
          film,
          facts: {
            'track-list': [video],
            'hwdec-current': 'vaapi',
          },
        );
        DecoderSelected decoder({required bool hardware}) => DecoderSelected(
          type: TrackType.video,
          name: 'hevc',
          hardware: hardware,
        );
        final told = it.events.whereType<DecoderSelected>();
        expect(told, [decoder(hardware: true)]);
        it.tell((fake) => fake.change('hwdec-current', 'no'));
        expect(told.skip(1), [decoder(hardware: false)]);
      });
    });
  });

  group('stop', () {
    test('lets go of the film, then says so', () {
      withEngine((it) {
        it
          ..ask((engine) => engine.setRate(1.5))
          ..play(film, time: 30)
          ..ask((engine) => engine.stop());
        expect(it.fake.commandNames.last, 'stop');
        expect(it.state, PlaybackState.ready);
        it.leave(MpvEndFileReason.stop);
        expect(it.current.state, PlaybackState.idle);
        expect(it.current.clock.rate, 1.5);
        expect(it.position, 0);
        expect(it.events, isEmpty);
        expect(it.clock.timers, 0);
      });
    });

    test('right behind an open is no lost mpv', () {
      withEngine((it) {
        unawaited(it.engine.open(sourceOf(film), budget: BufferBudget.test));
        it
          ..ask((engine) => engine.stop())
          ..pass(seconds(20));
        expect(it.state, PlaybackState.idle);
        expect(it.losses, isEmpty);

        // Nor when mpv has taken the film on already.
        it
          ..open(film)
          ..ask((engine) => engine.stop())
          ..pass(seconds(20));
        expect(it.state, PlaybackState.idle);
        expect(it.losses, isEmpty);
        it.play(next);
      });
    });

    test('that another open overtakes shows nothing', () {
      withEngine((it) {
        it
          ..play(film)
          ..told.clear();
        unawaited(it.engine.stop());
        it
          ..open(next)
          ..load()
          ..show(0);
        expect(it.snapshots.map((it) => it.state).toSet(), {
          PlaybackState.opening,
          PlaybackState.ready,
        });
      });
    });

    test('by somebody else shows too', () {
      withEngine((it) {
        it
          ..play(film, time: 30)
          ..leave(MpvEndFileReason.stop);
        expect(it.state, PlaybackState.idle);
        expect(it.events, isEmpty);
        expect(it.clock.timers, 0);
      });
    });
  });

  group('what outlives a film', () {
    test('goes to mpv, and shows', () {
      withEngine((it) {
        it
          ..ask((engine) => engine.setVolume(0.57))
          ..ask((engine) => engine.setRate(1.25));
        expect(it.state, PlaybackState.idle);
        expect(it.current.volume, 0.57);
        expect(it.current.clock.rate, 1.25);

        it.play(film);
        expect(it.current.volume, 0.57);
        expect(it.current.clock.rate, 1.25);
        it.pass(seconds(1));
        expect(it.position, closeTo(1.25, 0.1));
      });
    });

    test('are the engine options too', () {
      withEngine((it) {
        it.ask(
          (engine) => engine.configure(
            const EngineOptions(toneMapping: ToneMapping.hable),
          ),
        );
        expect(it.fake.sets, contains(('tone-mapping', 'hable')));
      });
    });

    test('holds up no film', () {
      withEngine((it) {
        it.fake.hold('volume');
        it
          ..ask((engine) => engine.setVolume(0.5))
          ..open(film);
        expect(it.fake.sets, [('volume', 50.0), ('pause', false)]);
        expect(it.fake.commandNames, ['loadfile']);
      });
    });
  });

  group('the engine', () {
    test('takes back multi-key ClearKey when FFmpeg is an old one', () {
      withEngine(setUp: (fake) => fake.properties['ffmpeg-version'] = '7.1.1', (
        it,
      ) {
        expect(it.engine.capabilities.clearKeyMultiKey, isFalse);
        expect(it.events, [CapabilitiesChanged(it.engine.capabilities)]);
      });
      withEngine((it) {
        expect(it.engine.capabilities.clearKeyMultiKey, isTrue);
        expect(it.events, isEmpty);
      });
    });

    test('does nothing more once it is disposed of', () {
      withEngine((it) {
        it
          ..play(film)
          ..told.clear()
          ..dispose();
        expect(it.fake.isDestroyed, isTrue);
        expect(it.told, isEmpty);

        final errors = <Object>[];
        for (final call in [
          it.engine.play,
          it.engine.stop,
          it.engine.dispose,
        ]) {
          unawaited(call().catchError((Object error) => errors.add(error)));
        }
        it.clock.settle();
        expect(errors, [isStateError, isStateError, isStateError]);
      });
    });

    test('can be disposed of while a film opens', () {
      withEngine((it) {
        it
          ..open(film)
          ..dispose();
        expect(it.fake.isDestroyed, isTrue);
      });
    });

    test('can be disposed of while mpv starts, which ends that one too', () {
      withEngine((it) {
        it.tell((fake) => fake.emit(const MpvShutdown()));
        final gate = it.gate = Completer();
        var hasEnded = false;
        it
          ..ask(
            (engine) => engine
                .open(sourceOf(film), budget: BufferBudget.test)
                .whenComplete(() => hasEnded = true),
          )
          ..dispose();
        expect(hasEnded, isTrue);
        expect(it.clock.timers, 0);
        gate.complete();
        it.clock.settle();
        expect(it.fake.isDestroyed, isTrue);
        expect(it.fake.requests, isEmpty);
      });
    });

    test('prints what mpv logs without an address', () {
      final lines = <String?>[];
      final print = debugPrint;
      debugPrint = (line, {wrapWidth}) => lines.add(line);
      addTearDown(() => debugPrint = print);
      withEngine((it) {
        it.tell(
          (fake) => fake.emit(
            const MpvLogMessage(
              prefix: 'curl',
              level: 'warn',
              text: 'Slow: $film?token=1',
            ),
          ),
        );
      });
      expect(lines, [
        // What the made-up one refuses.
        'mpv: mpv has no track-change-ahead',
        'mpv: [curl] warn: Slow: https://…',
      ]);
    });
  });
}
