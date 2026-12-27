import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const channel = 'https://host.example/live.m3u8';

/// What mpv says of a playlist without its last line that has [first] as its
/// first part and is [end] seconds long. It was fetched [fetches] times, and has
/// [dropped] some of its parts since the first one. [left] of them aren't read to
/// their end.
Map<String, Object?> listed({
  required int first,
  required double end,
  int fetches = 1,
  bool dropped = false,
  int left = 6,
}) => {
  'duration': end,
  'demuxer-cache-state': cacheOf(end),
  'file-format': 'hls',
  'metadata/by-key/hls_list':
      'index=0 first=$first parts=6 length=$end target=6.000 ends=0 '
      'dropped=${dropped ? 1 : 0} left=$left fetches=$fetches',
};

void main() {
  group('a slow mpv:', () => reopenTests(isQuick: false));
  group('a quick mpv:', () => reopenTests(isQuick: true));
}

/// Plays the [length] seconds that a playlist without its last line names, though
/// its parts end at [end]. mpv waits there for more.
void _playToItsEnd(
  EngineUnderTest it, {
  required double length,
  required double end,
  int left = 1,
}) {
  for (var fetches = 2; fetches < 7; fetches++) {
    it
      ..tell(
        (fake) => listed(
          first: 0,
          end: length,
          fetches: fetches,
        ).forEach(fake.change),
      )
      ..pass(seconds(6));
  }
  it
    ..seek(end - 1.1)
    ..tell((fake) {
      final facts = listed(first: 0, end: length, fetches: 7, left: left);
      facts['demuxer-cache-state'] = cacheOf(end);
      facts.forEach(fake.change);
    })
    ..land(end - 1.1)
    ..pass(seconds(1))
    ..tell(
      (fake) => fake
        ..change('core-idle', true)
        ..change('paused-for-cache', true),
    )
    ..pass(seconds(1));
}

bool hasOption(Map<Object?, Object?> options, String of) =>
    '${options['demuxer-lavf-o']}'.split(',').contains(of);

void reopenTests({required bool isQuick}) {
  void withEngine(void Function(EngineUnderTest it) body) =>
      EngineUnderTest.run(body, isQuick: isQuick);

  /// The `start` of every film mpv was told to open. Null: wherever mpv begins by
  /// itself, at the edge of a playlist without its last line.
  List<Object?> starts(FakeMpvClient fake) => [
    for (final command in fake.commands)
      if (command case [
        'loadfile',
        {'options': final Map<Object?, Object?> it},
      ])
        it['start'] ??
            (hasOption(it, 'live_start_index=0') ? '0.000000' : null),
  ];

  group('a film that is opened again', () {
    test('keeps its duration although mpv repeats nothing', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..told.clear()
          ..ask((engine) => engine.playback.reopen(seconds(120)));
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 120);
        expect(starts(it.fake), [null, '120.000000']);

        // The new file has the very same values, so mpv tells none of them.
        it
          ..tell((fake) => fake.endFile(MpvEndFileReason.stop))
          ..tell((fake) => fake.startFile())
          ..tell((fake) => fake.fileLoaded())
          ..show(119.5);
        expect(it.state, PlaybackState.ready);
        expect(it.position, 119.5);
        expect(it.snapshots.map((it) => (it.duration, it.isSeekable)).toSet(), {
          (seconds(600), true),
        });
        expect(
          it.snapshots.map((it) => it.state),
          isNot(contains(PlaybackState.opening)),
        );
        expect(it.events, isEmpty);
      });
    });

    test('keeps the pause and the picks', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..ask((engine) => engine.pause())
          ..ask((engine) => engine.playback.pick({'aid': 2, 'vid': 1}))
          ..ask((engine) => engine.playback.pick({'aid': 3}));
        it.fake.sets.clear();
        it
          ..ask((engine) => engine.playback.reopen(seconds(100)))
          ..start();
        // mpv's own pause outlives the file.
        expect(it.fake.sets, isEmpty);
        it.load();
        expect(it.fake.sets, [('aid', 3), ('vid', 1)]);
        it.show(100);
        expect(it.state, PlaybackState.ready);
        expect(it.current.paused, isTrue);
        expect(it.current.clock.playing, isFalse);
      });
    });

    test('is read as HLS until its file is there, if that is what it is', () {
      withEngine((it) {
        it
          ..open('https://host.example/play.php')
          ..start()
          ..tell(
            (fake) => fake
              ..emit(
                const MpvLogMessage(
                  prefix: 'ffmpeg',
                  level: 'error',
                  text:
                      'Not detecting m3u8/hls with non standard extension and '
                      'non standard mime type',
                ),
              )
              ..endFile(MpvEndFileReason.redirect),
          );
        List<Object?> taken() => [
          for (final (name, value) in it.fake.sets)
            if (name == 'demuxer-lavf-format') value,
        ];
        expect(starts(it.fake), hasLength(2));

        // The film is opened once more while mpv still says what the file is.
        final letGo = it.fake.hold('file-format');
        it
          ..load()
          ..ask((engine) => engine.playback.reopen(seconds(100)));
        expect(starts(it.fake), hasLength(3));
        letGo();
        it.clock.settle();
        expect(taken(), isEmpty);

        // A subtitle from outside would be read as HLS from here on.
        it.load();
        expect(taken(), ['']);
      });
    });

    test('plays on for a viewer who said so behind a step', () {
      withEngine((it) {
        it
          ..play(film)
          ..ask((engine) => engine.pause())
          ..pass(seconds(1))
          ..ask((engine) => engine.frameStep());
        final letGo = it.fake.hold('pause');
        it
          ..ask((engine) => engine.play())
          ..ask((engine) => engine.playback.reopen(seconds(50)));
        letGo();
        it.clock.settle();
        it
          ..load()
          ..show(50);
        expect(it.fake.properties['pause'], isFalse);
        expect(it.current.paused, isFalse);
      });
    });

    test('goes where a seek under way goes', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..seek(300)
          ..ask((engine) => engine.playback.reopen(seconds(100)));
        expect(starts(it.fake).last, '300.000000');
        expect(it.position, 300);
        it
          ..load()
          ..show(300);
        expect(it.state, PlaybackState.ready);
        expect(it.fake.commandNames.where((it) => it == 'seek'), hasLength(1));
      });
    });

    test('again and again goes where the last one goes', () {
      withEngine((it) {
        it.play(film, time: 100);
        for (var i = 1; i <= 6; i++) {
          it
            ..ask((engine) => engine.playback.reopen(seconds(100 + i)))
            ..pass(seconds(0.3));
          // mpv begins with some of them, but no picture comes.
          if (i.isEven) it.start();
        }
        expect(it.position, 106);
        expect(it.state, PlaybackState.buffering);
        it
          ..load()
          ..show(106)
          ..pass(seconds(11));
        expect(starts(it.fake).last, '106.000000');
        expect(it.state, PlaybackState.ready);
        expect(it.losses, isEmpty);
        expect(it.events, isEmpty);
      });
    });

    test('while it still opens begins as it was to begin', () {
      withEngine((it) {
        it
          ..open(film, start: seconds(90), autoPlay: false)
          ..ask((engine) => engine.playback.reopen(seconds(5)));
        expect(it.state, PlaybackState.opening);
        expect(starts(it.fake), ['90.000000', '90.000000']);
        it
          ..load()
          ..show(90);
        expect(it.state, PlaybackState.ready);
        expect(it.current.paused, isTrue);
      });
    });

    test('goes on after its end, and looks after itself again', () {
      withEngine((it) {
        it
          ..play(film, time: 599)
          ..playOut()
          ..ask((engine) => engine.playback.reopen(seconds(50)));
        expect(it.state, PlaybackState.buffering);
        expect(it.clock.timers, greaterThan(0));
        it
          ..load()
          ..show(50)
          ..pass(seconds(1));
        expect(it.position, closeTo(51, 0.1));
        expect(it.events, [const Ended()]);
      });
    });

    test('is not, once it has failed or nothing is open', () {
      withEngine((it) {
        it.ask((engine) => engine.playback.reopen(seconds(5)));
        expect(it.fake.commands, isEmpty);
        it
          ..play(film)
          ..leave(MpvEndFileReason.error, error: MpvError.loadingFailed);
        it.fake.commands.clear();
        it.ask((engine) => engine.playback.reopen(seconds(5)));
        expect(it.fake.commands, isEmpty);
        expect(it.state, PlaybackState.failed);
      });
    });
  });

  group('a live stream', () {
    test('has no duration and a window', () {
      withEngine((it) {
        it.play(
          channel,
          isLive: true,
          time: 4,
          facts: {'duration': 24.0, 'demuxer-cache-state': cacheOf(24)},
        );
        expect(it.current.isLive, isTrue);
        expect(it.current.duration, Duration.zero);
        expect(it.current.isSeekable, isTrue);
        expect(it.current.seekableStart, Duration.zero);
        expect(it.current.seekableEnd, seconds(24));
        expect(it.current.atLiveEdge, isTrue);
      });
    });

    test('shows by a playlist that grows, without a hint', () {
      withEngine((it) {
        it.play(
          channel,
          facts: {
            'duration': 18.0,
            'demuxer-cache-state': cacheOf(18),
            'file-format': 'hls',
          },
        );
        expect(it.current.isLive, isFalse);
        // It may still be a film.
        expect(it.current.duration, Duration.zero);
        it.pass(seconds(0.6));
        expect(it.current.isLive, isFalse);
        // What there is can be gone to already.
        expect(it.current.isSeekable, isTrue);
        expect(it.current.seekableStart, Duration.zero);
        expect(it.current.seekableEnd, seconds(15));
        // A part of two seconds comes every two seconds.
        for (var end = 20.0; end <= 100 && !it.current.isLive; end += 2) {
          it
            ..tell((fake) {
              fake.properties
                ..['duration'] = end
                ..['demuxer-cache-state'] = cacheOf(end);
            })
            ..pass(seconds(2));
          expect(it.current.duration, Duration.zero);
        }
        expect(it.current.isLive, isTrue);
        expect(it.current.isSeekable, isTrue);
        expect(it.current.seekableEnd, greaterThanOrEqualTo(seconds(78)));
      });
    });

    /// Its playlist comes again without the first part it had.
    void drop(EngineUnderTest it) => it
      ..tell(
        (fake) => listed(
          first: 1235,
          end: 36,
          fetches: 2,
          dropped: true,
        ).forEach(fake.change),
      )
      ..pass(seconds(0.5));

    test('is live as soon as its playlist drops its first part', () {
      withEngine((it) {
        it.play(channel, time: 30, facts: listed(first: 1234, end: 36));
        expect(it.current.isLive, isFalse);
        expect(it.current.duration, Duration.zero);
        expect(it.current.isSeekable, isTrue);
        expect(it.current.seekableEnd, seconds(30));
        drop(it);
        expect(it.current.isLive, isTrue);
        expect(it.current.duration, Duration.zero);
        expect(it.current.isSeekable, isTrue);
        expect(it.current.seekableEnd, seconds(36));
        // It has begun at its edge, and stays there.
        expect(it.fake.commandNames.where((c) => c == 'loadfile').length, 1);
      });
    });

    test('shows as live together with where one can go', () {
      withEngine((it) {
        it.play(
          channel,
          time: 30,
          facts: {
            ...listed(first: 1234, end: 36),
            'demuxer-cache-state': const <String, Object?>{'cache-end': 36.0},
          },
        );
        it
          ..tell((fake) {
            final facts = listed(
              first: 1235,
              end: 36,
              fetches: 2,
              dropped: true,
            );
            facts['demuxer-cache-state'] = const {'cache-end': 36.0};
            facts.forEach(fake.change);
          })
          ..pass(seconds(0.5));
        expect(it.current.isLive, isFalse);
        expect(it.current.isSeekable, isFalse);
        expect(it.current.duration, Duration.zero);
        it
          ..tell((fake) {
            fake.properties['demuxer-cache-state'] = cacheOf(36, start: 30);
          })
          ..pass(seconds(0.5));
        for (final now in it.snapshots) {
          expect(now.isSeekable, now.seekableEnd != null);
          if (now.isLive) expect(now.seekableEnd, isNotNull);
        }
        expect(it.current.isLive, isTrue);
      });
    });

    test('begins at its edge, wherever a film would', () {
      for (final start in [Duration.zero, seconds(90)]) {
        withEngine((it) {
          it
            ..open(channel, start: start, isLive: true)
            ..load(listed(first: 1234, end: 36));
          expect(starts(it.fake), [isNotNull, isNull], reason: '$start');
          expect(it.state, PlaybackState.opening);
          expect(it.events.whereType<Failed>(), isEmpty);
          it
            ..load(listed(first: 1234, end: 36))
            ..show(30);
          expect(it.state, PlaybackState.ready);
          expect(it.current.isLive, isTrue);
          expect(it.position, closeTo(30, 0.1));
          expect(it.fake.commandNames.where((c) => c == 'loadfile').length, 2);
        });
      }
    });

    test(
      'or a film in the making begins with its last part, if it was to begin '
      'behind that',
      () {
        withEngine((it) {
          it
            ..open(channel, start: seconds(1800))
            ..load(listed(first: 0, end: 60));
          expect(starts(it.fake), ['1800.000000', '54.000000']);
          expect(it.state, PlaybackState.opening);
          // By now it has more, and that is no reason to go on.
          it
            ..load(listed(first: 0, end: 72))
            ..show(54);
          expect(it.state, PlaybackState.ready);
          expect(it.position, closeTo(54, 0.1));
          expect(it.current.seekableEnd, seconds(66));
          expect(starts(it.fake), hasLength(2));
          expect(it.events.whereType<Failed>(), isEmpty);
        });
        // A film that is all there says itself where it ends.
        withEngine((it) {
          it
            ..open(channel, start: seconds(1800))
            ..load({
              ...listed(first: 0, end: 60),
              'metadata/by-key/hls_list':
                  'index=0 first=0 parts=10 length=60 target=6.000 ends=1 '
                  'dropped=0 left=6 fetches=1',
            });
          expect(starts(it.fake), hasLength(1));
        });
      },
    );

    test('goes there once it shows that it is one', () {
      withEngine((it) {
        it.play(
          channel,
          start: Duration.zero,
          facts: listed(first: 1234, end: 36),
        );
        // It may be a film whose parts count from there.
        expect(starts(it.fake), hasLength(1));
        expect(it.position, closeTo(0, 0.1));
        drop(it);
        expect(starts(it.fake), [isNotNull, isNull]);
        expect(it.events.whereType<Failed>(), isEmpty);
        it
          ..load(listed(first: 1235, end: 36, fetches: 3))
          ..show(30)
          ..pass(seconds(0.5));
        expect(it.state, PlaybackState.ready);
        expect(it.current.isLive, isTrue);
        expect(it.current.atLiveEdge, isTrue);
        // Once is enough.
        it
          ..tell(
            (fake) => listed(
              first: 1236,
              end: 36,
              fetches: 4,
              dropped: true,
            ).forEach(fake.change),
          )
          ..pass(seconds(6));
        expect(starts(it.fake), hasLength(2));
      });
    });

    test('goes there before its first picture, if that never comes', () {
      // Nobody can go to its half hour, and mpv looks for that.
      withEngine((it) {
        it
          ..open(channel, start: seconds(1800))
          ..load(listed(first: 1234, end: 36));
        // It may be a film in the making, so its last part is tried first.
        expect(starts(it.fake), ['1800.000000', '30.000000']);
        it
          ..load(listed(first: 1234, end: 36))
          ..pass(seconds(2));
        expect(starts(it.fake), hasLength(2));
        drop(it);
        expect(starts(it.fake), [isNotNull, isNotNull, isNull]);
        it
          ..load(listed(first: 1235, end: 36))
          ..show(30);
        expect(it.state, PlaybackState.ready);
        expect(it.current.isLive, isTrue);
        expect(it.events.whereType<Failed>(), isEmpty);
      });
    });

    test('stays over, though its playlist goes on after that', () {
      withEngine((it) {
        it.play(
          channel,
          start: Duration.zero,
          facts: listed(first: 0, end: 36),
        );
        _playToItsEnd(it, length: 36, end: 36);
        expect(it.state, PlaybackState.ended);
        drop(it);
        expect(it.state, PlaybackState.ended);
        expect(starts(it.fake), hasLength(1));
      });
    });

    test('is none, though its parts do not count from zero', () {
      // The playlist of a film without its last line.
      withEngine((it) {
        it.play(
          channel,
          start: seconds(30),
          time: 30,
          facts: listed(first: 5, end: 120),
        );
        for (var fetches = 2; fetches < 6; fetches++) {
          it
            ..tell(
              (fake) => listed(
                first: 5,
                end: 120,
                fetches: fetches,
              ).forEach(fake.change),
            )
            ..pass(seconds(6));
          expect(it.current.isLive, isFalse);
        }
        expect(it.current.duration, seconds(120));
        expect(it.current.isSeekable, isTrue);
        expect(starts(it.fake), hasLength(1));
      });
    });

    test('begins where it was to, while its playlist has its first part', () {
      withEngine((it) {
        it.play(
          channel,
          start: Duration.zero,
          facts: listed(first: 1, end: 3600),
        );
        expect(it.fake.commandNames.where((c) => c == 'loadfile').length, 1);
        expect(it.position, closeTo(0, 0.1));
      });
    });

    test('is none where the source says that it is a film', () {
      withEngine((it) {
        it.play(
          channel,
          start: seconds(12),
          time: 12,
          isLive: false,
          facts: listed(first: 1234, end: 36),
        );
        expect(it.fake.commandNames.where((c) => c == 'loadfile').length, 1);
        expect(it.current.isLive, isFalse);
      });
    });

    test('whose server goes away at once is no film that has ended', () {
      for (final isLost in [false, true]) {
        withEngine((it) {
          it.play(
            channel,
            time: 16.4,
            facts: {
              'duration': 18.0,
              'demuxer-cache-state': cacheOf(18),
              'file-format': 'hls',
            },
          );
          it.pass(seconds(1));
          if (isLost) {
            it.tell(
              (fake) => fake.emit(
                const MpvLogMessage(
                  prefix: 'curl',
                  level: 'warn',
                  text:
                      'Lost the server (Could not connect to server), '
                      'waiting for it',
                ),
              ),
            );
          }
          it
            ..tell((fake) {
              fake.properties
                ..['paused-for-cache'] = true
                ..['core-idle'] = true;
            })
            ..pass(seconds(20));
          final (state, duration) = (it.state, it.current.duration);
          if (isLost) {
            expect(state, PlaybackState.buffering);
            expect(duration, Duration.zero);
            expect((it.events.last as Failed).recoverable, isTrue);
          } else {
            // Its list has no last line, and nothing more comes.
            expect(state, PlaybackState.ended);
            expect(duration, seconds(18));
          }
          expect(it.snapshots.where((now) => now.isLive), isEmpty);
        });
      }
    });

    test('is none where the duration is known', () {
      withEngine((it) {
        it.play(film);
        expect(it.current.duration, seconds(600));
        it.pass(seconds(1));
        expect(it.current.isLive, isFalse);
        expect(it.current.duration, seconds(600));
      });
    });

    test('goes to its edge: buffering, then the new place', () {
      withEngine((it) {
        it
          ..play(
            channel,
            isLive: true,
            time: 4,
            facts: {'duration': 24.0, 'demuxer-cache-state': cacheOf(24)},
          )
          ..ask((engine) => engine.pause())
          ..pass(seconds(30));
        expect(it.position, 4);
        expect(it.current.liveOffset, seconds(30));
        expect(it.current.atLiveEdge, isFalse);

        it.ask((engine) => engine.seekToLiveEdge());
        expect(starts(it.fake), [null, null]);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, 4);
        it
          ..load({'duration': 18.0, 'demuxer-cache-state': cacheOf(18)})
          ..show(0.5);
        expect(it.state, PlaybackState.ready);
        // The positions count on, whatever mpv's own time is now.
        expect(it.position, closeTo(34, 0.1));
        expect(it.current.liveOffset, Duration.zero);
        expect(it.current.seekableStart!.inSeconds, 34);
        expect(it.events, isEmpty);

        // And a seek goes where the viewer means it.
        it
          ..pass(seconds(1))
          ..seek(40);
        final sought = it.fake.commands.last[1]! as double;
        expect(sought, closeTo(40 - 34 + 0.5, 0.1));
      });
    });

    group('goes there through what is loaded,', () {
      /// A channel that began at 4, its edge, and has loaded [ahead] seconds more
      /// than that by the time the viewer has gone back by 20.
      void behind(double ahead, void Function(EngineUnderTest it) then) =>
          withEngine((it) {
            it.play(
              channel,
              isLive: true,
              time: 4,
              facts: {'duration': 24.0, 'demuxer-cache-state': cacheOf(24)},
            );
            for (var i = 1; i <= 30; i++) {
              it
                ..pass(seconds(1))
                ..tell(
                  (fake) => fake.properties.addAll({
                    'time-pos': 4.0 + i,
                    'duration': 24.0 + i,
                    'demuxer-cache-state': cacheOf(4 + i + ahead),
                  }),
                );
            }
            it
              ..seek(14)
              ..land(14);
            expect(it.position, closeTo(14, 0.2));
            expect(it.current.atLiveEdge, isFalse);
            it.fake.commands.clear();
            it.ask((engine) => engine.seekToLiveEdge());
            then(it);
          });

      test("and doesn't open it again", () {
        behind(12, (it) {
          expect(it.fake.commands, [
            ['seek', closeTo(34, 0.2), 'absolute+exact'],
          ]);
          expect(it.state, PlaybackState.buffering);
          it.land(34);
          expect(it.state, PlaybackState.ready);
          expect(it.current.atLiveEdge, isTrue);
        });
      });

      test('a little before the edge when that is nearly all there is', () {
        behind(2, (it) {
          expect(it.fake.commands, [
            ['seek', closeTo(32, 0.2), 'absolute+exact'],
          ]);
        });
      });

      test('but not when too little of it is there', () {
        behind(-5, (it) {
          expect(it.fake.commands.map((command) => command.first), [
            isNot('seek'),
          ]);
          expect(starts(it.fake), hasLength(1));
        });
      });
    });

    test('takes a seek behind that once it knows where it is', () {
      withEngine((it) {
        it
          ..play(
            channel,
            isLive: true,
            time: 4,
            facts: {'duration': 24.0, 'demuxer-cache-state': cacheOf(24)},
          )
          ..ask((engine) => engine.pause())
          ..pass(seconds(30))
          ..ask((engine) => engine.seekToLiveEdge())
          ..seek(20)
          // mpv counts from zero again.
          ..load({'duration': 18.0, 'demuxer-cache-state': cacheOf(18)});
        List<List<Object?>> seeks() => [
          ...it.fake.commands.where((command) => command.first == 'seek'),
        ];
        expect(seeks(), isEmpty);
        expect(it.state, PlaybackState.buffering);

        // The edge is at 34 now, and nothing is left before that.
        it.show(0.5);
        expect(seeks(), [
          ['seek', 0.0, 'absolute+exact'],
        ]);
        it.land(0);
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(33.5, 0.1));
        it.pass(seconds(2));
        expect(seeks(), hasLength(1));
      });
    });

    test('of a film goes to its beginning', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..ask((engine) => engine.seekToLiveEdge());
        expect(it.fake.commands.last, ['seek', 0.0, 'absolute+exact']);
        expect(it.position, 0);
      });
    });

    test('that turns out to be DASH is read like one', () {
      withEngine((it) {
        it
          ..open('https://host.example/live.mpd')
          ..load({
            'duration': 18.0,
            'demuxer-cache-state': cacheOf(18),
            'file-format': 'dash',
          })
          ..show(0);
        expect(it.current.isLive, isFalse);
        it.fake.sets.clear();
        it.pass(seconds(0.6));
        expect(it.current.isLive, isTrue);
        expect(
          it.fake.sets,
          containsAll([
            ('file-local-options/cache-secs', '5.000000'),
            ('cache-pause-wait', '2.000000'),
          ]),
        );
        // Once is enough.
        final count = it.fake.sets.length;
        it.pass(seconds(2));
        expect(it.fake.sets, hasLength(count));
      });
    });

    test('ends where its parts do, though its playlist names more', () {
      // Many round each part to whole seconds.
      for (final end in [600.02, 599.0, 596.0, 590.0]) {
        withEngine((it) {
          it.play(
            channel,
            start: Duration.zero,
            facts: listed(first: 0, end: 600),
          );
          _playToItsEnd(it, length: 600, end: end);
          it.pass(seconds(6));
          expect(it.state, PlaybackState.ended, reason: '$end');
          expect(it.events.whereType<Failed>(), isEmpty);
          expect(it.current.duration, seconds(600));
        });
      }
    });

    test('and not before its last part', () {
      withEngine((it) {
        it.play(
          channel,
          start: Duration.zero,
          facts: listed(first: 0, end: 600),
        );
        // The line is only slow, right before the end.
        _playToItsEnd(it, length: 600, end: 599, left: 2);
        it.pass(seconds(8));
        expect(it.state, PlaybackState.buffering);
      });
    });

    test('is read part by part as long as its playlist may grow', () {
      const option = 'file-local-options/demuxer-hysteresis-secs';
      final budget = BufferBudget.test.copyWith(
        minBuffer: seconds(15),
        maxBuffer: seconds(180),
      );
      String mpv(Duration time) => '${time.inSeconds}.000000';
      withEngine((it) {
        void look({required int fetches, bool isWhole = false}) => it.tell(
          (fake) => fake.change(
            'metadata/by-key/hls_list',
            'index=0 first=0 parts=20 length=120.000 target=6.000 '
                'ends=${isWhole ? 1 : 0} fetches=$fetches',
          ),
        );
        it
          ..open(channel, budget: budget)
          ..load(listed(first: 0, end: 120))
          ..show(0)
          ..pass(seconds(1));
        expect(it.current.duration, Duration.zero);
        expect(it.fake.sets, contains((option, mpv(budget.maxBuffer))));
        it.fake.sets.clear();
        // It is the same after three parts, so that is the film.
        for (var i = 1; i < 5; i++) {
          look(fetches: 1 + i);
          it.pass(seconds(6));
        }
        expect(it.current.duration, seconds(120));
        expect(it.fake.sets.where((set) => set.$1 == option), [
          (option, mpv(budget.minBuffer)),
        ]);
      });
      // One that is whole is read as any film.
      withEngine((it) {
        it
          ..open(channel, budget: budget)
          ..load({
            ...listed(first: 0, end: 120),
            'metadata/by-key/hls_list':
                'index=0 first=0 parts=20 length=120.000 target=6.000 ends=1 '
                'fetches=1',
          })
          ..show(0)
          ..pass(seconds(1));
        expect(it.current.duration, seconds(120));
        expect(it.fake.sets.where((set) => set.$1 == option), isEmpty);
      });
    });
  });
}
