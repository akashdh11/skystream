import 'dart:math';
import 'dart:ui' show Size;

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/engine/host_info.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';
import 'made_up_disk.dart';
import 'mpv_with_tracks.dart';

void main() {
  group('a slow mpv:', () => qualityTests(isQuick: false));
  group('a quick mpv:', () => qualityTests(isQuick: true));
}

/// What each quality needs, in Mbit/s, and how tall it is. Their numbers begin
/// with 1, and each has a sound of its own.
const ladder = [(0.8, 360), (1.6, 480), (3.0, 720), (5.5, 1080), (8.0, 1440)];

List<Track> get rows => [
  for (final (index, (mbit, height)) in ladder.indexed) ...[
    {
      ...picture(index + 1, height: height, programs: [index]),
      'hls-bitrate': (mbit * 1e6).round(),
    },
    sound(index + 1, programs: [index]),
  ],
];

TrackRef quality(int id) => TrackRef(TrackType.video, 'v:$id');
const auto = TrackRef.auto(TrackType.video);

/// An engine, and a newest mpv that plays [rows] over a line the test decides on.
final class _Stream {
  _Stream(this.it, this._mpvs);

  final EngineUnderTest it;
  final List<MpvWithTracks> _mpvs;
  MpvWithTracks get _mpv => _mpvs.last;

  int? get picture => _mpv.playing('video');
  int? get sound => _mpv.playing('audio');

  /// What mpv was asked for since the last [forget], but for what it was asked to
  /// read and for its pause.
  Iterable<String> get asked => [
    for (final request in it.fake.requests.skip(_known))
      if (!request.startsWith('get ') && request != 'set pause') request,
  ];
  int _known = 0;

  /// The options that mpv was last told to open something with.
  Map<Object?, Object?> get options {
    final loads = it.fake.commands.where((it) => it.first == 'loadfile');
    final arguments = loads.last[1]! as Map<Object?, Object?>;
    return arguments['options']! as Map<Object?, Object?>;
  }

  /// The most bits a second that a quality may need at the start.
  int get limit => int.parse(options['hls-bitrate']! as String);

  double _bytes = 0;

  /// So many seconds of the film are there before its first picture.
  double _came = 0;

  void forget() => _known = it.fake.requests.length;

  /// [saysSo]: the source says whether it is live.
  void open({
    bool isLive = false,
    bool saysSo = true,
    int? maxHeight,
    PlaybackSource? source,
    String format = 'hls',
  }) => it.ask(
    (engine) => engine.open(
      source ??
          RemoteSource(
            uri: Uri.parse('https://host.example/master'),
            mediaType: switch (format) {
              'hls' => MediaType.hls,
              'dash' => MediaType.dash,
              _ => MediaType.progressive,
            },
            isLiveHint: saysSo ? isLive : null,
          ),
      start: isLive ? null : const Duration(minutes: 5),
      // Room for what goes() has ahead.
      budget: BufferBudget.test.copyWith(
        maxBytes: 64 << 20,
        maxBuffer: const Duration(minutes: 1),
      ),
      preferences: TrackPreferences(maxVideoHeight: maxHeight),
    ),
  );

  /// mpv opens what it was told to, and takes the best quality it may, or the
  /// lowest.
  void load({String format = 'hls', List<Track>? of, int? aid}) {
    of ??= rows;
    _bytes = _came = 0;
    final pictures = of.where((row) => row['type'] == 'video').toList();
    int rate(Track row) => row['hls-bitrate'] as int? ?? 0;
    // Of two alike it takes the first.
    final fitting = pictures.where((row) => rate(row) <= limit);
    final best = maxBy(fitting, rate) ?? pictures.first;
    it.load({
      ..._mpv.film(of, vid: best['id']! as int, aid: aid ?? best['id']! as int),
      'file-format': format,
      'demuxer-cache-state': null,
    });
  }

  /// The app opens the stream, and mpv plays it.
  void play({
    bool isLive = false,
    int? maxHeight,
    PlaybackSource? source,
    String format = 'hls',
  }) {
    open(isLive: isLive, maxHeight: maxHeight, source: source, format: format);
    load(format: format);
    it.show(300);
    expect(it.state, PlaybackState.ready);
  }

  /// So long the line carries [line] Mbit/s, with that many seconds loaded
  /// [ahead].
  void goes(double time, {required double line, double ahead = 30}) {
    for (var tick = 0; tick < time * 4; tick++) {
      _bytes += line * 1e6 / 8 / 4;
      final position = it.fake.properties['time-pos'] as double? ?? 0;
      it.fake.properties['demuxer-cache-state'] = {
        ...cacheOf(position + ahead, start: position),
        'cache-duration': ahead,
        'raw-input-rate': (line * 1e6 / 8).round(),
        'total-bytes': _bytes.round(),
      };
      it.pass(seconds(0.25));
    }
  }

  /// So many parts of a channel, one every two seconds. Each has [mbit] and is
  /// there in a tenth of a second.
  void parts(int count, {required double mbit}) {
    for (var part = 0; part < count; part++) {
      for (var step = 0; step < 40; step++) {
        if (step < 2) _bytes += mbit * 1e6 / 8 / 2;
        final position = it.fake.properties['time-pos']! as double;
        _edge = max(_edge, position + 4);
        if (step < 2) _edge += 1;
        it.fake.properties['demuxer-cache-state'] = {
          ...cacheOf(_edge, start: position),
          'cache-duration': _edge - position,
          'raw-input-rate': 0,
          'total-bytes': _bytes.round(),
        };
        it.pass(const Duration(milliseconds: 50));
      }
    }
  }

  double _edge = 0;

  /// Before the first picture so much of the film comes in each second, over
  /// [line] Mbit/s. mpv has to begin at a key frame four seconds before it. Of a
  /// live stream it knows no more than it holds.
  void comes(
    double time, {
    required double film,
    required double line,
    bool isLive = false,
  }) {
    final start = isLive ? 0.0 : it.position - 4;
    for (var tick = 0; tick < time * 4; tick++) {
      _bytes += line * 1e6 / 8 / 4;
      _came += film / 4;
      it.fake.properties['demuxer-cache-state'] = {
        ...cacheOf(start + _came, start: start),
        'cache-duration': 0.0,
        'raw-input-rate': (line * 1e6 / 8).round(),
        'total-bytes': _bytes.round(),
      };
      if (isLive) it.fake.properties['duration'] = start + _came;
      it.pass(seconds(0.25));
    }
  }

  /// mpv has read all it wants to for now.
  void rests() {
    final cache = it.fake.properties['demuxer-cache-state']! as Track;
    it.fake.properties['demuxer-cache-state'] = {...cache, 'idle': true};
    it.pass(seconds(1));
  }

  /// The picture stands for so long, though something comes.
  void stalls(double time, {required double line}) {
    it.tell(
      (fake) => fake
        ..change('paused-for-cache', true)
        ..change('core-idle', true),
    );
    goes(time, line: line, ahead: 0);
    it.tell(
      (fake) => fake
        ..change('paused-for-cache', false)
        ..change('core-idle', false),
    );
  }

  /// The viewer goes back by so many seconds, and watches all that is in mpv's
  /// memory. It reads on only then.
  void goesBack(double time) {
    final edge = it.position + 5;
    Map<String, Object?> memory() => {
      ...cacheOf(edge, start: 300, idle: true),
      'cache-duration': edge - it.position,
    };
    it
      ..tell((fake) => fake.properties['demuxer-cache-state'] = memory())
      ..pass(seconds(0.5));
    final target = it.position - time;
    it
      ..seek(target)
      ..land(target);
    while (it.position < edge - 5) {
      it.fake.properties['demuxer-cache-state'] = memory();
      it.pass(seconds(1));
    }
    goes(2, line: 9, ahead: 5);
  }

  /// The viewer pauses for so long.
  void waits(double time) {
    pause();
    final position = it.position;
    it.fake.properties['demuxer-cache-state'] = {
      ...cacheOf(position + 5, start: position - 20, idle: true),
      'cache-duration': 5.0,
    };
    it
      ..pass(seconds(time))
      ..ask((engine) => engine.play());
    goes(2, line: 9, ahead: 5);
  }

  void select(TrackRef ref) => it.ask((engine) => engine.selectTrack(ref));
  void pause() => it.ask((engine) => engine.pause());
}

void qualityTests({required bool isQuick}) {
  /// [line] is what is known of it from before, in Mbit/s.
  void onLine(
    double? line,
    void Function(_Stream stream) body, {
    bool isWayland = false,
    int? limitError,
    bool goesOver = false,
  }) {
    final mpvs = <MpvWithTracks>[];
    EngineUnderTest.run(
      isQuick: isQuick,
      platform: isWayland ? MpvPlatform.linux : MpvPlatform.macos,
      isWayland: isWayland,
      setUp: (fake) {
        if (goesOver) fake.refusedOptions.remove('track-change-ahead');
        if (limitError != null) {
          fake.refusedOptions['vid-max-height'] = limitError;
        }
        mpvs.add(MpvWithTracks(fake, MadeUpDisk()));
      },
      (it) {
        if (line != null) LineSpeed.shared.recall((line * 1e6).round());
        body(_Stream(it, mpvs));
      },
    );
  }

  group('when the server of what plays is lost,', () {
    const lost = MpvLogMessage(
      prefix: 'curl',
      level: 'warn',
      text: 'Lost the server (Could not connect to server), waiting for it',
    );
    Track on(int server, Track track) => {
      ...track,
      if (track['type'] == 'video') 'hls-bitrate': 3000000,
      'metadata': {'variant_server': '$server'},
    };

    /// The film plays, and its server is lost with so many seconds [ahead]. Each
    /// tick a second of them plays, and nothing comes.
    void loses(
      List<Track> of,
      void Function(_Stream stream, void Function(int seconds) goesOn) body, {
      String format = 'dash',
      double lead = 0,
      bool goesOver = false,
    }) => onLine(9, goesOver: goesOver, (stream) {
      stream
        ..open(format: format)
        ..load(format: format, of: of, aid: 1);
      stream.it.show(300);
      stream.goes(12, line: 9, ahead: 14);
      expect(stream.picture, 1);
      stream.forget();
      stream.it.fake.emit(lost);
      final end = stream.it.position + 14;
      void goesOn(int time) {
        for (var tick = 0; tick < time * 4; tick++) {
          final left = end - stream.it.position;
          stream.it.fake.properties['demuxer-cache-state'] = {
            ...cacheOf(end, start: 300),
            'cache-duration': left,
            'raw-input-rate': 0,
            'total-bytes': 1,
            'ts-per-stream': [
              {
                'type': 'video',
                'cache-end': end + lead,
                'cache-duration': left + lead,
              },
              {'type': 'audio', 'cache-end': end, 'cache-duration': left},
            ],
          };
          stream.it.pass(seconds(0.25));
        }
      }

      body(stream, goesOn);
    });

    test('a film goes on from the other one when little is left', () {
      loses(
        format: 'hls',
        [
          on(0, picture(1, programs: [0])),
          on(0, sound(1, programs: [0])),
          on(1, picture(2, programs: [1])),
          on(1, sound(2, programs: [1])),
        ],
        (stream, goesOn) {
          goesOn(3);
          expect(stream.asked, isEmpty, reason: 'it has eleven seconds');
          goesOn(3);
          expect(stream.asked, ['set vid', 'set aid']);
          expect((stream.picture, stream.sound), (2, 2));
          expect(stream.it.state, PlaybackState.ready);
          // The next one gets its time, and there is no third.
          goesOn(4);
          expect(stream.asked, hasLength(2));
        },
      );
    });

    test('a sound of its own goes along, if it is there as well', () {
      loses(
        [
          on(0, picture(1, programs: [0])),
          on(1, picture(2, programs: [0])),
          on(0, sound(1, language: 'en', programs: [0])),
          on(1, sound(2, language: 'de', programs: [0])),
          on(1, sound(3, language: 'en', programs: [0])),
        ],
        (stream, goesOn) {
          goesOn(6);
          expect((stream.picture, stream.sound), (2, 3));
        },
      );
    });

    test('a sound that is still there stays', () {
      loses(
        [
          on(0, picture(1, programs: [0])),
          on(1, picture(2, programs: [0])),
          on(1, sound(1, language: 'en', programs: [0])),
          on(2, sound(2, language: 'en', programs: [0])),
        ],
        (stream, goesOn) {
          goesOn(6);
          expect((stream.picture, stream.sound), (2, 1));
        },
      );
    });

    test('only the sound goes when only that is lost', () {
      loses(
        lead: 2,
        [
          on(1, picture(1, programs: [0])),
          on(0, picture(2, programs: [0])),
          on(0, sound(1, language: 'en', programs: [0])),
          on(1, sound(2, language: 'en', programs: [0])),
        ],
        (stream, goesOn) {
          goesOn(6);
          expect(stream.asked, ['set aid']);
          expect((stream.picture, stream.sound), (1, 2));
          // Nor does the film go back to where the sound was lost just now.
          goesOn(7);
          expect(stream.asked, ['set aid']);
        },
      );
    });

    List<Track> twoServers({int second = 3000000}) => [
      on(0, picture(1, programs: [0])),
      on(0, sound(1, programs: [0])),
      {
        ...on(1, picture(2, programs: [1])),
        'hls-bitrate': second,
      },
      on(1, sound(2, programs: [1])),
    ];

    test('it does not go to and fro over a line that just carries it', () {
      loses(format: 'hls', twoServers(), (stream, goesOn) {
        goesOn(6);
        expect((stream.picture, stream.sound), (2, 2));
        final played = <int?>[];
        for (var i = 0; i < 60; i++) {
          stream.goes(1, line: 4, ahead: 8);
          if (played.lastOrNull != stream.picture) played.add(stream.picture);
        }
        expect(played, [2]);
      });
    });

    test('a computer without a network stays with its server', () {
      loses(format: 'hls', twoServers(), (stream, goesOn) {
        stream.it.isOnline = false;
        goesOn(12);
        expect(stream.asked.where((it) => it.endsWith('id')), isEmpty);
      });
    });

    for (final (isPicked, goesOver) in [
      (false, false),
      (false, true),
      (true, false),
      (true, true),
    ]) {
      final who = isPicked ? 'what the viewer picked' : 'the best quality';
      final how = goesOver ? 'unseen' : 'with a stop';
      test('$who comes back once its server may be there again, $how', () {
        loses(format: 'hls', twoServers(second: 800000), (stream, goesOn) {
          if (isPicked) stream.select(quality(1));
          goesOn(6);
          expect(stream.picture, 2);
          stream.goes(40, line: 20, ahead: 40);
          expect(stream.picture, 2);
          stream.goes(200, line: 20, ahead: 40);
          expect(stream.picture, isPicked && !goesOver ? 2 : 1);
          // Without that the viewer would see it, but not at a seek.
          if (isPicked) stream.it.seek(700);
          expect(stream.picture, 1);
        }, goesOver: goesOver);
      });
    }

    test('nothing changes if only a sound is lost that is nowhere else', () {
      loses(
        lead: 2,
        [
          on(1, picture(1, programs: [0])),
          on(0, picture(2, programs: [0])),
          on(0, sound(1, language: 'en', programs: [0])),
        ],
        (stream, goesOn) {
          goesOn(12);
          expect(stream.asked.where((it) => it.endsWith('id')), isEmpty);
        },
      );
    });

    test('a sound that the viewer picks meanwhile stays', () {
      loses(
        lead: 2,
        [
          on(1, picture(1, programs: [0])),
          on(0, sound(1, language: 'en', programs: [0])),
          on(1, sound(2, language: 'en', programs: [0])),
          on(1, sound(3, language: 'de', programs: [0])),
        ],
        (stream, goesOn) {
          final release = stream.it.fake.hold('aid');
          goesOn(3);
          stream.select(const TrackRef(TrackType.audio, 'a:3'));
          goesOn(3);
          release();
          goesOn(1);
          expect(stream.sound, 3);
          expect(
            [
              for (final (name, value) in stream.it.fake.sets)
                if (name == 'aid') value,
            ],
            [3],
          );
        },
      );
    });

    test('nothing changes where all is on one', () {
      loses(
        [
          on(0, picture(1, programs: [0])),
          on(0, picture(2, programs: [0])),
          on(0, sound(1, language: 'en', programs: [0])),
          on(0, sound(2, language: 'en', programs: [0])),
        ],
        (stream, goesOn) {
          goesOn(12);
          expect(stream.asked.where((it) => it.endsWith('id')), isEmpty);
        },
      );
    });
  });

  group('a film whose sound is refused from here on', () {
    void refuse(_Stream stream) {
      for (final (prefix, level, text) in const [
        ('curl', 'error', 'HTTP error 404'),
        (
          'ffmpeg/demuxer',
          'warn',
          'hls: Segment 9 of playlist 1 failed too many times, skipping',
        ),
      ]) {
        stream.it.fake.emit(
          MpvLogMessage(prefix: prefix, level: level, text: text),
        );
      }
    }

    /// It plays, and has the sound for ten seconds more and the picture for sixty.
    /// Nothing more of the sound comes.
    void falls(void Function(_Stream stream, void Function(int) goesOn) body) =>
        onLine(9, (stream) {
          Track of(int id, String language, int program) =>
              sound(id, language: language, programs: [program]);
          stream
            ..open()
            ..load(
              of: [
                {
                  ...picture(1, programs: [0]),
                  'hls-bitrate': 3000000,
                },
                of(1, 'en', 0),
                of(2, 'en', 0),
                of(3, 'de', 0),
              ],
              aid: 1,
            );
          stream.it.show(300);
          stream.goes(4, line: 9, ahead: 14);
          stream.forget();
          stream.it.fake.sets.clear();
          refuse(stream);
          final here = stream.it.position;
          body(stream, (time) {
            for (var tick = 0; tick < time * 4; tick++) {
              stream.it.fake.properties['demuxer-cache-state'] = {
                ...cacheOf(here + 10, start: 300),
                'cache-duration': here + 10 - stream.it.position,
                'raw-input-rate': 0,
                'total-bytes': 1,
                'ts-per-stream': [
                  for (final (type, end) in [('video', 60), ('audio', 10)])
                    {
                      'type': type,
                      'cache-end': here + end,
                      'cache-duration': here + end - stream.it.position,
                    },
                ],
              };
              stream.it.pass(seconds(0.25));
            }
          });
        });

    Iterable<Object> sounds(_Stream stream) => [
      for (final (name, value) in stream.it.fake.sets)
        if (name == 'aid') value,
    ];

    test('goes on with another one like it once that has played', () {
      falls((stream, goesOn) {
        goesOn(9);
        expect(stream.sound, 1);
        // More of the old one is refused until that is done.
        final release = stream.it.fake.hold('aid');
        goesOn(2);
        refuse(stream);
        goesOn(1);
        release();
        goesOn(4);
        expect(stream.sound, 2);
        expect(sounds(stream), [2]);
        expect(stream.it.events, isNot(contains(isA<Failed>())));
        expect(stream.it.events, isNot(contains(isA<SoundMissing>())));
      });
    });

    test('says so once if there is no other', () {
      falls((stream, goesOn) {
        goesOn(11);
        expect(stream.sound, 2);
        expect(stream.it.events.whereType<SoundMissing>(), isEmpty);
        refuse(stream);
        goesOn(3);
        expect(stream.it.events.whereType<SoundMissing>(), hasLength(1));
        // The viewer looks for one that is there. The app has heard it.
        stream.select(const TrackRef(TrackType.audio, 'a:3'));
        refuse(stream);
        goesOn(3);
        expect(stream.it.events.whereType<SoundMissing>(), hasLength(1));
        expect(stream.it.state, PlaybackState.ready);
        expect(sounds(stream), [2, 3]);
      });
    });

    test('keeps the one that the viewer picks in that moment', () {
      falls((stream, goesOn) {
        goesOn(9);
        final release = stream.it.fake.hold('aid');
        stream.select(const TrackRef(TrackType.audio, 'a:3'));
        goesOn(2);
        release();
        goesOn(1);
        expect(sounds(stream), [3]);
        expect(stream.sound, 3);
      });
    });
  });

  test('a change that is cut short leaves nothing behind in mpv', () {
    onLine(9, goesOver: true, (stream) {
      stream.play();
      final release = stream.it.fake.hold('track-change-ahead');
      stream
        ..select(quality(2))
        ..open();
      release();
      stream
        ..load()
        ..it.show(300)
        ..goes(12, line: 9, ahead: 14);
      final sets = stream.it.fake.sets.where(
        (it) => it.$1 == 'track-change-ahead',
      );
      expect(sets.first.$2, 4.0);
      expect(sets.last.$2, 0.0);
    });
  });

  group('at the start', () {
    test('the open asks for the bitrate the estimate allows', () {
      for (final (line, limit, picture) in [
        (null, 5600000, 4),
        (20.0, 14000000, 5),
        (4.3, 3010000, 3),
        (0.5, 350000, 1),
      ]) {
        onLine(line, (stream) {
          stream.play();
          expect(stream.limit, limit);
          expect(stream.picture, picture);
          stream.goes(8, line: line ?? 8);
          expect(stream.asked.where((it) => it.endsWith('id')), isEmpty);
        });
      }
    });

    test('too tall a quality is changed before the first picture', () {
      onLine(20, (stream) {
        stream
          ..open(maxHeight: 720)
          ..forget()
          ..load();
        expect(stream.asked, ['set vid', 'set aid']);
        expect((stream.picture, stream.sound), (3, 3));
        expect(stream.it.state, isNot(PlaybackState.ready));
        stream.it.show(300);
        expect(stream.it.state, PlaybackState.ready);
        final playing = stream.it.engine.tracks.where((it) => it.selected);
        expect(playing.map((it) => it.ref), [
          quality(3),
          const TrackRef(TrackType.audio, 'a:1'),
        ]);
      });
    });

    test(
      'so is one larger than the screens need, as they are at that open',
      () {
        onLine(20, (stream) {
          stream.it.screens = const [(size: Size(1920, 1080), scale: 1)];
          stream.play();
          expect(stream.picture, 4);
          // Another screen, and the app is told nothing.
          stream.it.screens = const [
            (size: Size(1920, 1080), scale: 1),
            (size: Size(2560, 1440), scale: 1),
          ];
          stream.play();
          expect(stream.picture, 5);
          stream.play(maxHeight: 720);
          expect(stream.picture, 3);
        });
      },
    );

    test('mpv hears of both limits before it opens the film', () {
      Object? told(_Stream stream, String name) => stream.options[name];
      onLine(20, (stream) {
        stream.it.screens = const [(size: Size(1920, 1080), scale: 1)];
        stream.play(maxHeight: 720);
        expect(told(stream, 'vid-max-height'), '720');
        expect(told(stream, 'vid-enough'), '1535x864');

        // Whoever picks a quality gets it, also when the film is opened again.
        stream.play();
        stream.it
          ..ask((engine) => engine.selectTrack(quality(5)))
          ..ask((engine) => engine.playback.reopen(seconds(10)));
        expect(stream.options.keys, isNot(contains('vid-enough')));
        stream
          ..load()
          ..it.show(10)
          ..it.ask((engine) => engine.selectTrack(auto))
          ..it.ask((engine) => engine.playback.reopen(seconds(10)));
        expect(told(stream, 'vid-max-height'), '0');
        expect(told(stream, 'vid-enough'), '1535x864');
      });
      // One of the system may have no such option.
      onLine(20, limitError: -5, (stream) {
        stream.play();
        expect(stream.options.keys, isNot(contains('vid-enough')));
      });
    });

    test('on Wayland mpv says how large the screen is', () {
      onLine(20, isWayland: true, (stream) {
        // 1440 lines at 200 percent, or 1080 at 125: Flutter says the same.
        stream.it.screens = const [(size: Size(1280, 720), scale: 2)];
        stream.play();
        expect(stream.picture, 4);
        stream.it.tell(
          (fake) => fake
            ..change('display-width', 2560)
            ..change('display-height', 1440),
        );
        stream.play();
        expect(stream.picture, 5);
      });
    });

    test('a quality whose picture would be long in coming goes down before it, '
        'once, and back to the place it was opened at', () {
      onLine(20, (stream) {
        stream
          ..open()
          ..load()
          ..forget()
          ..comes(0.75, film: 0.3, line: 2.4);
        expect(stream.asked, isEmpty);
        expect(stream.picture, 5);
        stream.comes(0.5, film: 0.3, line: 2.4);
        expect(stream.asked, ['set vid', 'set aid', 'command seek']);
        expect(stream.it.fake.commands.last, ['seek', 300.0, 'absolute+exact']);
        expect((stream.picture, stream.sound), (2, 2));
        expect(stream.it.state, PlaybackState.opening);
        expect(stream.it.position, 300);

        // Even if the line gets worse still.
        stream
          ..forget()
          ..comes(4, film: 0.1, line: 0.2);
        expect(stream.asked, isEmpty);
        stream.it
          ..land(300)
          ..show(300);
        expect(stream.it.state, PlaybackState.ready);
        // The next film knows it.
        stream.play();
        expect(stream.limit, lessThan(1700000));
      });
    });

    test('so does a film whose source says nothing, once its playlist says that it '
        'is whole', () {
      onLine(20, (stream) {
        stream
          ..open(saysSo: false)
          ..load()
          ..it.tell(
            (fake) => fake.change(
              'metadata/by-key/hls_list',
              'index=0 first=1 parts=100 length=600.000 target=6.000 ends=1 '
                  'dropped=0 left=50 fetches=1',
            ),
          )
          ..forget()
          ..comes(1.25, film: 0.3, line: 2.4);
        expect(stream.asked, ['set vid', 'set aid', 'command seek']);
        expect(stream.picture, 2);
      });
    });

    test('a film that comes as fast as it plays keeps its quality', () {
      onLine(20, (stream) {
        stream
          ..open()
          ..load()
          ..forget()
          ..comes(4, film: 1.05, line: 8.5);
        expect(stream.asked, isEmpty);
        stream.it.show(300);
        expect((stream.picture, stream.limit), (5, 14000000));
      });
    });

    test('so does what may be live, which comes no faster than it is made', () {
      for (final format in ['hls', 'dash']) {
        for (final saysSo in [true, false]) {
          onLine(20, (stream) {
            stream
              ..open(isLive: true, saysSo: saysSo, format: format)
              ..load(format: format)
              ..forget()
              ..comes(6, film: 0.1, line: 0.8, isLive: true);
            expect(stream.asked, isEmpty, reason: '$format, $saysSo');
          });
        }
      }
    });

    test('that holds for a new open only, and the next one knows better', () {
      onLine(20, (stream) {
        stream.play(maxHeight: 720);
        expect(stream.picture, 3);
        stream.it.ask((engine) => engine.playback.reopen(seconds(50)));
        expect(stream.limit, 3000000);
        stream.load();
        expect(stream.picture, 3);
        stream.play();
        expect((stream.limit, stream.picture), (14000000, 5));
      });
    });

    test('what this computer has or serves is played in its best quality, and '
        'says nothing of the line', () {
      for (final source in [
        LocalSource(Uri.file('/films/master.m3u8')),
        TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
      ]) {
        onLine(null, (stream) {
          stream.play(source: source);
          expect(stream.limit, greaterThan(100000000));
          expect(stream.picture, 5);
          stream.goes(30, line: 400);
          expect(LineSpeed.shared.isKnown, isFalse);
          stream.play();
          expect(stream.limit, 5600000);
        });
      }
    });

    test('a film whose pictures are no qualities is left alone', () {
      onLine(20, (stream) {
        stream
          ..open(maxHeight: 720, format: 'mkv')
          ..load(
            format: 'mkv',
            of: [
              for (final row in rows) {...row}..remove('hls-bitrate'),
            ],
          )
          ..it.show(300)
          ..goes(40, line: 100)
          ..it.seek(400)
          ..it.land(400);
        expect(stream.asked.where((it) => it.endsWith('id')), isEmpty);
      });
    });
  });

  group('while it plays', () {
    test('a line that has become slow gets a quality it can carry', () {
      onLine(8, (stream) {
        stream
          ..play()
          ..goes(20, line: 8)
          ..forget()
          ..goes(12, line: 2, ahead: 20);
        expect(stream.asked, isEmpty, reason: 'There is enough yet.');
        stream.goes(10, line: 2, ahead: 3);
        expect(stream.asked, ['set vid', 'set aid']);
        expect((stream.picture, stream.sound), (1, 1));
        expect(stream.it.state, PlaybackState.ready);
      });
    });

    test('at double speed the line has to carry twice as much', () {
      for (final (speed, picture) in [(1.0, 4), (2.0, 2)]) {
        onLine(8, (stream) {
          stream
            ..play()
            ..it.ask((engine) => engine.setRate(speed))
            ..goes(30, line: 8, ahead: 3);
          expect(stream.picture, picture);
        });
      }
    });

    test('a change of quality goes out before the seek that hides it', () {
      onLine(4.3, (stream) {
        stream
          ..play()
          ..goes(60, line: 11.9);
        expect(stream.picture, 3);
        stream
          ..forget()
          ..it.seek(500);
        expect(stream.asked, ['set vid', 'set aid', 'command seek']);
        expect((stream.picture, stream.sound), (5, 5));
        stream
          ..it.land(500)
          ..forget()
          ..it.seek(100);
        expect(stream.asked, ['command seek'], reason: 'It has the best.');
      });
    });

    test('while the viewer drags the slider the quality stays, and changes '
        'with the last seek', () {
      onLine(4.3, (stream) {
        final it = stream.it;
        stream
          ..play()
          ..goes(60, line: 11.9);
        it.ask((engine) => engine.setScrubbing(true));
        stream.forget();
        for (final position in [100.0, 200.0, 350.0]) {
          it
            ..seek(position, mode: SeekMode.keyframe)
            ..land(position - 1);
        }
        expect(stream.asked, hasLength(3));
        expect(stream.asked.toSet(), {'command seek'});
        stream.forget();
        it.ask((engine) => engine.setScrubbing(false));
        expect(stream.asked, ['set vid', 'set aid', 'command seek']);
        expect(it.fake.commands.last, ['seek', 350.0, 'absolute+exact']);
      });
    });

    test('a pause brings the better one, though nothing moves any more', () {
      onLine(4.3, (stream) {
        final it = stream.it;
        stream
          ..play()
          ..goes(20, line: 11.9)
          ..pause()
          ..rests();
        it.pass(seconds(7));
        expect(stream.picture, 3, reason: 'The buffer is healthy for 28 s.');
        it.pass(seconds(4));
        expect((stream.picture, stream.sound), (5, 5));
        it.pass(seconds(1));
        expect(it.clock.timers, 0, reason: 'There is no better one.');
      });
    });

    test('a pause in which none can come needs no looking after', () {
      onLine(4.3, (stream) {
        stream
          ..play()
          ..goes(20, line: 4.3)
          ..pause()
          ..goes(1, line: 4.3)
          ..rests();
        expect(stream.it.clock.timers, 0);
      });
    });

    test('two quick seeks never leave picture and sound of two qualities', () {
      for (final slow in ['vid', 'aid', 'seek']) {
        onLine(4.3, (stream) {
          stream
            ..play()
            ..goes(60, line: 11.9)
            ..forget();
          final letGo = stream.it.fake.hold(slow);
          stream.it
            ..seek(100)
            ..seek(400)
            ..seek(500);
          letGo();
          stream.it
            ..tell((_) {})
            ..land(500);
          expect((stream.picture, stream.sound), (5, 5));
          expect(stream.asked.take(2), ['set vid', 'set aid']);
          expect(stream.asked.skip(2).toSet(), {'command seek'});
          expect(stream.it.fake.commands.last[1], 500.0);
          expect(stream.it.position, closeTo(500, 0.1));
        });
      }
    });
  });

  group("the viewer's pick", () {
    test('the wait for a sound or a quality that was picked is no stall', () {
      onLine(20, (stream) {
        stream
          ..open()
          ..load(
            of: [
              for (final row in rows)
                if (row['type'] == 'video') {...row, 'program-ids': null},
              sound(1, language: 'en'),
              sound(2, language: 'ja'),
            ],
          )
          ..it.show(300)
          ..goes(40, line: 20);
        expect(stream.picture, 5);
        for (final pick in [
          const TrackRef(TrackType.audio, 'a:2'),
          const TrackRef(TrackType.audio, 'a:1'),
          quality(4),
          quality(5),
        ]) {
          // mpv is slow to answer, and the picture plays on meanwhile.
          final letGo = stream.it.fake.hold(
            pick.type == TrackType.audio ? 'aid' : 'vid',
          );
          stream
            ..select(pick)
            ..goes(2.5, line: 20);
          letGo();
          stream
            ..goes(0.5, line: 20)
            ..stalls(1.5, line: 20)
            ..goes(11, line: 20);
        }
        stream
          ..select(auto)
          ..forget()
          ..goes(60, line: 20);
        expect(stream.picture, 5);
        expect(stream.asked, isEmpty);
        // Without a pick they are stalls.
        stream
          ..stalls(1.5, line: 20)
          ..goes(11, line: 20)
          ..stalls(1.5, line: 20)
          ..goes(1, line: 20);
        expect(stream.picture, 4);
      });
    });

    test('nor is the wait where mpv has to be sent back for the track, which '
        'shows at once', () {
      onLine(20, (stream) {
        final it = stream.it;
        stream
          ..open()
          ..load(
            of: [
              for (final row in rows)
                if (row['type'] == 'video') {...row, 'program-ids': null},
              sound(1, language: 'en'),
              sound(2, language: 'ja'),
            ],
          )
          ..it.show(300)
          ..goes(40, line: 20)
          .._mpv.thenHolds = (held) => held;
        for (final id in [2, 1]) {
          stream
            ..forget()
            ..select(TrackRef(TrackType.audio, 'a:$id'));
          expect(stream.asked, contains('command drop-buffers'));
          final at = it.position;
          // Until mpv begins with that it says the place of the seek before.
          final time = it.fake.properties['time-pos'];
          it.fake.properties['time-pos'] = 300.0;
          stream.goes(0.25, line: 20);
          it.fake.properties['time-pos'] = time;
          it.tell(
            (fake) => fake
              ..properties['core-idle'] = true
              ..emit(const MpvSeek())
              ..change('seeking', true),
          );
          expect(it.state, PlaybackState.buffering);
          expect(it.position, closeTo(at, 0.3));
          stream.goes(4, line: 20);
          expect(it.state, PlaybackState.buffering);
          it
            ..tell((fake) => fake.change('seeking', false))
            ..show(at);
          expect(it.state, PlaybackState.ready);
          expect(it.position, closeTo(at, 0.3));
          stream.goes(11, line: 20);
        }
        stream
          ..forget()
          ..goes(60, line: 20);
        expect(stream.picture, 5);
        expect(stream.asked, isEmpty);
      });
    });

    test('a picked quality stays through stalls and repairs', () {
      onLine(8, (stream) {
        stream
          ..play()
          ..select(quality(5))
          ..goes(20, line: 1, ahead: 2)
          ..stalls(30, line: 1)
          ..goes(20, line: 1, ahead: 2);
        expect((stream.picture, stream.sound), (5, 5));
        stream.it.ask((engine) => engine.playback.reopen(seconds(50)));
        stream.load();
        expect((stream.picture, stream.sound), (5, 5));
        stream
          ..it.show(50)
          ..goes(60, line: 1, ahead: 2)
          ..stalls(12, line: 1);
        expect((stream.picture, stream.sound), (5, 5));
      });
    });

    test('auto brings the best at once', () {
      for (final isLive in [false, true]) {
        onLine(20, (stream) {
          stream
            ..play(isLive: isLive)
            ..select(quality(1))
            ..goes(12, line: 20)
            ..forget()
            ..select(auto);
          expect(stream.asked, ['set vid', 'set aid']);
          expect((stream.picture, stream.sound), (5, 5));
        });
      }
    });

    test('one that comes while a change waits wins', () {
      for (final slow in ['vid', 'aid']) {
        onLine(4.3, (stream) {
          stream
            ..play()
            ..goes(60, line: 11.9);
          final letGo = stream.it.fake.hold(slow);
          stream
            ..it.seek(400)
            ..select(quality(1));
          letGo();
          stream
            ..it.tell((_) {})
            ..it.land(400);
          expect((stream.picture, stream.sound), (1, 1));
          stream
            ..goes(60, line: 100)
            ..it.seek(100)
            ..it.land(100);
          expect((stream.picture, stream.sound), (1, 1));
        });
      }
    });
  });

  group('live', () {
    test('it goes down once the picture has to wait', () {
      onLine(8, (stream) {
        stream
          ..play(isLive: true)
          ..goes(60, line: 60, ahead: 8)
          ..it.seek(290)
          ..it.land(290)
          ..goes(1, line: 60, ahead: 8);
        expect(stream.picture, 4);
        stream
          ..forget()
          ..goes(25, line: 2, ahead: 3);
        expect(stream.asked, isEmpty, reason: 'It comes as it is made.');
        stream.stalls(12, line: 2);
        expect(stream.asked, ['set vid', 'set aid']);
        expect((stream.picture, stream.sound), (2, 2));
      });
    });

    test(
      'it goes up once while it plays, but not where pictures were lost',
      () {
        for (final (lost, picture) in [(0, 5), (40, 4)]) {
          onLine(8, (stream) {
            final properties = (stream..play(isLive: true)).it.fake.properties;
            properties['frame-drop-count'] = 12;
            stream.parts(8, mbit: 6);
            properties['frame-drop-count'] = 12 + lost;
            stream
              ..forget()
              ..parts(45, mbit: 6);
            expect(stream.picture, picture, reason: '$lost lost');
            expect(stream.asked, lost == 0 ? ['set vid', 'set aid'] : isEmpty);
          });
        }
      },
    );

    test('its one step goes as far as closer looks show the line to carry, and '
        'then they end', () {
      onLine(1.2, (stream) {
        int asked() => stream.it.fake.requests
            .where((it) => it == 'get demuxer-cache-state')
            .length;
        stream
          ..play(isLive: true)
          ..parts(3, mbit: 1.6);
        expect(stream.picture, 1);
        var before = asked();
        stream.parts(1, mbit: 1.6);
        expect(asked() - before, greaterThan(35));
        // Within one look of the usual ones a part is worth 6.4 Mbit/s, which is
        // enough for the second quality at best.
        stream.parts(32, mbit: 1.6);
        expect(stream.picture, 3);
        before = asked();
        stream.parts(5, mbit: 6);
        expect(asked() - before, lessThan(50));
      });
    });

    test('not by the parts of a channel whose sound has a list of its own', () {
      onLine(1.2, (stream) {
        final pictures = rows.where((row) => row['type'] == 'video');
        const programs = [0, 1, 2, 3, 4];
        stream
          ..open(isLive: true)
          ..load(
            of: [
              sound(1, title: 'English', programs: programs),
              ...pictures,
            ],
            aid: 1,
          )
          ..it.show(300)
          ..goes(4, line: 1, ahead: 8)
          ..parts(60, mbit: 1.6);
        expect(stream.picture, 1);
        expect(LineSpeed.shared.bitsPerSecond, lessThan(1500000));
      });
    });

    test('nobody looks more closely while a look is under way', () {
      onLine(1.2, (stream) {
        int asked() => stream.it.fake.requests
            .where((it) => it == 'get demuxer-cache-state')
            .length;
        stream
          ..play(isLive: true)
          ..parts(5, mbit: 1.6);
        final letGo = stream.it.fake.hold('time-pos');
        stream.it.pass(const Duration(milliseconds: 300));
        final before = asked();
        stream.it.pass(seconds(1));
        expect(asked(), before);
        letGo();
        stream.it.pass(seconds(1));
        expect(asked() - before, greaterThan(10));
      });
    });

    test('a step up that waits is off once the viewer drags the slider, and '
        'comes later', () {
      onLine(8, (stream) {
        final it = (stream..play(isLive: true)).it;
        stream.parts(25, mbit: 6);
        it.ask((engine) => engine.setScrubbing(true));
        stream
          ..forget()
          ..parts(15, mbit: 6);
        expect(stream.asked, isEmpty);
        final place = it.position - 4;
        it
          ..seek(place, mode: SeekMode.keyframe)
          ..land(place)
          ..ask((engine) => engine.setScrubbing(false));
        stream.parts(3, mbit: 6);
        expect(stream.asked, isNot(contains('set vid')));
        expect(stream.picture, 4);
        // Back at the edge.
        final edge = it.position + 5;
        it
          ..seek(edge)
          ..land(edge);
        expect(it.current.atLiveEdge, isTrue);
        stream.parts(330, mbit: 6);
        expect(stream.picture, 5);
      });
    });

    test('a live DASH change opens the stream again', () {
      onLine(8, (stream) {
        stream
          ..play(isLive: true, format: 'dash')
          ..goes(12, line: 8, ahead: 8)
          ..forget()
          ..stalls(12, line: 2);
        expect(stream.asked, ['command loadfile']);
        expect(stream.limit, 1600000);
        expect(stream.options['start'], isNot(contains('300')));
        final it = stream.it;
        expect(it.state, PlaybackState.buffering);
        stream.load(format: 'dash');
        it.show(330);
        expect((stream.picture, stream.sound), (2, 2));
        expect(it.state, PlaybackState.ready);
        expect(it.events.whereType<Failed>(), isEmpty);
        stream.stalls(12, line: 2);
        expect(
          stream.asked.where((it) => it == 'command loadfile'),
          hasLength(1),
          reason: 'Not twice in half a minute.',
        );
      });
    });

    test('a viewer who went back in it stays there, whatever it wants', () {
      onLine(9, (stream) {
        stream
          ..play(isLive: true, format: 'dash')
          ..goes(20, line: 9, ahead: 12);
        stream.it
          ..seek(stream.it.position)
          ..land(stream.it.position);
        stream
          ..goes(1, line: 2, ahead: 12)
          ..stalls(1.5, line: 2)
          ..goes(1, line: 2, ahead: 12)
          ..stalls(1.5, line: 2);
        // Now they go back by minutes, and all from there on is loaded.
        stream.it
          ..tell(
            (fake) => fake.properties['demuxer-cache-state'] = {
              ...cacheOf(330, start: 100),
              'cache-duration': 200.0,
            },
          )
          ..pass(seconds(0.5))
          ..seek(120)
          ..land(120);
        stream
          ..forget()
          ..goes(30, line: 2, ahead: 200)
          ..select(quality(1))
          ..goes(2, line: 9, ahead: 200)
          ..forget()
          ..select(auto)
          ..goes(5, line: 9, ahead: 200);
        expect(stream.asked, isEmpty);
        expect(stream.it.position, closeTo(157, 3));
      });
    });

    // mpv reads five seconds ahead of where the viewer is, so they are as far
    // behind as before once they have watched what was in its memory.
    for (final (how, leave) in [
      ('went back', (_Stream it) => it.goesBack(100)),
      ('was away', (_Stream it) => it.waits(180)),
    ]) {
      test('one who $how stays there also with little ahead', () {
        onLine(9, (stream) {
          stream
            ..play(isLive: true, format: 'dash')
            ..goes(120, line: 9, ahead: 5);
          leave(stream);
          expect(stream.it.current.atLiveEdge, isFalse);
          stream
            ..forget()
            ..goes(12, line: 2, ahead: 3.5)
            ..stalls(12, line: 2)
            ..goes(1, line: 2, ahead: 3);
          expect(stream.asked, isEmpty);
          stream
            ..select(quality(1))
            ..goes(3, line: 9, ahead: 5)
            ..forget()
            ..select(auto)
            ..goes(1, line: 9, ahead: 5);
          expect(stream.asked, isEmpty);
        });
      });
    }

    test('a viewer who goes back in it at that moment gets there', () {
      onLine(8, (stream) {
        final it = stream.it;
        stream
          ..play(isLive: true, format: 'dash')
          ..goes(12, line: 8, ahead: 8);
        final letGo = it.fake.hold('volume');
        it.ask((engine) => engine.setVolume(0.5));
        stream
          ..forget()
          ..stalls(12, line: 2)
          ..it.seek(290);
        letGo();
        it.tell((_) {});
        expect(stream.asked, ['command seek']);
      });
    });
  });

  test('whatever happens, picture and sound are of one quality, and the '
      "viewer's if they picked one", () {
    for (var number = 1; number <= 12; number++) {
      final random = Random(number);
      onLine(1 + random.nextDouble() * 12, (stream) {
        final it = stream.it;
        final held = <void Function()>[];
        void letGo() {
          for (final end in held) {
            end();
          }
          held.clear();
          it.tell((_) {});
        }

        TrackRef? picked;
        double? onItsWay;
        var heldFor = 0;
        stream.play();
        for (var i = 0; i < 60; i++) {
          // Neither a seek nor an answer takes for ever, or the film would have
          // failed.
          final late = onItsWay;
          onItsWay = null;
          switch (random.nextInt(9)) {
            case 0 || 1:
              stream.goes(
                random.nextDouble() * 40,
                line: random.nextDouble() * 16,
                ahead: random.nextDouble() * 12,
              );
            case 2:
              stream.stalls(random.nextDouble() * 12, line: 2);
            case 3:
              final position = 10.0 + random.nextInt(500);
              it.seek(position);
              random.nextBool() ? it.land(position) : onItsWay = position;
            case 4:
              final id = 1 + random.nextInt(5);
              stream.select(picked = quality(id));
            case 5:
              picked = null;
              stream.select(auto);
            case 6:
              it.ask(
                (engine) => random.nextBool() ? engine.pause() : engine.play(),
              );
            case 7:
              it.ask((engine) => engine.setScrubbing(random.nextBool()));
            case 8:
              random.nextBool()
                  ? letGo()
                  : held.add(
                      it.fake.hold(['vid', 'aid', 'seek'][random.nextInt(3)]),
                    );
          }
          if (late != null) it.land(late);
          heldFor = held.isEmpty ? 0 : heldFor + 1;
          if (heldFor > 2) letGo();
        }
        letGo();
        it.ask((engine) => engine.setScrubbing(false));
        stream.goes(2, line: 8);
        expect(stream.picture, stream.sound, reason: 'storm $number');
        if (picked != null) expect(quality(stream.picture!), picked);
        expect(it.events.whereType<Failed>(), isEmpty);
      });
    }
  });
}
