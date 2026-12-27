import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const next = 'https://host.example/next.mkv';

const stopped = Failed(
  kind: FailureKind.unknown,
  message: 'The player stopped working.',
);

void main() {
  group('a slow mpv:', () => lostTests(isQuick: false));
  group('a quick mpv:', () => lostTests(isQuick: true));
}

void lostTests({required bool isQuick}) {
  void withEngine(void Function(EngineUnderTest it) body) =>
      EngineUnderTest.run(body, isQuick: isQuick);

  /// mpv answers nothing any more.
  void hang(FakeMpvClient fake) {
    for (final name in [
      'loadfile',
      'stop',
      'seek',
      'pause',
      'mpv-version',
      'time-pos',
      'duration',
      'demuxer-cache-state',
      'eof-reached',
      'paused-for-cache',
    ]) {
      fake.hold(name);
    }
  }

  Object? startOf(FakeMpvClient fake) => switch (fake.commands.last) {
    ['loadfile', {'options': final Map<Object?, Object?> options}] =>
      options['start'],
    _ => null,
  };

  group('an mpv that is lost', () {
    test('is told of once, with Failed, and the next open starts another', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.losses, [false]);
        expect(it.state, PlaybackState.failed);
        expect(it.position, 10);
        expect(it.events, [stopped]);
        expect(it.clock.timers, 0);
        it
          ..pass(seconds(20))
          ..play(next);
        expect(it.fakes, hasLength(2));
        expect(it.losses, [false]);
        expect(it.events, [stopped]);
      });
    });

    test('behind the end of the film costs nothing', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut()
          ..tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.losses, [false]);
        expect(it.state, PlaybackState.ended);
        // It can only be opened again.
        expect(it.current.isSeekable, isFalse);
        expect(it.events, [const Ended()]);
        expect(it.clock.timers, 0);
        it.play(next);
        expect(it.fakes, hasLength(2));
      });
    });

    test('while nothing is open fails nothing', () {
      withEngine((it) {
        it.tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.losses, [false]);
        expect(it.told, isEmpty);
        it.play(film);
        expect(it.fakes, hasLength(2));
      });
    });

    test('because it hangs while a film plays fails that film', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it.pass(seconds(9));
        expect(it.losses, isEmpty);
        it.pass(seconds(2));
        expect(it.losses, [false]);
        expect(it.events, [stopped]);
      });
    });

    test('keeps nobody waiting who disposes of the engine', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it.pass(seconds(11));
        expect(it.losses, [false]);
        it.dispose();
      });
    });
  });

  group('an mpv is not lost', () {
    test('that answers late', () {
      withEngine((it) {
        it.play(film);
        final letGo = it.fake.hold('time-pos');
        it.pass(seconds(8));
        letGo();
        it.pass(seconds(8));
        expect(it.losses, isEmpty);
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(16, 0.2));
      });
    });

    test('that has much to say', () {
      withEngine((it) {
        it.play(film);
        for (var i = 0; i < 50; i++) {
          it
            ..tell(
              (fake) => fake.emit(
                MpvLogMessage(prefix: 'ffmpeg', level: 'warn', text: '$i'),
              ),
            )
            ..pass(seconds(0.25));
        }
        expect(it.losses, isEmpty);
      });
    });
  });

  group('an open that meets a dead mpv', () {
    test('goes on with a new one, and nobody hears of it', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..told.clear()
          ..open(next, start: seconds(90))
          ..pass(seconds(11));
        expect(it.fakes, hasLength(2));
        expect(it.losses, [true]);
        expect(startOf(it.fake), '90.000000');
        it
          ..load()
          ..show(90);
        expect(it.state, PlaybackState.ready);
        expect(it.events, isEmpty);
        expect(it.snapshots.map((it) => it.state).toSet(), {
          PlaybackState.opening,
          PlaybackState.ready,
        });
        // It was opened once in each.
        expect(it.fake.commandNames, ['loadfile']);
      });
    });

    test('goes on with a new one when that one only keeps its film', () {
      withEngine((it) {
        it
          ..play(film)
          ..open(next)
          ..pass(seconds(7));
        expect(it.losses, [true]);
        expect(it.fakes, hasLength(2));
        it
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        expect(it.events, isEmpty);
      });
    });

    test('takes along what was asked for meanwhile', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..open(next)
          ..ask((engine) => engine.pause())
          ..ask((engine) => engine.setVolume(0.5))
          ..ask((engine) => engine.playback.pick({'aid': 2}))
          ..pass(seconds(11));
        expect(it.fakes, hasLength(2));
        it
          ..load()
          ..show(0);
        expect(it.current.paused, isTrue);
        expect(it.current.volume, 0.5);
        expect(it.fake.sets, contains(('aid', 2)));
        expect(it.fake.sets.where((it) => it.$1 == 'pause'), [('pause', true)]);
      });
    });

    test('is one that was opened again: it keeps its place and its pause', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..ask((engine) => engine.pause());
        hang(it.fake);
        it
          ..ask((engine) => engine.playback.reopen(seconds(100)))
          ..seek(300)
          ..pass(seconds(11));
        expect(it.losses, [true]);
        expect(startOf(it.fake), '300.000000');
        it
          ..load()
          ..show(300);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 300);
        expect(it.current.paused, isTrue);
        expect(it.current.duration, seconds(600));
        expect(it.fake.commandNames, ['loadfile']);
      });
    });

    test('and then a second one fails', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..open(next)
          ..pass(seconds(11));
        expect(it.losses, [true]);
        it.tell((fake) => fake.emit(const MpvShutdown()));
        expect(it.losses, [true, false]);
        expect(it.events, [stopped]);
        expect(it.clock.timers, 0);
      });
    });

    test('and is overtaken opens only the newer film', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..open('https://host.example/other.mkv')
          ..pass(seconds(3))
          ..open(next)
          ..pass(seconds(11));
        expect(it.losses, [true]);
        final [command] = it.fake.commands;
        expect((command.last! as Map)['url'], next);
        it
          ..load()
          ..show(0);
      });
    });
  });

  group('a stop', () {
    test('on a dead mpv ends in idle', () {
      withEngine((it) {
        it.play(film);
        hang(it.fake);
        it
          ..ask((engine) => engine.stop())
          ..pass(seconds(11));
        expect(it.state, PlaybackState.idle);
        expect(it.losses, [false]);
        expect(it.events, isEmpty);
        expect(it.clock.timers, 0);
        it.play(next);
        expect(it.fakes, hasLength(2));
      });
    });

    test('ends in idle when mpv keeps its film', () {
      withEngine((it) {
        it
          ..play(film)
          ..ask((engine) => engine.stop())
          ..pass(seconds(5.5));
        expect(it.state, PlaybackState.ready);
        it.pass(seconds(1));
        expect(it.state, PlaybackState.idle);
        expect(it.losses, [false]);
      });
    });
  });
}
