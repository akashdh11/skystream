import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';

const film = 'https://host.example/film.mkv';
const stream = 'https://host.example/film.m3u8';
const next = 'https://host.example/next.mkv';
const channel = 'https://host.example/channel';

void main() {
  group('a slow mpv:', () => failureTests(isQuick: false));
  group('a quick mpv:', () => failureTests(isQuick: true));
}

void failureTests({required bool isQuick}) {
  void withEngine(void Function(EngineUnderTest it) body) =>
      EngineUnderTest.run(body, isQuick: isQuick);

  /// The options of every film mpv was told to open.
  List<Map<Object?, Object?>> loads(EngineUnderTest it) => [
    for (final command in it.fake.commands)
      if (command case [
        'loadfile',
        {'options': final Map<Object?, Object?> options},
      ])
        options,
  ];

  List<Object?> seeks(EngineUnderTest it) => [
    for (final command in it.fake.commands)
      if (command case ['seek', final to, _]) to,
  ];

  MpvLogMessage line(String prefix, String level, String text) =>
      MpvLogMessage(prefix: prefix, level: level, text: text);
  final refusal = line('curl', 'error', 'HTTP error 403');
  final lost = line(
    'curl',
    'warn',
    'Lost the server (Could not connect to server), waiting for it',
  );

  /// The film has nothing more to play for now.
  void stall(EngineUnderTest it) => it.tell(
    (fake) => fake
      ..change('paused-for-cache', true)
      ..change('core-idle', true),
  );

  void goOn(EngineUnderTest it) => it.tell(
    (fake) => fake
      ..change('paused-for-cache', false)
      ..change('core-idle', false),
  );

  Iterable<Failed> failures(EngineUnderTest it) =>
      it.events.whereType<Failed>();

  const told = Failed(
    kind: FailureKind.network,
    message: 'Could not connect to server',
    recoverable: true,
  );

  /// A channel in one endless file, whose server hangs up after 20 s.
  void hangUp(EngineUnderTest it) => it
    ..play(
      channel,
      time: 1000,
      isLive: true,
      facts: {
        'duration': null,
        'seekable': false,
        'demuxer-cache-state': cacheOf(1004, start: 1000),
      },
    )
    ..pass(seconds(20))
    ..tell(
      (fake) => fake
        ..change('core-idle', true)
        ..change('eof-reached', true),
    );

  /// mpv begins with the film it was told to open again, and gets no answer.
  void refuseConnection(EngineUnderTest it) => it
    ..start()
    ..leave(MpvEndFileReason.error, error: MpvError.loadingFailed);

  group('connections that may be dead', () {
    List<Object?> asks(EngineUnderTest it) => [
      for (final command in it.fake.commands)
        if (command case ['curl-ask', final what]) what,
    ];

    test('are not waited for when the computer has left a network', () {
      withEngine((it) {
        it
          ..play(film, time: 60)
          ..pass(seconds(5));
        expect(asks(it), isEmpty);
        it
          ..addresses = {'192.0.2.7', '198.51.100.4'}
          ..pass(seconds(5));
        expect(asks(it), isEmpty);
        it
          ..addresses = {'198.51.100.4'}
          ..pass(seconds(5));
        expect(asks(it), ['anew']);
      });
    });

    test('are not used after a long pause', () {
      withEngine((it) {
        it
          ..play(film, time: 60)
          ..ask((engine) => engine.pause())
          ..pass(seconds(50))
          ..ask((engine) => engine.play())
          ..pass(seconds(5));
        expect(asks(it), isEmpty);
        it
          ..ask((engine) => engine.pause())
          ..pass(seconds(61))
          ..ask((engine) => engine.play())
          ..pass(seconds(5));
        expect(asks(it), ['anew']);
      });
    });

    test('and a server that has refused is asked again, too', () {
      withEngine((it) {
        it
          ..play(film, time: 60, facts: {'demuxer-cache-state': cacheOf(120)})
          ..tell(
            (fake) => fake.emit(
              line(
                'curl',
                'warn',
                'Lost the server (HTTP error 403), waiting for it',
              ),
            ),
          )
          ..pass(seconds(1))
          ..ask((engine) => engine.pause())
          ..pass(seconds(70));
        expect(asks(it), ['hold']);
        it
          ..ask((engine) => engine.play())
          ..pass(seconds(2));
        expect(asks(it), ['hold', 'anew', 'now']);
      });
    });

    test('nor when the computer has slept', () {
      withEngine((it) {
        it
          ..play(film, time: 60)
          ..pass(seconds(5))
          ..slept = const Duration(minutes: 20)
          ..pass(seconds(5));
        expect(asks(it), ['anew']);
      });
    });
  });

  group('a server that refuses a film which plays', () {
    final refused = line(
      'curl',
      'warn',
      'Lost the server (HTTP error 403), waiting for it',
    );

    final muchOfIt = {'demuxer-cache-state': cacheOf(120)};

    /// What mpv was told about the server that refuses.
    List<Object?> asks(EngineUnderTest it) => [
      for (final command in it.fake.commands)
        if (command case ['curl-ask', final what]) what,
    ];

    test('is told of once, and the film plays on', () {
      withEngine((it) {
        it
          ..play(film, time: 60, facts: muchOfIt)
          ..tell((fake) => fake.emit(refused))
          ..pass(seconds(5));
        expect(failures(it).single.kind, FailureKind.expired);
        expect(failures(it).single.httpStatus, 403);
        expect(failures(it).single.recoverable, isTrue);
        expect(it.state, PlaybackState.ready);
        expect(asks(it), isEmpty);
      });
    });

    test('is asked at once when the film stands, and left alone while it is '
        'paused', () {
      withEngine((it) {
        it
          ..play(film, time: 60, facts: muchOfIt)
          ..tell((fake) => fake.emit(refused))
          // Before that mpv asks by itself.
          ..pass(seconds(2));
        stall(it);
        it.pass(seconds(1));
        expect(it.state, PlaybackState.buffering);
        expect(asks(it), ['now']);
        it.pass(seconds(5));
        expect(asks(it), ['now', 'now']);
        unawaited(it.engine.pause());
        it.pass(seconds(60));
        expect(asks(it), ['now', 'now', 'hold']);
        unawaited(it.engine.play());
        it.pass(seconds(1));
        expect(asks(it), ['now', 'now', 'hold', 'now']);
      });
    });
  });

  group('while it opens', () {
    test('a silent host fails after thirty seconds', () {
      withEngine((it) {
        it
          ..open(film)
          ..start()
          ..pass(seconds(29.5));
        expect(it.state, PlaybackState.opening);
        expect(it.events, isEmpty);
        it.pass(seconds(1));
        expect(it.state, PlaybackState.failed);
        expect(it.events, [
          const Failed(
            kind: FailureKind.network,
            message: 'The server sends nothing.',
          ),
        ]);
        expect(it.fake.commandNames.last, 'stop');
        it.leave(MpvEndFileReason.stop);
        expect(it.clock.timers, 0);
      });
    });

    test('an address that is a plain list is opened again as one', () {
      withEngine((it) {
        it
          ..open(stream, start: seconds(90))
          ..start()
          ..leave(MpvEndFileReason.error, error: MpvError.unknownFormat);
        expect(it.state, PlaybackState.opening);
        expect(it.events, isEmpty);
        final [first, second] = loads(it);
        expect(first['demuxer'], 'lavf');
        expect(second, isNot(contains('demuxer')));
        expect(second['start'], first['start']);
        expect('${second['http-header-fields']}', contains('identity'));
        it
          ..load()
          ..show(90);
        expect(it.state, PlaybackState.ready);
      });
    });
  });

  group('an end', () {
    test('that a 403 behind it explains is an expired link', () {
      withEngine((it) {
        it
          ..play(film, time: 300)
          ..tell(
            (fake) => fake
              ..change('core-idle', true)
              ..change('eof-reached', true)
              ..emit(refusal),
          );
        expect(it.events, [
          const Failed(
            kind: FailureKind.expired,
            message: 'HTTP error 403',
            httpStatus: 403,
          ),
        ]);
        expect(
          it.snapshots.map((it) => it.state),
          isNot(contains(PlaybackState.ended)),
        );
        expect(it.position, closeTo(300, 0.3));
      });
    });

    test('of a refusal behind a seek leaves the position at its target', () {
      withEngine((it) {
        it
          ..play(film, time: 100)
          ..tell((fake) => fake.emit(refusal))
          ..seek(400)
          ..tell((fake) => fake.emit(const MpvSeek()))
          // mpv has nothing there, and shows the last of what it has.
          ..tell(
            (fake) => fake
              ..properties['time-pos'] = 120.0
              ..change('eof-reached', true)
              ..playbackRestart(),
          )
          ..pass(seconds(0.5));
        expect(it.state, PlaybackState.failed);
        expect(failures(it).single.kind, FailureKind.expired);
        expect(it.position, 400);
        expect(
          it.snapshots.where((it) => it.clock.anchor == seconds(120)),
          isEmpty,
        );
      });
    });

    test('of what is not the film leaves the position where it was', () {
      withEngine((it) {
        final noPicture = line('vd', 'warn', 'Error while decoding frame!');
        void tries(int pictures) => it.tell((fake) {
          for (var i = 0; i < pictures; i++) {
            fake.emit(noPicture);
          }
        });
        it
          ..play(
            film,
            time: 100,
            facts: {
              'track-list': [
                {'id': 1, 'type': 'video', 'selected': true},
              ],
            },
          )
          ..pass(seconds(5));
        final stoodAt = it.position;
        tries(60);
        final before = it.snapshots.length;
        it
          // mpv's clock begins anew.
          ..tell(
            (fake) => fake
              ..properties['time-pos'] = 0.0
              ..change('core-idle', true),
          )
          ..pass(seconds(1));
        expect(it.state, PlaybackState.buffering);
        expect(it.position, closeTo(stoodAt, 0.3));
        // It was a part of the film that is broken: mpv is behind it.
        it
          ..tell(
            (fake) => fake
              ..properties['time-pos'] = 112.0
              ..change('core-idle', false),
          )
          ..pass(seconds(1));
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(113, 0.3));
        expect(failures(it), isEmpty);
        expect(it.events.whereType<Ended>(), isEmpty);
        final wentOnAt = it.position;
        // However much of it is broken, as long as its line holds.
        tries(501);
        it
          ..tell((fake) => fake.change('core-idle', true))
          ..pass(seconds(0.5));
        expect(it.state, PlaybackState.buffering);
        expect(it.position, closeTo(wentOnAt, 0.3));
        it
          ..tell((fake) => fake.emit(lost))
          ..pass(seconds(0.5));
        expect(it.state, PlaybackState.failed);
        expect(failures(it).single.kind, FailureKind.source);
        expect(it.position, closeTo(wentOnAt, 0.3));
        expect(
          it.snapshots
              .skip(before)
              .where((it) => it.clock.anchor < seconds(stoodAt - 0.3)),
          isEmpty,
        );
      });
    });

    test('of a channel whose server hangs up is none', () {
      withEngine((it) {
        hangUp(it);
        it.pass(seconds(0.5));
        expect(it.state, PlaybackState.buffering);
        expect(failures(it).single.recoverable, isTrue);
        expect(loads(it), hasLength(2));
        it
          ..load({
            'duration': null,
            'seekable': false,
            'demuxer-cache-state': cacheOf(2004, start: 2000),
          })
          ..show(2000);
        expect(it.state, PlaybackState.ready);
        expect(it.events.whereType<Ended>(), isEmpty);
        it.pass(seconds(12));
        expect(failures(it), hasLength(1));
        expect(loads(it), hasLength(2));
      });
    });
  });

  group('an outage', () {
    test('is told once, when the picture stands', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..tell((fake) => fake.emit(lost))
          ..pass(seconds(8));
        expect(it.events, isEmpty);
        it.told.clear();
        stall(it);
        expect(
          it.told.whereType<PlayerSnapshot>().map((it) => it.state).toSet(),
          {PlaybackState.buffering},
        );
        // Behind the snapshot that explains it.
        expect(it.told.last, told);
        it.pass(seconds(20));
        expect(it.events, [told]);
        goOn(it);
        expect(it.state, PlaybackState.ready);
        expect(it.current.clock.playing, isTrue);
      });
    });

    test('is fifteen seconds without anything', () {
      withEngine((it) {
        it.play(film, time: 10);
        stall(it);
        it.pass(seconds(14.5));
        expect(it.events, isEmpty);
        it.pass(seconds(1));
        expect(failures(it).single.recoverable, isTrue);
        expect(it.state, PlaybackState.buffering);
      });
    });

    test('may be over for the film once a track is turned off', () {
      withEngine((it) {
        void turnOff(TrackType type) =>
            it.ask((engine) => engine.selectTrack(TrackRef.off(type)));
        void grow(double end) {
          it.fake.properties['demuxer-cache-state'] = cacheOf(end);
          it.pass(seconds(1));
        }

        it.play(film, time: 10);
        turnOff(TrackType.text);
        for (final end in [30.0, 31.0, 32.0]) {
          grow(end);
        }
        it.tell((fake) => fake.emit(lost));
        stall(it);
        it.pass(seconds(5));
        expect(seeks(it), isEmpty);
        turnOff(TrackType.audio);
        it.pass(seconds(1));
        expect(seeks(it), [
          closeTo(it.fake.properties['time-pos']! as double, 1.1),
        ]);
        it.ask((engine) => engine.selectSecondarySubtitle(null));
        it.pass(seconds(1));
        expect(seeks(it), hasLength(2));
        it
          ..tell((fake) => fake.emit(const MpvSeek()))
          ..show(11);
        goOn(it);
        grow(40);
        expect(seeks(it), hasLength(2));
        expect(it.state, PlaybackState.ready);
        expect(it.events, [told]);
      });
    });

    test('is over for it, too, if the track was turned off before', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(5))
          ..tell((fake) => fake.emit(lost))
          ..ask(
            (engine) => engine.selectTrack(const TrackRef.off(TrackType.audio)),
          )
          ..pass(seconds(5));
        expect(seeks(it), isEmpty);
        stall(it);
        it.pass(seconds(1));
        expect(seeks(it), hasLength(1));
      });
    });

    test('is none on a slow line', () {
      withEngine((it) {
        it.play(film, time: 10);
        stall(it);
        for (var end = 20.1; end < 30; end += 0.1) {
          it.fake.properties['demuxer-cache-state'] = cacheOf(end);
          it.pass(seconds(1));
        }
        expect(it.events, isEmpty);
      });
    });

    test('is final after a minute, where the film stood', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(5))
          ..tell((fake) => fake.emit(lost));
        stall(it);
        final position = it.position;
        it.pass(seconds(59));
        expect(it.state, PlaybackState.buffering);
        it.pass(seconds(2));
        expect(it.state, PlaybackState.failed);
        expect(it.position, position);
        expect(failures(it).last, told.asFinal);
        expect(failures(it), hasLength(2));
        expect(_addresses(it).last, isNot(film), reason: 'mpv has left it');
        it.start();
        expect(it.clock.timers, 0);
      });
    });

    test('is final at the target of a seek that never landed', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..tell((fake) => fake.emit(lost))
          ..seek(400)
          ..tell((fake) => fake.emit(const MpvSeek()))
          ..pass(seconds(62));
        expect(it.state, PlaybackState.failed);
        expect(it.position, 400);
      });
    });

    test('gets no longer while the computer is offline', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(10));
        expect(it.networkQuestions, 0);
        it
          ..isOnline = false
          ..tell((fake) => fake.emit(lost));
        stall(it);
        it.pass(seconds(100));
        expect(it.networkQuestions, inInclusiveRange(48, 52));
        expect(it.state, PlaybackState.buffering);
        it
          ..isOnline = true
          ..pass(seconds(55));
        expect(it.state, PlaybackState.buffering);
        it.pass(seconds(8));
        expect(it.state, PlaybackState.failed);
      });
    });

    test(
      'is none when all that is left is refused, although mpv still asks',
      () {
        withEngine((it) {
          it.play(stream, time: 10, facts: {'file-format': 'hls'});
          void leaveOut(int part) => it.tell(
            (fake) => fake
              ..emit(refusal)
              ..emit(
                line(
                  'ffmpeg/demuxer',
                  'warn',
                  'hls: Segment $part of playlist 0 failed too many times, '
                      'skipping',
                ),
              ),
          );
          for (var i = 4; i < 8; i++) {
            leaveOut(i);
          }
          it.pass(seconds(5));
          expect(it.events, isEmpty);
          stall(it);
          for (var i = 8; i < 12; i++) {
            leaveOut(i);
            it.pass(seconds(2));
          }
          expect(it.state, PlaybackState.failed);
          expect(failures(it).single.kind, FailureKind.expired);
          expect(it.position, closeTo(15, 0.3));
        });
      },
    );
  });

  group('the tries', () {
    test('come after 0, 1, 2, 4 and then every five seconds', () {
      withEngine((it) {
        hangUp(it);
        final gaps = <double>[];
        for (var i = 0; i < 6; i++) {
          final count = loads(it).length;
          var waited = 0.0;
          while (loads(it).length == count) {
            it.pass(seconds(0.05));
            waited += 0.05;
          }
          gaps.add(waited);
          refuseConnection(it);
          expect(it.state, PlaybackState.buffering);
        }
        expect(gaps, [
          for (final gap in [0, 1, 2, 4, 5, 5]) closeTo(gap, 0.3),
        ]);
        expect(failures(it), hasLength(1));
        // A minute in all.
        for (var i = 0; i < 400 && it.state != PlaybackState.failed; i++) {
          final count = loads(it).length;
          it.pass(seconds(0.25));
          if (loads(it).length > count) refuseConnection(it);
        }
        expect(it.state, PlaybackState.failed);
        expect(it.clock.now, closeTo(80, 2));
        expect(failures(it), hasLength(2));
      });
    });

    test('that end the film where it stands go on there', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(4))
          ..tell(
            (fake) => fake
              ..change('core-idle', true)
              ..change('eof-reached', true)
              ..emit(
                line(
                  'curl',
                  'error',
                  'transfer failed: Could not connect to server',
                ),
              ),
          )
          ..pass(seconds(0.5));
        expect(loads(it), hasLength(2));
        expect(double.parse('${loads(it).last['start']}'), closeTo(14, 0.3));
        it
          ..load()
          ..show(14);
        expect(it.state, PlaybackState.ready);
        expect(it.current.duration, seconds(600));
      });
    });

    for (final (what, deed) in <(String, void Function(EngineUnderTest it))>[
      (
        'open',
        (it) => it
          ..open(next)
          ..start(),
      ),
      ('stop', (it) => it.ask((engine) => engine.stop())),
      ('dispose', (it) => it.dispose()),
      ('a lost mpv', (it) => it.tell((fake) => fake.emit(const MpvShutdown()))),
    ]) {
      test('are over with $what', () {
        withEngine((it) {
          hangUp(it);
          it.pass(seconds(0.5));
          refuseConnection(it);
          deed(it);
          final count = it.fake.commandNames.length;
          it.told.clear();
          it.pass(seconds(9));
          expect(it.fake.commandNames, hasLength(count));
          expect(failures(it), isEmpty);
        });
      });
    }

    test('are over with hide', () {
      EngineUnderTest.run(isQuick: isQuick, platform: MpvPlatform.windows, (
        it,
      ) {
        hangUp(it);
        it.pass(seconds(0.5));
        refuseConnection(it);
        it.ask((engine) => engine.window!.hide());
        final count = loads(it).length;
        it.pass(seconds(9));
        expect(loads(it), hasLength(count));
        expect(it.state, PlaybackState.idle);
        expect(it.engine.window!.isVisible, isFalse);
      });
    });

    test('rest in a pause, and it stays', () {
      withEngine((it) {
        hangUp(it);
        it.pass(seconds(0.5));
        refuseConnection(it);
        it.ask((engine) => engine.pause());
        expect(it.current.paused, isTrue);
        final count = loads(it).length;
        it.pass(seconds(100));
        expect(loads(it), hasLength(count));
        expect(it.state, PlaybackState.buffering);

        it
          ..ask((engine) => engine.play())
          ..pass(seconds(1.5));
        expect(loads(it), hasLength(count + 1));
        // This one works, in a pause of its own.
        it
          ..ask((engine) => engine.pause())
          ..load({
            'duration': null,
            'seekable': false,
            'demuxer-cache-state': cacheOf(2004, start: 2000),
          })
          ..show(2000);
        expect(it.state, PlaybackState.ready);
        expect(it.current.paused, isTrue);
        expect(it.current.clock.playing, isFalse);
      });
    });
  });

  group('a hole', () {
    /// A part of the film is gone, and what follows is there.
    void leaveOut(EngineUnderTest it, {int status = 404}) => it
      ..play(stream, time: 10, facts: {'file-format': 'hls'})
      ..tell(
        (fake) => fake
          ..emit(line('curl', 'error', 'HTTP error $status'))
          ..emit(
            line(
              'ffmpeg/demuxer',
              'warn',
              'hls: Segment 3 of playlist 0 failed too many times, skipping',
            ),
          ),
      )
      ..pass(seconds(1))
      ..tell((fake) => fake.properties['demuxer-cache-state'] = cacheOf(60))
      ..pass(seconds(7));

    final leap = line(
      'cplayer',
      'warn',
      'Invalid video timestamp: 18.000000 -> 24.000000',
    );

    test('is played over with one push, which does not show as a seek', () {
      withEngine((it) {
        leaveOut(it);
        expect(seeks(it), isEmpty);
        it.told.clear();
        it.tell((fake) => fake.emit(leap));
        expect(seeks(it), [24.0]);
        it
          ..tell(
            (fake) => fake
              ..emit(const MpvSeek())
              ..change('seeking', true)
              ..change('core-idle', true),
          )
          ..pass(seconds(0.5))
          ..tell((fake) => fake.change('seeking', false))
          ..show(24)
          ..pass(seconds(2));
        expect(
          it.told.whereType<PlayerSnapshot>().map((it) => it.state).toSet(),
          {PlaybackState.ready},
        );
        expect(it.snapshots.every((it) => it.clock.playing), isTrue);
        expect(it.position, closeTo(26, 0.2));
        it
          ..tell((fake) => fake.emit(leap))
          ..pass(seconds(2));
        expect(seeks(it), hasLength(1));
        expect(it.events, isEmpty);
      });
    });

    test('of a server that was away is fetched, with all the patience', () {
      withEngine((it) {
        leaveOut(it, status: 503);
        it.tell(
          (fake) => fake
            ..emit(line('curl', 'warn', 'The server is back after 25.0 s'))
            ..emit(leap),
        );
        expect(seeks(it), isEmpty);
        expect(it.state, PlaybackState.buffering);
        expect(it.position, closeTo(18, 0.2));
        final [first, second] = loads(it);
        for (final it in [first, second]) {
          expect(it, isNot(contains('curl-patience')));
        }
        expect(second['start'], startsWith('18.'));
        it
          ..load({'file-format': 'hls', 'demuxer-cache-state': cacheOf(23)})
          ..show(18)
          ..pass(seconds(4));
        expect(it.state, PlaybackState.ready);
        // Beyond the hole.
        it
          ..tell((fake) => fake.properties['demuxer-cache-state'] = cacheOf(70))
          ..pass(seconds(1));
        it.pass(seconds(5));
        expect(loads(it), hasLength(2));
        // So that the app waits for it.
        expect(it.events, [
          isA<Failed>().having((it) => it.recoverable, 'recoverable', isTrue),
        ]);
      });
    });

    test('is behind the film once mpv has begun anew, whatever it said', () {
      withEngine((it) {
        it
          ..play(film, time: 71.5, start: seconds(60))
          ..pass(seconds(1));
        final properties = it.fake.properties
          ..addAll({'time-pos': 60.0, 'seeking': true, 'core-idle': true});
        it.pass(seconds(0.5));
        expect(it.position, closeTo(72.5, 0.3));
        properties['seeking'] = false;
        it
          ..show(80)
          ..pass(seconds(1));
        expect(it.position, closeTo(81, 0.1));
      });
    });

    test('is left to a seek that comes at the same time', () {
      withEngine((it) {
        leaveOut(it);
        final letGo = it.fake.hold('volume');
        it
          ..ask((engine) => engine.setVolume(0.5))
          ..tell((fake) => fake.emit(leap))
          ..seek(300);
        letGo();
        it.clock.settle();
        expect(seeks(it), [300.0]);
        it.land(300);
        expect(it.position, closeTo(300, 0.1));
      });
    });
  });

  group('the last picture of a film that has failed', () {
    final isEmpty = startsWith('hex://');

    /// A film that played has lost its server for good.
    void fail(EngineUnderTest it) {
      it
        ..play(film, time: 10)
        ..pass(seconds(5))
        ..tell((fake) => fake.emit(lost));
      stall(it);
      it.pass(seconds(61));
      expect(it.state, PlaybackState.failed);
    }

    /// mpv is at what holds the picture.
    void hold(EngineUnderTest it) => it
      ..start()
      ..tell(
        (fake) => fake
          ..change('duration', null)
          ..change('time-pos', null)
          ..change('file-format', 'mkv')
          ..change('track-list', const [
            {'id': 1, 'type': 'video', 'selected': true, 'codec': 'mjpeg'},
          ])
          ..fileLoaded()
          ..change('eof-reached', true),
      );

    test('stays, and mpv asks the server for nothing more', () {
      withEngine((it) {
        fail(it);
        final failed = it.current;
        final events = it.events.length;
        expect(_addresses(it), [film, isEmpty]);
        expect(it.fake.commandNames, isNot(contains('stop')));
        hold(it);
        it.pass(seconds(5));
        expect(it.current, failed);
        expect(it.events, hasLength(events));
        expect(it.clock.timers, 0);
      });
    });

    test('goes over into a film that is to keep it', () {
      withEngine((it) {
        fail(it);
        hold(it);
        it.open(film, start: seconds(15), keepPicture: true);
        expect(_addresses(it), [film, isEmpty, film]);
        expect(it.fake.commandNames, isNot(contains('stop')));
        it
          ..load()
          ..show(15);
        expect(it.state, PlaybackState.ready);
        expect(it.position, closeTo(15, 0.1));
      });
    });

    test('is gone before a film that is not', () {
      withEngine((it) {
        fail(it);
        hold(it);
        final letGo = it.fake.hold('stop');
        it.open(next);
        expect(_addresses(it), [film, isEmpty]);
        letGo();
        it
          ..clock.settle()
          ..leave(MpvEndFileReason.stop);
        expect(_addresses(it), [film, isEmpty, next]);
        it
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        // That was the one time.
        it.open(film);
        expect(_addresses(it).last, film);
        expect(it.fake.commandNames.where((it) => it == 'stop'), hasLength(1));
      });
    });

    test('is over with the next film, however late mpv answers', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(5))
          ..tell((fake) => fake.emit(lost));
        stall(it);
        it.pass(seconds(58));
        final answer = it.fake.hold('loadfile');
        it.pass(seconds(3));
        expect(it.state, PlaybackState.failed);
        it.open(next, keepPicture: true);
        answer();
        it
          ..clock.settle()
          ..load()
          ..show(0);
        expect(it.state, PlaybackState.ready);
        it.open(film);
        expect(_addresses(it), [film, isEmpty, next, film]);
        expect(it.fake.commandNames, isNot(contains('stop')));
      });
    });

    test('is gone before a film that is not, though mpv is slow to say', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(5))
          ..tell((fake) => fake.emit(lost));
        stall(it);
        it.pass(seconds(58));
        final answer = it.fake.hold('loadfile');
        it
          ..pass(seconds(3))
          ..open(next);
        answer();
        it.clock.settle();
        expect(_addresses(it), [film, isEmpty]);
        expect(it.fake.commandNames.last, 'stop');
        it.leave(MpvEndFileReason.stop);
        expect(_addresses(it), [film, isEmpty, next]);
      });
    });

    test('outlasts a second failure', () {
      withEngine((it) {
        fail(it);
        hold(it);
        it
          ..open(next, keepPicture: true)
          ..start()
          ..pass(seconds(31));
        expect(it.state, PlaybackState.failed);
        expect(_addresses(it), [film, isEmpty, next, isEmpty]);
        expect(it.fake.commandNames, isNot(contains('stop')));
      });
    });

    test('outlasts one that failed before its own first', () {
      for (final keepsPicture in [true, false]) {
        withEngine((it) {
          it
            ..play(film, time: 10)
            ..pass(seconds(5))
            ..open(next, keepPicture: keepsPicture)
            ..start()
            ..pass(seconds(31));
          expect(it.state, PlaybackState.failed);
          expect(_addresses(it), [film, next, if (keepsPicture) isEmpty]);
          expect(
            it.fake.commandNames,
            keepsPicture ? isNot(contains('stop')) : contains('stop'),
          );
        });
      }
    });

    test('that mpv will not leave takes nothing from the next film', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..pass(seconds(5))
          ..tell((fake) => fake.emit(lost));
        stall(it);
        it.pass(seconds(58));
        it.fake.results['loadfile'] = (command) => switch (command) {
          [_, {'url': final String url}] when url.startsWith('hex:') =>
            throw const MpvException(MpvError.invalidParameter, 'no'),
          _ => const {'playlist_entry_id': 7},
        };
        final answer = it.fake.hold('loadfile');
        it
          ..pass(seconds(3))
          ..open(next, keepPicture: true);
        answer();
        it.clock.settle();
        expect(_addresses(it), [film, isEmpty, next]);
        expect(it.fake.commandNames, isNot(contains('stop')));
      });
    });

    test('is gone with a stop', () {
      withEngine((it) {
        fail(it);
        hold(it);
        it.ask((engine) => engine.stop());
        expect(it.fake.commandNames.last, 'stop');
        it.leave(MpvEndFileReason.stop);
        expect(it.state, PlaybackState.idle);
      });
    });

    test('is none where mpv has left the film itself', () {
      withEngine((it) {
        it
          ..play(film, time: 10)
          ..tell((fake) => fake.emit(refusal))
          ..leave(MpvEndFileReason.error, error: MpvError.loadingFailed);
        expect(it.state, PlaybackState.failed);
        expect(_addresses(it), [film]);
      });
    });
  });

  test(
    'a live DASH that runs ahead reads less far, for as long as it is open',
    () {
      withEngine((it) {
        const option = 'file-local-options/cache-secs';
        List<Object> written() => [
          for (final (name, value) in it.fake.sets)
            if (name == option) value,
        ];
        const facts = {
          'file-format': 'dash',
          'demuxer-cache-state': {'cache-end': 1004.0},
        };
        it
          ..play(
            'https://host.example/live.mpd',
            time: 1000,
            isLive: true,
            facts: facts,
          )
          ..pass(seconds(1))
          ..tell((fake) => fake.emit(line('curl', 'error', 'HTTP error 404')))
          ..pass(seconds(1));
        expect(written(), ['1']);
        it
          ..ask((engine) => engine.playback.reopen(seconds(1000)))
          ..load(facts)
          ..show(1010)
          ..pass(seconds(2));
        expect(written(), ['1', '1']);
      });
    },
  );
}

/// The addresses mpv was told to open.
List<Object?> _addresses(EngineUnderTest it) => [
  for (final command in it.fake.commands)
    if (command case ['loadfile', {'url': final url}]) url,
];

extension on Failed {
  /// The same when nobody tries any more.
  Failed get asFinal =>
      Failed(kind: kind, message: message, httpStatus: httpStatus);
}
