import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';

void main() {
  group('a slow mpv:', () => seekTests(isQuick: false));
  group('a quick mpv:', () => seekTests(isQuick: true));
}

void seekTests({required bool isQuick}) {
  void withFilm(void Function(EngineUnderTest it) body, {double time = 10}) =>
      EngineUnderTest.run(isQuick: isQuick, (it) {
        it.play(film, time: time);
        body(it);
      });

  /// The seeks mpv was asked for.
  List<List<Object?>> seeks(FakeMpvClient fake) => [
    for (final command in fake.commands)
      if (command.first == 'seek') command,
  ];

  group('a seek', () {
    test('shows its target at once, until it has landed', () {
      withFilm((it) {
        unawaited(it.engine.seekTo(seconds(300)));
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 300);
        expect(it.current.clock.playing, isFalse);
        expect(seeks(it.fake), isEmpty);

        it.clock.settle();
        expect(seeks(it.fake), [
          ['seek', 300.0, 'absolute+exact'],
        ]);
        // It plays on at the old place for a moment.
        it.pass(seconds(0.6));
        expect(it.position, 300);
        it.land(299.9);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 299.9);
        it.pass(seconds(1));
        expect(it.position, closeTo(300.9, 0.1));
      });
    });

    test('to a keyframe uses absolute+keyframes', () {
      withFilm((it) {
        it.seek(300, mode: SeekMode.keyframe);
        expect(seeks(it.fake), [
          ['seek', 300.0, 'absolute+keyframes'],
        ]);
      });
    });

    test('waits its turn, and of three that wait only the last goes out', () {
      withFilm((it) {
        final letGo = it.fake.hold('pause');
        it.ask((engine) => engine.pause());
        for (final target in [100.0, 200.0, 300.0]) {
          it.seek(target);
        }
        expect(seeks(it.fake), isEmpty);
        expect(it.position, 300);
        letGo();
        it.clock.settle();
        expect(seeks(it.fake), [
          ['seek', 300.0, 'absolute+exact'],
        ]);
      });
    });

    test('is not ended by the landing of an earlier one', () {
      withFilm((it) {
        it
          ..seek(100)
          ..tell((fake) => fake.emit(const MpvSeek()))
          ..seek(300)
          // The first one lands behind the answer to the second.
          ..show(100);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 300);
        it.land(300);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 300);
      });
    });

    test('that comes while the first one lands is not ended by it', () {
      withFilm((it) {
        it
          ..seek(100)
          ..tell((fake) => fake.emit(const MpvSeek()));
        final letGo = it.fake.hold('seek');
        it
          ..seek(300)
          ..show(100);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 300);
        letGo();
        it.clock.settle();
        expect(it.position, 300);
        it.land(300);
        expect(it.state, PlaybackState.ready);
      });
    });

    test('mpv drops ends where the film was', () {
      withFilm((it) {
        // An answer, and nothing else.
        it
          ..seek(300)
          ..pass(seconds(0.9));
        expect(it.position, 300);
        it.pass(seconds(0.4));
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(11.3, 0.1));
      });
    });

    test('mpv refuses ends where the film was', () {
      withFilm((it) {
        it.fake.errors['seek'] = MpvError.command;
        it.seek(300);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 10);
      });
    });

    test('does nothing where nothing can be seeked', () {
      EngineUnderTest.run(isQuick: isQuick, (it) {
        it.seek(5);
        expect(it.told, isEmpty);

        it.play(film, facts: nowhere);
        final playing = it.current;
        it.seek(5);
        expect(it.current, playing);
        expect(seeks(it.fake), isEmpty);
      });
    });

    group('in a film that comes only as a whole', () {
      // mpv holds 40 s to 60 s of it, and calls it one that can't be seeked.
      // Asked for a part its server says no, once at [start] or in the test.
      void whileItPlays(
        void Function(EngineUnderTest it) body, {
        bool isAsked = true,
        Duration? start,
      }) => EngineUnderTest.run(isQuick: isQuick, (it) {
        it.play(
          film,
          start: start,
          time: 50,
          facts: {
            'seekable': false,
            'demuxer-cache-state': cacheOf(60, start: 40),
          },
        );
        if (isAsked) {
          it
            ..seek(500)
            ..answers(sendsPart: false);
        }
        it.fake.commands.clear();
        expect(it.current.isSeekable, isTrue);
        body(it);
      });

      const question = ['curl-ask', 'part'];

      test('goes to what mpv holds', () {
        whileItPlays((it) {
          it
            ..seek(42)
            ..seek(58);
          expect(seeks(it.fake), [
            ['seek', 42.0, 'absolute+exact'],
            ['seek', 58.0, 'absolute+exact'],
          ]);
        });
      });

      test('goes nowhere ahead of that', () {
        whileItPlays((it) {
          final playing = it.current;
          it.seek(100);
          expect(it.current.state, playing.state);
          expect(it.position, closeTo(50, 1));
          expect(it.fake.commands, isEmpty);
        });
      });

      test('begins anew where it was to go behind it', () {
        whileItPlays((it) {
          it.seek(5);
          expect(it.fake.commandNames, ['loadfile']);
          expect(it.position, 0);
        });
      });

      test('begins at its start also behind a seek under way', () {
        whileItPlays((it) {
          it
            ..seek(42)
            ..seek(5);
          expect(it.fake.commands.last, [
            'loadfile',
            containsPair('options', isNot(contains('start'))),
          ]);
          expect(it.position, 0);
        });
      });

      test('can still be gone through while it begins anew', () {
        whileItPlays((it) {
          it
            ..told.clear()
            ..seek(5)
            ..fake.commands.clear()
            // Some of it is there, but no group of pictures is whole yet.
            ..load({
              'seekable': false,
              'demuxer-cache-state': {'cache-end': 8.0},
            })
            ..show(0)
            ..pass(seconds(2));
          expect(it.state, PlaybackState.ready);
          expect(it.snapshots.map((it) => it.isSeekable).toSet(), {true});
          it.fake.commands.clear();
          it.seek(30);
          expect(it.fake.commands, isEmpty);
          it
            ..show(3)
            ..seek(1);
          expect(it.fake.commandNames, ['loadfile']);
        });
      });

      test('goes nowhere until the film that begins anew is up', () {
        whileItPlays((it) {
          it
            ..seek(5)
            ..fake.commands.clear()
            // What mpv held of the file before.
            ..seek(50);
          expect(it.position, 0);
          it
            ..load({'seekable': false})
            ..show(0);
          expect(it.state, PlaybackState.ready);
          expect(it.position, 0);
          expect(seeks(it.fake), isEmpty);
        });
      });

      // mpv goes no farther than to the newest key picture, and the film is
      // there, and plays, beyond that.
      test('goes to the newest key picture for what lies behind that', () {
        whileItPlays((it) {
          it
            ..tell(
              (fake) => fake.change('demuxer-cache-state', {
                ...cacheOf(48, start: 40),
                'cache-end': 60.0,
              }),
            )
            ..pass(seconds(1));
          expect(it.current.bufferedFrom, seconds(40));
          it.seek(49);
          expect(it.fake.commandNames, ['seek']);
          expect(it.position, closeTo(48, 0.01));
          it
            ..land(48)
            ..fake.commands.clear()
            // Not back to that picture for a place that lies ahead.
            ..show(50)
            ..seek(55);
          expect(it.fake.commands, isEmpty);
        });
      });

      test('goes anywhere once its server has sent a part of it', () {
        for (final target in [5.0, 300.0]) {
          whileItPlays(isAsked: false, (it) {
            it.seek(target);
            // Nothing shows until the server has answered.
            expect(it.fake.commands, [question]);
            expect(it.position, closeTo(50, 1));
            it.answers(sendsPart: true);
            expect(it.fake.commandNames, ['curl-ask', 'loadfile']);
            expect(it.fake.commands.last, [
              'loadfile',
              containsPair(
                'options',
                containsPair('start', contains('${target.toInt()}')),
              ),
            ]);
            expect(it.position, target);

            it
              ..start()
              ..load()
              ..show(target)
              ..fake.commands.clear()
              ..seek(200);
            expect(it.fake.commandNames, ['seek']);
          });
        }
      });

      test('asks its server once, and goes where it was sent last', () {
        whileItPlays(isAsked: false, (it) {
          it
            ..seek(300)
            ..seek(400)
            ..answers(sendsPart: true);
          expect(it.fake.commandNames, ['curl-ask', 'loadfile']);
          expect(it.position, 400);
        });
        whileItPlays(isAsked: false, (it) {
          it
            ..seek(300)
            ..seek(42)
            ..answers(sendsPart: true);
          expect(it.fake.commandNames, ['curl-ask', 'seek']);
          expect(it.position, 42);
        });
      });

      test('opens it again once, whatever mpv makes of it', () {
        whileItPlays(isAsked: false, (it) {
          it
            ..seek(300)
            ..answers(sendsPart: true)
            ..start()
            ..load({'seekable': false})
            ..show(0)
            ..pass(seconds(5));
          expect(it.fake.commandNames, ['curl-ask', 'loadfile']);
        });
      });

      test('asks again at the next jump when nobody has answered', () {
        whileItPlays(isAsked: false, (it) {
          it
            ..seek(300)
            ..pass(seconds(4));
          expect(it.position, closeTo(54, 1));
          it
            ..answers(sendsPart: true)
            ..seek(300);
          expect(it.fake.commands, [question, question]);
          expect(it.position, closeTo(54, 1));
          // An mpv of the system doesn't know the question.
          it
            ..pass(seconds(4))
            ..fake.errors['curl-ask'] = MpvError.invalidParameter
            ..seek(5);
          expect(it.fake.commandNames.last, 'loadfile');
          expect(it.position, 0);
        });
      });

      group('and began at its start, not where it was to,', () {
        final isOnlyWhole = isA<Failed>().having(
          (it) => it.kind,
          'kind',
          FailureKind.wholeFileOnly,
        );

        void whileItAsks(void Function(EngineUnderTest it) body) =>
            EngineUnderTest.run(isQuick: isQuick, (it) {
              it
                ..open(film, start: seconds(90))
                ..load({'seekable': false, 'file-format': 'mkv'})
                ..show(0)
                ..pass(seconds(1));
              expect(it.fake.commands.last, question);
              // It has yet to say that it plays, or where, or that it fails.
              expect(it.state, PlaybackState.opening);
              expect(it.position, 90);
              expect(it.events, isEmpty);
              it.fake.commands.clear();
              body(it);
            });

        test('goes to its place once a part has come', () {
          whileItAsks((it) {
            it.answers(sendsPart: true);
            expect(it.fake.commandNames, ['loadfile']);
            expect(it.position, 90);
            it
              ..start()
              ..load({'seekable': true, 'file-format': 'mkv'})
              ..show(90);
            expect(it.state, PlaybackState.ready);
            expect(it.events.whereType<Failed>(), isEmpty);
          });
        });

        test('fails when none comes, or no answer', () {
          whileItAsks((it) {
            it.answers(sendsPart: false);
            expect(it.events.whereType<Failed>().single, isOnlyWhole);
          });
          whileItAsks((it) {
            it.pass(seconds(3));
            expect(it.events.whereType<Failed>().single, isOnlyWhole);
          });
        });

        test('fails when mpv finds no way there after all', () {
          whileItAsks((it) {
            it
              ..answers(sendsPart: true)
              ..start()
              ..load({'seekable': false, 'file-format': 'mkv'})
              ..show(0)
              ..pass(seconds(1));
            expect(it.events.whereType<Failed>().single, isOnlyWhole);
            expect(it.fake.commandNames, isNot(contains('curl-ask')));
          });
        });
      });

      test('follows the thumb no farther, and goes there when it is gone', () {
        whileItPlays(isAsked: false, (it) {
          it
            ..ask((engine) => engine.setScrubbing(true))
            ..seek(300)
            ..answers(sendsPart: true);
          expect(it.fake.commandNames, isNot(contains('loadfile')));
          it.ask((engine) => engine.setScrubbing(false));
          expect(it.fake.commandNames.last, 'loadfile');
          expect(it.position, 300);
        });
      });

      test('stays where it is while the thumb is behind what mpv holds', () {
        whileItPlays((it) {
          it
            ..ask((engine) => engine.setScrubbing(true))
            ..seek(5);
          expect(it.fake.commandNames, isNot(contains('loadfile')));
        });
      });
    });

    test('stays inside of the film', () {
      withFilm((it) {
        it
          ..seek(-3)
          ..seek(5000);
        expect(seeks(it.fake), [
          ['seek', 0.0, 'absolute+exact'],
          ['seek', 599.9, 'absolute+exact'],
        ]);
      });
    });

    test('made while the file opens goes out once it is loaded', () {
      withFilm((it) {
        it
          ..ask((engine) => engine.playback.reopen(seconds(10)))
          ..start()
          ..seek(300);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 300);
        expect(seeks(it.fake), isEmpty);

        // A pause behind it does not wait for the file.
        it.ask((engine) => engine.pause());
        expect(it.fake.sets.last, ('pause', true));

        it.tell(
          (fake) => fake
            ..properties.addAll({'duration': 600.0, 'seekable': true})
            ..fileLoaded(),
        );
        expect(seeks(it.fake), [
          ['seek', 300.0, 'absolute+exact'],
        ]);
        // The picture of the start comes first.
        it.show(10);
        expect(it.position, 300);
        it.land(300);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 300);
      });
    });

    test('made before the first picture goes out at once', () {
      EngineUnderTest.run(isQuick: isQuick, (it) {
        it
          ..open(film)
          ..load()
          ..pass(seconds(0.3))
          ..seek(300);
        expect(it.state, PlaybackState.opening);
        expect(it.position, 300);
        expect(seeks(it.fake), hasLength(1));
        it.show(0);
        // Its picture is there, but it isn't the one that is wanted.
        expect(it.state, isNot(PlaybackState.ready));
        expect(it.position, 300);
        it.land(300);
        expect(it.state, PlaybackState.ready);
      });
    });

    test('ends with the next open', () {
      withFilm((it) {
        it
          ..seek(300)
          ..play('https://host.example/next.mkv')
          ..pass(seconds(2));
        expect(it.position, closeTo(2, 0.1));
        expect(it.state, PlaybackState.ready);
      });
    });
  });

  group('scrubbing', () {
    test('goes to keyframes, and ends with one exact seek', () {
      withFilm((it) {
        it
          ..ask((engine) => engine.setScrubbing(true))
          ..seek(100)
          ..seek(200);
        unawaited(it.engine.seekTo(seconds(300)));
        it.ask((engine) => engine.setScrubbing(false));
        expect(seeks(it.fake), [
          ['seek', 100.0, 'absolute+keyframes'],
          ['seek', 200.0, 'absolute+keyframes'],
          ['seek', 300.0, 'absolute+exact'],
        ]);
        it.seek(400);
        expect(seeks(it.fake).last, ['seek', 400.0, 'absolute+exact']);
      });
    });

    test('without a seek ends with none', () {
      withFilm((it) {
        it
          ..ask((engine) => engine.setScrubbing(true))
          ..ask((engine) => engine.setScrubbing(false));
        expect(seeks(it.fake), isEmpty);
      });
    });

    test('ends with the next open', () {
      withFilm((it) {
        it
          ..ask((engine) => engine.setScrubbing(true))
          ..seek(100)
          ..play('https://host.example/next.mkv')
          ..seek(200);
        expect(seeks(it.fake).last, ['seek', 200.0, 'absolute+exact']);
      });
    });
  });

  test('a film holds less of itself when memory gets short, and the next one '
      'begins so if it still is', () {
    EngineUnderTest.run(isQuick: isQuick, (it) {
      const mib = 1 << 20;
      const most = 'demuxer-max-bytes', mostBehind = 'demuxer-max-back-bytes';
      List<Object> sets(String name) => [
        for (final (option, value) in it.fake.sets)
          if (option == 'file-local-options/$name') value,
      ];
      Object? opensWith(String name) {
        final load = it.fake.commands.lastWhere((it) => it[0] == 'loadfile');
        return ((load[1]! as Map)['options']! as Map)[name];
      }

      final budget = BufferBudget.test.copyWith(
        maxBytes: 512 * mib,
        backBuffer: seconds(30),
        maxBuffer: seconds(60),
      );
      Map<String, Object?> held(int bytes) => {
        'demuxer-cache-state': {...cacheOf(20), 'total-bytes': bytes},
      };
      it
        ..memory = (total: 8192 * mib, free: 4096 * mib)
        ..play(film, budget: budget, facts: held(400 * mib))
        ..pass(seconds(35));
      expect(opensWith(most), '${437 * mib}');
      expect(sets(most), isEmpty);
      it
        ..memory = (total: 8192 * mib, free: 200 * mib)
        ..pass(seconds(25));
      const half = 200 * mib;
      expect(sets(most), ['${half - half ~/ 3}']);
      expect(sets(mostBehind), ['${half ~/ 3}']);
      // It is still on its way down.
      it.pass(seconds(60));
      expect(sets(most), hasLength(1));
      it
        ..fake.properties.addAll(held(half))
        ..pass(seconds(15));
      expect(sets(most).last, '${half ~/ 2 - half ~/ 2 ~/ 3}');
      // What the first one held is free again, but for what has to stay free.
      it
        ..memory = (total: 8192 * mib, free: 500 * mib)
        ..play('https://host.example/next.mkv', budget: budget);
      const room = 188 * mib;
      expect(opensWith(most), '${room - room ~/ 3}');
    });
  });

  test('more has to be there after each stall, for five minutes', () {
    EngineUnderTest.run(isQuick: isQuick, (it) {
      List<Object> waits() => [
        for (final (name, value) in it.fake.sets)
          if (name == 'cache-pause-wait') value,
      ];
      void stands(bool waits) => it
        ..tell(
          (fake) => fake
            ..change('paused-for-cache', waits)
            ..change('core-idle', waits),
        )
        ..pass(seconds(5));
      final budget = BufferBudget.test.copyWith(
        startBuffer: seconds(1),
        maxBuffer: seconds(60),
        afterRebuffer: seconds(3),
      );
      it.play(film, budget: budget);
      // The first picture shows, and the first buffer still fills.
      stands(true);
      stands(false);
      expect(waits(), ['3.000000']);
      for (var stall = 0; stall < 4; stall++) {
        stands(true);
        stands(false);
      }
      final grown = ['3.000000', '6.000000', '10.000000', '15.000000'];
      expect(waits(), grown);
      // A seek isn't one, and changes nothing about them.
      it
        ..seek(100)
        ..land(100)
        ..pass(seconds(5));
      expect(waits(), [...grown, '1.000000', '15.000000']);
      it.pass(const Duration(minutes: 5));
      expect(waits().last, '3.000000');
      // Another film begins anew.
      stands(true);
      stands(false);
      expect(waits().last, '6.000000');
      it
        ..play('https://host.example/next.mkv', budget: budget)
        ..pass(seconds(5));
      expect(waits().last, '3.000000');
    });
  });

  test('less has to be there after a stall than after a seek', () {
    EngineUnderTest.run(isQuick: isQuick, (it) {
      List<Object> waits() => [
        for (final (name, value) in it.fake.sets)
          if (name == 'cache-pause-wait') value,
      ];
      final budget = BufferBudget.test.copyWith(
        startBuffer: seconds(3),
        afterRebuffer: seconds(5),
      );
      it
        ..open(film, budget: budget)
        ..load({'paused-for-cache': true})
        ..show(0)
        ..pass(seconds(1));
      // The first buffer still fills.
      expect(it.state, PlaybackState.buffering);
      expect(waits(), isEmpty);
      it
        ..tell(
          (fake) => fake
            ..change('paused-for-cache', false)
            ..change('core-idle', false),
        )
        ..pass(seconds(0.3));
      expect(waits(), ['5.000000']);

      it.seek(100);
      expect(waits(), ['5.000000', '3.000000']);
      // The seek goes out behind it.
      final requests = it.fake.requests;
      expect(
        requests.lastIndexOf('command seek'),
        greaterThan(requests.lastIndexOf('set cache-pause-wait')),
      );
      it
        ..land(100)
        ..pass(seconds(0.3));
      expect(waits(), ['5.000000', '3.000000', '5.000000']);
    });
  });
}
