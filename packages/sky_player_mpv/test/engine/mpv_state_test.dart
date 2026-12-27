import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/film_judge.dart';
import 'package:sky_player_mpv/src/engine/film_reading.dart';
import 'package:sky_player_mpv/src/engine/mpv_state.dart';
import 'package:sky_player_mpv/src/engine/mpv_values.dart';
import 'package:sky_player_mpv/src/engine/playlist_facts.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const _entry = 1;

/// One film. The test says what mpv tells of it, and the clock stands until the
/// test moves it.
final class Film {
  Film({Duration? start, bool autoPlay = true, bool? isLive})
    : current = PlayerSnapshot.idle.opening(start: start, autoPlay: autoPlay) {
    state = MpvState(values, start: start, paused: !autoPlay, isLive: isLive)
      ..follow(_entry);
  }

  /// A film with its first picture up, ten minutes long.
  factory Film.playing({
    double time = 0,
    double duration = 600,
    bool? isLive,
    Map<String, Object?> facts = const {},
  }) => Film(isLive: isLive)
    ..begin(facts: {'duration': duration, ...facts})
    // mpv has it.
    ..state.pauseWish = null
    ..comeUp(time)
    ..settle();

  final values = MpvValues();
  final judge = FilmJudge(
    RemoteSource(
      uri: Uri.parse('https://host.example/film.mkv'),
      mediaType: MediaType.progressive,
    ),
  );
  late final MpvState state;
  PlayerSnapshot current;

  void tell(MpvEvent event) => state.receive(event);

  void change(String name, Object? value) {
    values[name] = value;
    tell(MpvPropertyChange(name, value));
  }

  /// mpv opens the file, and its values are read.
  void begin({int entry = _entry, Map<String, Object?> facts = const {}}) {
    tell(MpvStartFile(entry));
    tell(const MpvFileLoaded());
    state.know(state.file, {
      'duration': 600.0,
      'seekable': true,
      'demuxer-cache-state': cache(20),
      'audio-params': const {'samplerate': 48000},
      ...facts,
    });
  }

  /// mpv shows the first picture and plays.
  void comeUp(double time) {
    tell(const MpvPlaybackRestart());
    change('core-idle', false);
    look(time);
  }

  /// A look is asked for and comes in at once.
  void look(double? time, [Map<String, Object?> more = const {}]) {
    state.look(state.askLook(), {
      'time-pos': time,
      'duration': values['duration'],
      'demuxer-cache-state': values['demuxer-cache-state'],
      'eof-reached': false,
      'paused-for-cache': false,
      ...more,
    }, at: now);
  }

  /// mpv has nothing more to say, so the engine asks for the snapshot.
  PlayerSnapshot settle() {
    state.settle(current, now);
    return current = state.next(
      current,
      now,
      judge.judge(state.reading(current, now), now),
    );
  }

  /// The app asks for a seek, and mpv answers it.
  void seek(Duration target) {
    askSeek(target);
    state.seekAnswered(isDone: true, now: now);
  }

  void askSeek(Duration target) {
    current = current.seeking(target);
    state.seek(target);
  }

  /// mpv lands at [time].
  void land(double time) {
    tell(const MpvSeek());
    tell(const MpvPlaybackRestart());
    look(time);
  }

  double get position => current.clock.now.inMicroseconds / 1e6;
  FilmReading get reading => state.reading(current, now);
}

/// What `demuxer-cache-state` says when the film is there from [start] to [end].
Map<String, Object?> cache(
  double end, {
  double start = 0,
  bool idle = false,
  bool eof = false,
  double? newest,
}) => {
  'cache-end': newest ?? end,
  'seekable-ranges': [
    {'start': start, 'end': end},
  ],
  'idle': idle,
  'eof': eof,
};

int get now => debugMonotonicMicros!;

void pass(Duration time) =>
    debugMonotonicMicros = debugMonotonicMicros! + time.inMicroseconds;

const quarter = Duration(milliseconds: 250);

void main() {
  setUp(() => debugMonotonicMicros = 5000000);
  tearDown(() => debugMonotonicMicros = null);

  // As a playlist from a script that calls it a web page: it is opened once
  // more, as what it is.
  test('a film that is opened again before it plays has its length', () {
    final film = Film()..state.reload(Duration.zero);
    film
      ..state.follow(_entry + 1)
      ..begin(entry: _entry + 1)
      ..comeUp(0)
      ..settle();
    expect(film.current.duration, const Duration(minutes: 10));
  });

  // mpv throws away all that it has read of a stream over DASH for another
  // quality, and still names the length it had before.
  group('over DASH, with another quality at once', () {
    const nothing = <String, Object?>{'seekable-ranges': <Object?>[]};
    Film opened({required bool canSeek, double? length}) {
      final film = Film()
        ..begin(
          facts: {
            'duration': length ?? 4.0,
            'file-format': 'dash',
            'seekable': canSeek,
            'demuxer-cache-state': cache(4),
          },
        )
        ..tell(const MpvPlaybackRestart())
        ..change('core-idle', false)
        ..look(0, {'duration': length ?? 12.0, 'demuxer-cache-state': nothing})
        ..settle();
      return film;
    }

    void goOn(Film film, {double? length}) {
      for (final time in [12.0, 12.4]) {
        pass(const Duration(milliseconds: 400));
        film
          ..look(time, {
            'duration': length ?? 16.0,
            'demuxer-cache-state': cache(16, start: 12),
          })
          ..settle();
      }
    }

    test('a channel stays one', () {
      final film = opened(canSeek: false);
      // The viewer is told once there is something to go back in.
      expect(film.state.isLive, isTrue);
      expect(film.current.duration, Duration.zero);
      goOn(film);
      expect(film.current.isLive, isTrue);
      expect(film.current.duration, Duration.zero);
    });

    // The engine sends mpv nowhere in it, not even for that first quality.
    test('a channel is one before its picture is there', () {
      final facts = {'file-format': 'dash', 'duration': 4.0};
      for (final canSeek in [true, false]) {
        final film = Film()..begin(facts: {...facts, 'seekable': canSeek});
        expect(film.state.isOpenEnded, !canSeek);
        expect(film.state.isLive, !canSeek);
      }
    });

    // Nobody knew that it is a channel, so it was to begin as a film does.
    test('a channel begins at its edge, whatever it was told', () {
      for (final start in [Duration.zero, const Duration(minutes: 9), null]) {
        final film = Film(start: start)
          ..begin(
            facts: {
              'file-format': 'dash',
              'duration': 4.0,
              'seekable': false,
              'demuxer-cache-state': cache(4),
            },
          )
          ..comeUp(0.2)
          ..settle();
        expect(film.current.isLive, isTrue);
        expect(film.current.atLiveEdge, isTrue, reason: '$start');
        expect(film.current.liveOffset, Duration.zero);
        expect(film.position, closeTo(0.2, 0.1));
      }
    });

    // That says it can go anywhere in a channel. So it takes a moment.
    test('a channel stays one on a libmpv of the system', () {
      final film = opened(canSeek: true);
      expect(film.current.duration, Duration.zero);
      expect(film.current.isLive, isFalse);
      goOn(film);
      expect(film.current.isLive, isTrue);
      expect(film.current.duration, Duration.zero);
    });

    test('a film stays one, also when the viewer jumps right away', () {
      final film = opened(canSeek: true, length: 600);
      expect(film.current.duration, const Duration(minutes: 10));
      film
        ..seek(const Duration(seconds: 12))
        ..land(12);
      goOn(film, length: 600);
      expect(film.current.isLive, isFalse);
      expect(film.current.duration, const Duration(minutes: 10));
    });
  });

  // The new opening of a playlist without its last line begins to read three
  // parts before the end, and only then goes to the place.
  test('one that is opened again behind its picture has no made-up length', () {
    final film = Film()
      ..begin(
        facts: {
          'duration': 20.0,
          'file-format': 'hls',
          'demuxer-cache-state': cache(20),
        },
      )
      ..comeUp(0)
      ..settle()
      ..state.reload(const Duration(seconds: 60));
    film
      ..state.follow(_entry + 1)
      ..begin(
        entry: _entry + 1,
        facts: {
          'duration': 120.0,
          'file-format': 'hls',
          'demuxer-cache-state': cache(62, start: 60),
        },
      )
      ..comeUp(60)
      ..settle();
    expect(film.current.duration, Duration.zero);
  });

  // It goes nowhere in a stream that it can't seek in.
  test('a seek that mpv never begins holds the time for two seconds', () {
    final film = Film.playing(time: 100)..state.drop(now: now);
    pass(const Duration(seconds: 1));
    film
      ..look(101)
      ..settle();
    expect(film.reading.time, 100);
    pass(const Duration(seconds: 1));
    film
      ..settle()
      ..look(102)
      ..settle();
    expect(film.reading.time, 102);
    expect(film.position, closeTo(102, 0.1));
  });

  group('while it opens', () {
    test('a loaded file is still opening until the first picture', () {
      final film = Film()..begin();
      expect(film.settle().state, PlaybackState.opening);

      film.tell(const MpvPlaybackRestart());
      // The picture is there, but nobody has looked since.
      expect(film.settle().state, PlaybackState.opening);

      film.look(0);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('a look asked for before the picture says nothing of it', () {
      final film = Film()..begin();
      final early = film.state.askLook();
      film.tell(const MpvPlaybackRestart());
      expect(film.state.wantsLook, isTrue);
      film.state.look(early, {'time-pos': 0.0}, at: now);
      expect(film.settle().state, PlaybackState.opening);
    });

    test('a picture that comes before the file\'s values are read waits', () {
      final film = Film()
        ..tell(const MpvStartFile(_entry))
        ..tell(const MpvFileLoaded())
        ..comeUp(0);
      expect(film.settle().state, PlaybackState.opening);
      film.state.know(film.state.file, {'duration': 600.0});
      expect(film.settle().state, PlaybackState.ready);
      expect(film.current.duration, const Duration(minutes: 10));
    });

    test('the first picture is ready, and its first buffer fills after it', () {
      final film = Film()
        ..begin()
        ..tell(const MpvPlaybackRestart())
        ..look(0, {'paused-for-cache': true});
      expect(film.settle().state, PlaybackState.ready);
      expect(film.current.clock.playing, isFalse);
      expect(film.settle().state, PlaybackState.buffering);
      film.change('paused-for-cache', false);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('a start is held until the first picture', () {
      const start = Duration(minutes: 5);
      final film = Film(start: start)
        ..begin()
        ..look(0);
      expect(film.settle().clock.now, start);
      expect(film.current.state, PlaybackState.opening);

      film.comeUp(299.5);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 299.5);
    });

    test('nothing new is the same snapshot', () {
      final film = Film(start: const Duration(minutes: 5));
      final opening = film.current;
      pass(quarter);
      expect(film.settle(), opening);
    });

    test('it can be seeked in as soon as mpv has loaded it', () {
      final film = Film();
      expect(film.settle().isSeekable, isFalse);
      film.begin();
      expect(film.settle().isSeekable, isTrue);
      expect(film.current.state, PlaybackState.opening);
    });

    test('so can a film in parts, with the last line of its playlist and '
        'without', () {
      for (final isWhole in [true, false]) {
        final film = Film()
          ..begin(
            facts: {
              'file-format': 'hls',
              PlaylistFacts.property:
                  'index=0 first=1 parts=100 length=600.000 target=6.000 '
                  'ends=${isWhole ? 1 : 0} dropped=0 left=97 fetches=1',
            },
          );
        expect(film.settle().state, PlaybackState.opening);
        expect(film.current.isSeekable, isTrue);
        // Without that line there is only what it has by now, up to its last part.
        expect(
          film.current.seekableEnd,
          isWhole ? isNull : const Duration(seconds: 594),
        );
      }
    });

    test('what mpv says of another file is dropped', () {
      final film = Film()
        ..tell(const MpvStartFile(7))
        ..tell(const MpvFileLoaded())
        ..state.know(Film().state.file, {'duration': 9.0})
        ..tell(const MpvPlaybackRestart())
        ..look(5);
      expect(film.state.isLoaded, isFalse);
      expect(film.settle().state, PlaybackState.opening);

      film.tell(
        const MpvEndFile(
          entryId: 7,
          reason: MpvEndFileReason.error,
          error: MpvError.loadingFailed,
        ),
      );
      expect(film.settle().state, PlaybackState.opening);
    });

    test('is loaded once mpv says so, not when it says something else', () {
      final film = Film()
        ..tell(const MpvSettled())
        ..tell(const MpvStartFile(_entry))
        ..tell(const MpvSettled());
      expect(film.state.isOpen, isTrue);
      expect(film.state.isLoaded, isFalse);
      film.tell(const MpvFileLoaded());
      expect(film.state.isLoaded, isTrue);
    });

    test('an address that is a list goes on with what is in it', () {
      final film = Film()
        ..tell(const MpvStartFile(_entry))
        ..tell(
          const MpvEndFile(
            entryId: _entry,
            reason: MpvEndFileReason.redirect,
            replacedBy: 2,
          ),
        );
      expect(film.settle().state, PlaybackState.opening);
      film
        ..begin(entry: 2)
        ..comeUp(0);
      expect(film.settle().state, PlaybackState.ready);
    });
  });

  group('while it plays', () {
    test('the clock goes on from the last look', () {
      final film = Film.playing(time: 10);
      expect(film.current.clock.playing, isTrue);
      expect(film.position, 10);
      pass(quarter);
      expect(film.position, 10.25);

      film.look(10.2);
      expect(film.settle().clock.anchor, const Duration(milliseconds: 10200));
      expect(film.current.clock.anchorMicros, now);
    });

    test('a pause stops the clock where the film is by then', () {
      final film = Film.playing(time: 10);
      pass(quarter);
      film.change('pause', true);
      expect(film.settle().paused, isTrue);
      expect(film.current.clock.playing, isFalse);
      expect(film.current.clock.anchor, const Duration(milliseconds: 10250));
      expect(film.current.state, PlaybackState.ready);
    });

    test('a film that stands still says nothing', () {
      final film = Film.playing(time: 10)
        ..change('pause', true)
        ..look(10)
        ..settle();
      final still = film.current;
      pass(quarter);
      film.look(10);
      expect(film.settle(), still);
    });

    test('behind a pause the clock goes on from where it stood', () {
      final film = Film.playing(time: 10)
        ..change('pause', true)
        ..change('core-idle', true)
        ..settle();
      // While nothing changes nobody looks for long.
      for (var i = 0; i < 2; i++) {
        pass(quarter);
        film
          ..look(10.02)
          ..settle();
      }
      pass(const Duration(minutes: 1));
      film
        ..change('pause', false)
        ..change('core-idle', false);
      expect(film.settle().clock.playing, isTrue);
      expect(film.position, 10.02);
      pass(quarter);
      expect(film.position, 10.27);
    });

    test('the clock stands while mpv does', () {
      final film = Film.playing(time: 10)..change('core-idle', true);
      expect(film.settle().clock.playing, isFalse);
      expect(film.current.state, PlaybackState.ready);
      expect(film.current.paused, isFalse);
    });

    test('another speed counts from where the film is by then', () {
      final film = Film.playing(time: 10);
      pass(quarter);
      film.change('speed', 2.0);
      expect(film.settle().clock.rate, 2);
      pass(quarter);
      expect(film.position, 10.75);
    });

    test('a film that waits for data is buffering, and its clock stands', () {
      final film = Film.playing(time: 10)..change('paused-for-cache', true);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.current.clock.playing, isFalse);
      film.change('paused-for-cache', false);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('a wait that mpv passes over in silence ends with the next look', () {
      final film = Film.playing(time: 10)..change('paused-for-cache', true);
      expect(film.settle().state, PlaybackState.buffering);
      film.look(10);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('a picture that stands while the sound plays on is no leap', () {
      final film = Film.playing(time: 9);
      for (var i = 0; i < 48; i++) {
        pass(quarter);
        film.look(9);
      }
      pass(quarter);
      film.look(21.25);
      expect(film.settle().clock.now, const Duration(milliseconds: 21250));
      expect(film.state.timeOf(const Duration(seconds: 25)), 25);
    });

    test('a number without an end, or that is none, says nothing', () {
      final film = Film.playing(time: 10)
        ..look(double.nan, {
          'duration': double.infinity,
          'demuxer-cache-state': cache(double.infinity),
        });
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 10);
      expect(film.current.duration, Duration.zero);
      expect(film.current.buffered, const Duration(seconds: 10));
    });

    test('its position never passes its end', () {
      final film = Film.playing(time: 599)..look(600.2);
      expect(film.settle().clock.anchor, const Duration(minutes: 10));
      // A pause between two looks stops the clock where it is by then.
      pass(quarter);
      film.change('pause', true);
      expect(film.settle().clock.now, const Duration(minutes: 10));
    });

    test('a place beyond its end shows as its end once that is known', () {
      final film = Film()
        ..begin(facts: {'demuxer-cache-state': cache(600, eof: true)})
        ..askSeek(const Duration(minutes: 11));
      expect(film.settle().clock.now, const Duration(minutes: 11));
      film.comeUp(0);
      expect(film.settle().duration, const Duration(minutes: 10));
      expect(film.current.clock.now, const Duration(minutes: 10));
    });

    test('the volume is a fraction', () {
      final film = Film.playing()..change('volume', 57.0);
      expect(film.settle().volume, 0.57);
    });

    test('what is there of it ends where the buffer does, or the film', () {
      final film = Film.playing(time: 10);
      expect(film.current.buffered, const Duration(seconds: 20));
      film.look(10, {'demuxer-cache-state': cache(700)});
      expect(film.settle().buffered, const Duration(minutes: 10));
    });

    test('what is there of it begins where mpv still holds it', () {
      final film = Film.playing(
        time: 100,
        facts: {
          'demuxer-cache-state': {
            'cache-end': 150.0,
            'seekable-ranges': [
              {'start': 70.0, 'end': 150.0},
              {'start': 0.0, 'end': 40.0},
            ],
          },
        },
      );
      expect(film.current.bufferedFrom, const Duration(seconds: 70));
      expect(film.current.buffered, const Duration(seconds: 150));
    });

    test('nothing of it is held any more once it is opened again', () {
      final film = Film.playing(
        time: 100,
        facts: {
          'demuxer-cache-state': {
            'cache-end': 150.0,
            'seekable-ranges': [
              {'start': 70.0, 'end': 150.0},
            ],
          },
        },
      );
      film.state.reload(const Duration(seconds: 100));
      expect(film.settle().bufferedFrom, const Duration(seconds: 100));
    });

    test('mpv may hold nothing to go back in, or not say so', () {
      final film = Film.playing(time: 100);
      expect(film.current.buffered, const Duration(seconds: 100));
      expect(film.current.bufferedFrom, isNull);
      film.look(100, {'demuxer-cache-state': null});
      expect(film.settle().bufferedFrom, isNull);
    });

    test('a rotated video swaps its sides', () {
      const upright = {'video-params/dw': 1920, 'video-params/dh': 1080};
      final film = Film.playing(facts: upright);
      expect(film.current.videoWidth, 1920);
      expect(film.current.videoHeight, 1080);

      final turned = Film.playing(
        facts: {...upright, 'video-params/rotate': 270},
      );
      expect(turned.current.videoWidth, 1080);
      expect(turned.current.videoHeight, 1920);
    });

    test('its decoders are known once there is a picture', () {
      final facts = {
        'hwdec-current': 'd3d11va',
        'track-list': [
          {'type': 'video', 'selected': true, 'decoder': 'hevc'},
          {'type': 'audio', 'selected': true, 'decoder': 'aac'},
          {'type': 'audio', 'selected': false},
          {'type': 'sub', 'selected': true, 'decoder': 'ass'},
        ],
      };
      final film = Film()..begin(facts: facts);
      expect(film.state.decoders, isEmpty);
      film
        ..comeUp(0)
        ..settle();
      expect(film.state.decoders, const [
        DecoderSelected(type: TrackType.video, name: 'hevc', hardware: true),
        DecoderSelected(type: TrackType.audio, name: 'aac', hardware: false),
      ]);

      film.change('hwdec-current', 'no');
      expect(film.state.decoders.first.hardware, isFalse);
    });
  });

  group('paused', () {
    test('is what the viewer wants until mpv has it', () {
      final film = Film()
        // As the film before this one left it.
        ..change('pause', true)
        ..begin()
        ..comeUp(0);
      expect(film.settle().paused, isFalse);

      film.state.pauseWish = null;
      expect(film.settle().paused, isTrue);
    });
  });

  group('a seek', () {
    const target = Duration(minutes: 5);

    test('shows its target until it has landed', () {
      final film = Film.playing(time: 10)..seek(target);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.current.clock.now, target);

      // Meanwhile mpv still plays on at the old place.
      pass(quarter);
      film.look(10.25);
      expect(film.settle().clock.now, target);

      film.tell(const MpvSeek());
      expect(film.settle().state, PlaybackState.buffering);
      film
        ..tell(const MpvPlaybackRestart())
        ..look(300.5);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 300.5);
    });

    test('has not landed before somebody has looked', () {
      final film = Film.playing(time: 10)..seek(target);
      final early = film.state.askLook();
      film
        ..tell(const MpvSeek())
        ..tell(const MpvPlaybackRestart())
        ..state.look(early, {'time-pos': 10.0}, at: now);
      expect(film.settle().clock.now, target);
      expect(film.state.wantsLook, isTrue);
    });

    test('is not ended by the landing of an earlier one', () {
      const second = Duration(minutes: 7);
      final film = Film.playing(time: 10)
        ..seek(target)
        ..tell(const MpvSeek())
        ..seek(second)
        // The first one lands behind the answer to the second.
        ..tell(const MpvPlaybackRestart())
        ..look(300);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.current.clock.now, second);

      film.land(420);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 420);
    });

    test('is not begun by an earlier one', () {
      const second = Duration(minutes: 7);
      final film = Film.playing(time: 10)
        ..seek(target)
        ..askSeek(second)
        ..land(300);
      expect(film.settle().clock.now, second);
      expect(film.current.state, PlaybackState.buffering);
    });

    test('that mpv refuses ends where the film is', () {
      final film = Film.playing(time: 10)..askSeek(target);
      pass(quarter);
      film.state.seekAnswered(isDone: false, now: now);
      expect(film.settle().clock.now, target);
      expect(film.state.wantsLook, isTrue);
      film.look(10.25);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 10.25);
    });

    test('that mpv drops without a word ends where the film is', () {
      final film = Film.playing(time: 10)..seek(target);
      pass(const Duration(milliseconds: 900));
      film.look(10.9);
      expect(film.settle().clock.now, target);
      expect(film.state.wantsLook, isFalse);

      pass(const Duration(milliseconds: 100));
      expect(film.settle().clock.now, target);
      expect(film.state.wantsLook, isTrue);
      film.look(11);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 11);
    });

    test('that mpv is slow to begin with is not dropped', () {
      final film = Film.playing(time: 10)
        ..seek(target)
        ..change('seeking', true);
      pass(const Duration(seconds: 3));
      film.settle();
      expect(film.state.wantsLook, isFalse);
      expect(film.current.clock.now, target);
    });

    test('to the very end lands there', () {
      final film = Film.playing(time: 10)
        ..seek(const Duration(seconds: 599))
        ..tell(const MpvSeek())
        ..change('eof-reached', true);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.state.wantsLook, isTrue);
      film.look(599.9, {'eof-reached': true});
      expect(film.settle().state, PlaybackState.ended);
      expect(film.position, 599.9);
    });

    test('before the first picture mpv holds, or behind the last, is in the '
        'buffer if the film begins or ends there', () {
      for (final (to, name) in [(0, 'bof-cached'), (600, 'eof-cached')]) {
        for (final isThere in [true, false]) {
          final film = Film.playing(time: 300)
            ..look(300, {
              'demuxer-cache-state': {
                ...cache(599.9, start: 0.04),
                name: isThere,
              },
            })
            ..seek(Duration(seconds: to));
          expect(film.reading.wasHeld, isThere, reason: '$name $isThere');
        }
      }
    });

    test('that lands where data is missing waits there', () {
      final film = Film.playing(time: 10)
        ..seek(target)
        ..tell(const MpvSeek())
        ..tell(const MpvPlaybackRestart())
        ..look(300, {'paused-for-cache': true});
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.position, 300);
      film.look(300);
      expect(film.settle().state, PlaybackState.ready);
    });

    test(
      'that lands short of it, at the end of what is there, is not there',
      () {
        final film = Film.playing(time: 100)
          ..seek(const Duration(seconds: 400))
          ..land(120)
          ..look(120, {'eof-reached': true});
        film.state.settle(film.current, now);
        expect(film.reading.isAtEnd, isTrue);
        expect(film.reading.position, const Duration(seconds: 400));
        expect(
          film.state.reload(film.reading.position),
          const Duration(seconds: 400),
        );

        // One that ends a moment before it has landed.
        final other = Film.playing(time: 100)
          ..seek(const Duration(seconds: 400))
          ..land(399.5)
          ..look(399.5, {'eof-reached': true});
        other.state.settle(other.current, now);
        expect(other.reading.position, const Duration(milliseconds: 399500));
      },
    );

    test('shows what is there around its target', () {
      final film = Film.playing(time: 10)..seek(const Duration(seconds: 15));
      expect(film.settle().buffered, const Duration(seconds: 20));
      expect(film.current.bufferedFrom, Duration.zero);
      film.seek(target);
      expect(film.settle().buffered, target);
      expect(film.current.bufferedFrom, target);
    });

    test('that mpv makes by itself is buffering', () {
      final film = Film.playing(time: 10)..change('seeking', true);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.position, 10);
      film.change('seeking', false);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('that is asked for behind the time', () {
      // Between two answers mpv may begin anew. The other way round it would say
      // that it doesn't, and then where the last seek went.
      const asked = MpvState.askedOften;
      expect(asked.indexOf('seeking'), asked.indexOf('time-pos') + 1);
    });

    test('says where mpv went last, while that begins anew behind a hole', () {
      final film = Film.playing(time: 71.5);
      pass(quarter);
      film
        ..change('core-idle', true)
        ..look(60, {'seeking': true});
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, closeTo(71.6, 0.2));
      film
        ..tell(const MpvPlaybackRestart())
        ..change('core-idle', false);
      pass(quarter);
      film.look(80, {'seeking': false});
      film.settle();
      expect(film.position, 80);
      expect(film.state.timeOf(const Duration(seconds: 90)), 90);
    });

    test('goes to a tenth of a second before the end at most', () {
      final film = Film.playing();
      Duration reach(Duration position) =>
          MpvState.reachable(film.current, position);
      expect(reach(target), target);
      expect(
        reach(const Duration(hours: 1)),
        const Duration(minutes: 9, milliseconds: 59900),
      );
      expect(reach(const Duration(seconds: -4)), Duration.zero);
    });

    test('goes anywhere while nobody knows where the end is', () {
      const far = Duration(hours: 1);
      expect(MpvState.reachable(PlayerSnapshot.idle, far), far);
    });

    test('in a live stream keeps away from the ends of its window', () {
      PlayerSnapshot window(int start, int end) => PlayerSnapshot(
        isLive: true,
        seekableStart: Duration(seconds: start),
        seekableEnd: Duration(seconds: end),
      );
      int reach(PlayerSnapshot current, int position) =>
          MpvState.reachable(current, Duration(seconds: position)).inSeconds;
      expect(reach(window(100, 160), 0), 103);
      expect(reach(window(100, 160), 130), 130);
      expect(reach(window(100, 160), 200), 157);
      expect(reach(window(100, 104), 200), 102);
    });
  });

  group('a reading', () {
    test('holds what mpv has only once somebody has looked there', () {
      final film = Film.playing(time: 10);
      expect(film.reading.bufferEnd, 20);
      expect(film.reading.stands, isFalse);
      final before = film.reading;

      film.seek(const Duration(seconds: 300));
      expect(film.reading.place, greaterThan(before.place));
      expect(film.reading.file, before.file);
      expect(film.reading.wasHeld, isFalse);
      expect(film.reading.time, 300);
      expect(film.reading.stands, isTrue);
      // This one is still about the old place.
      film.look(10.25);
      expect(film.reading.asked, isNull);
      expect(film.reading.bufferEnd, isNull);
      film
        ..tell(const MpvSeek())
        ..look(300, {'demuxer-cache-state': cache(302, start: 299)});
      expect(film.reading.bufferEnd, 302);
      expect(film.reading.asked, greaterThan(before.asked!));

      film
        ..land(300)
        ..settle()
        ..seek(const Duration(seconds: 301));
      expect(film.reading.wasHeld, isTrue);
    });

    test('of a look is younger than what was told before it, and older than '
        'what comes behind', () {
      final film = Film.playing(time: 10);
      final (first, told) = (film.reading.asked!, film.state.count);
      final look = film.state.askLook();
      film.change('core-idle', true);
      film.state.look(look, {'time-pos': 10.5}, at: now);
      expect(film.reading.asked, greaterThan(first));
      expect(film.reading.asked, greaterThan(told));
      expect(film.reading.asked, lessThan(film.state.count));
    });

    test('of another file knows nothing yet', () {
      final film = Film.playing(time: 10)
        ..state.reload(const Duration(seconds: 10));
      final reading = film.reading;
      expect(reading.file, 1);
      expect(reading.asked, isNull);
      expect(reading.isUp, isFalse);
      expect(reading.hasBegun, isFalse);
      expect(reading.stands, isTrue);
      expect(reading.length, const Duration(minutes: 10));
      expect(reading.hasDecoded, isTrue);
    });

    test('says what was never decoded, and what is turned off', () {
      final film = Film.playing(facts: {'audio-params': null});
      expect(film.reading.hasDecoded, isFalse);
      film.change('video-dec-params/w', 1920);
      expect(film.reading.hasDecoded, isTrue);
      Map<String, Object?> track(
        String type, {
        required bool selected,
        bool isCover = false,
      }) => {'type': type, 'selected': selected, 'albumart': isCover};
      film.values['track-list'] = [
        track('video', selected: false, isCover: true),
        track('audio', selected: false),
        track('audio', selected: true),
        track('sub', selected: false),
      ];
      expect(film.reading.missesTrack, isFalse);
      film.values['track-list'] = [
        track('video', selected: true),
        track('audio', selected: false),
      ];
      expect(film.reading.missesTrack, isTrue);
    });

    Film opened({
      Duration? start,
      bool? isLive,
      bool canSeek = false,
      String format = 'mov,mp4,m4a,3gp,3g2,mj2',
    }) =>
        Film(start: start, isLive: isLive)
          ..begin(facts: {'seekable': canSeek, 'file-format': format});

    test('says whether mpv can go to another place of it', () {
      expect(opened(canSeek: true).reading.canSeek, isTrue);
      expect(opened().reading.canSeek, isFalse);
    });

    test('says whether it begins at its start against its will', () {
      const start = Duration(minutes: 5);
      expect(opened(start: start).reading.startsOver, isTrue);
      expect(opened(start: start, canSeek: true).reading.startsOver, isFalse);
      expect(opened(start: start, isLive: true).reading.startsOver, isFalse);
      // It may be a channel in one endless file, unless the source knows better.
      expect(
        opened(start: start, format: 'mpegts').reading.startsOver,
        isFalse,
      );
      expect(
        opened(
          start: start,
          format: 'mpegts',
          isLive: false,
        ).reading.startsOver,
        isTrue,
      );
      expect(opened(start: Duration.zero).reading.startsOver, isFalse);
      expect(opened().reading.startsOver, isFalse);
      // Nobody has asked mpv yet.
      expect(Film(start: start).reading.startsOver, isFalse);
    });

    test('nor does it, once it has to be opened again in the middle', () {
      const facts = {'seekable': false, 'file-format': 'mkv'};
      final film = Film.playing(time: 100, facts: facts);
      expect(film.reading.startsOver, isFalse);
      film.state.reload(const Duration(seconds: 100));
      expect(film.reading.startsOver, isFalse);
      film.state.follow(_entry + 1);
      film.begin(entry: _entry + 1, facts: facts);
      expect(film.reading.startsOver, isTrue);
    });

    group('of the picture alone', () {
      const picture = {'type': 'video', 'selected': true};
      const sound = {'type': 'audio', 'selected': true};

      // Each kind of track, with how far it is there and what is left of it. All
      // numbers are mpv's own, seen on a real one. [last] is what it handled last.
      FilmReading read(
        double time,
        Map<String, (double end, double left)> tracks, {
        double? end,
        double? last,
        List<Map<String, Object?>> has = const [picture, sound],
      }) =>
          (Film.playing(facts: {'track-list': has})..look(time, {
                'demuxer-cache-state': {
                  'cache-end': ?end,
                  'debug-ts-last': ?last,
                  'ts-per-stream': [
                    for (final MapEntry(:key, value: (end, left))
                        in tracks.entries)
                      {'type': key, 'cache-end': end, 'cache-duration': left},
                  ],
                },
              }))
              .reading;

      test('is on the clock of mpv, like all the rest', () {
        // The film's own clock began 1.4 s earlier, or an hour.
        for (final ahead in [1.4, 3600.0]) {
          final reading = read(
            44.37,
            {'video': (39.96 + ahead, 0), 'audio': (120 + ahead, 74.92)},
            end: 39.96,
            last: 120 + ahead,
          );
          expect(reading.pictureEnd, closeTo(39.96, 1e-6));
          expect(reading.readTo, closeTo(120, 1e-6));
        }
      });

      test('goes on where the sound is the shorter one', () {
        final reading = read(
          101.96,
          {'video': (121.36, 17.36), 'audio': (101.41, 0)},
          end: 100.01,
          last: 121.36,
        );
        expect(reading.bufferEnd, 100.01);
        expect(reading.pictureEnd, closeTo(119.96, 1e-6));
      });

      test('does not go by subtitles that are over', () {
        final reading = read(
          20,
          {'video': (31.4, 10), 'audio': (32.4, 11), 'subtitle': (6.4, 0)},
          end: 30,
          last: 32.4,
        );
        expect(reading.pictureEnd, closeTo(30, 1e-6));
        expect(reading.readTo, closeTo(31, 1e-6));
      });

      test('does not go by captions, which mpv takes out of the picture', () {
        final reading = read(
          45.3,
          {'video': (45.36, 0), 'audio': (121.4, 76)},
          end: 45.36,
          last: 45.36,
        );
        expect(reading.pictureEnd, 45.36);
        expect(reading.readTo, closeTo(121.4, 1e-6));
      });

      test('is missing if mpv tells of none', () {
        final reading = read(
          90.08,
          {'audio': (120, 29.55)},
          end: 120,
          last: 120,
        );
        expect(reading.pictureEnd, isNull);
        expect(reading.lacksPicture, isTrue);
        expect(reading.readTo, 120);
      });

      test('is known of the sound, too', () {
        final reading = read(
          101.96,
          {'video': (121.36, 17.36), 'audio': (101.41, 0)},
          end: 100.01,
          last: 121.36,
        );
        expect(reading.soundEnd, closeTo(100.01, 1e-6));
        expect(reading.lacksSound, isFalse);
        final without = read(
          90.08,
          {'video': (120, 29.55)},
          end: 120,
          last: 120,
        );
        expect(without.soundEnd, isNull);
        expect(without.lacksSound, isTrue);
      });

      test('is nothing where no picture moves', () {
        for (final has in [
          [sound],
          [
            sound,
            {...picture, 'albumart': true, 'image': true},
          ],
          [
            sound,
            {...picture, 'selected': false},
          ],
        ]) {
          final reading = read(
            20,
            {'audio': (50, 30)},
            end: 50,
            last: 50,
            has: has,
          );
          expect(reading.pictureEnd, isNull);
          expect(reading.lacksPicture, isFalse);
          expect(reading.bufferEnd, 50);
        }
      });

      test('says nothing of how far mpv has read if mpv holds nothing', () {
        // Right after a change of quality.
        final reading = read(36.88, const {});
        expect(reading.bufferEnd, isNull);
        expect(reading.readTo, isNull);
      });
    });

    test('says whether there is only a still picture', () {
      final film = Film.playing();
      bool isPicture(List<Map<String, Object?>> tracks) {
        film.values['track-list'] = tracks;
        return film.reading.isPicture;
      }

      const still = {'type': 'video', 'image': true};
      const subtitle = {'type': 'sub', 'image': false};
      const sound = {'type': 'audio', 'image': false};
      expect(isPicture([still, subtitle]), isTrue);
      expect(isPicture([still, sound]), isFalse, reason: 'a song');
      expect(
        isPicture([
          still,
          const {'type': 'video'},
        ]),
        isFalse,
      );
      expect(isPicture([subtitle]), isFalse);
      expect(isPicture([]), isFalse);
    });
  });

  group('a push', () {
    test('does not show, and takes the position along', () {
      final film = Film.playing(time: 18);
      expect(film.settle().clock.playing, isTrue);
      film
        ..state.push(24, now: now)
        ..tell(const MpvSeek())
        ..change('seeking', true)
        ..change('core-idle', true);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.current.clock.playing, isTrue);
      expect(film.reading.stands, isFalse);
      film
        ..change('seeking', false)
        ..change('core-idle', false)
        ..tell(const MpvPlaybackRestart())
        ..look(24.1);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, closeTo(24.1, 1e-6));
      // The next one is somebody else's.
      film.change('seeking', true);
      expect(film.settle().state, PlaybackState.buffering);
    });

    test('that does not land shows after two seconds', () {
      final film = Film.playing(time: 18)
        ..state.push(24, now: now)
        ..tell(const MpvSeek())
        ..change('seeking', true);
      pass(const Duration(milliseconds: 1900));
      expect(film.settle().state, PlaybackState.ready);
      pass(const Duration(milliseconds: 100));
      expect(film.settle().state, PlaybackState.buffering);
    });
  });

  group('the end', () {
    /// mpv has played a film to its end.
    Film ended() => Film.playing(time: 599)
      ..change('eof-reached', true)
      ..look(599.9, {'eof-reached': true})
      ..settle();

    test('shows only once somebody has looked', () {
      final film = Film.playing(time: 599)..change('eof-reached', true);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.state.wantsLook, isTrue);
      film.look(599.9, {'eof-reached': true});
      expect(film.settle().state, PlaybackState.ended);
      expect(film.current.clock.playing, isFalse);
      expect(film.current.isSeekable, isTrue);
    });

    test('stays when mpv closes the file behind it', () {
      final film = ended()
        ..tell(const MpvEndFile(entryId: _entry, reason: MpvEndFileReason.eof))
        ..change('duration', null)
        ..change('seekable', null);
      expect(film.settle().state, PlaybackState.ended);
      expect(film.current.duration, const Duration(minutes: 10));
      expect(film.current.isSeekable, isFalse);
    });

    test('that comes only with the file\'s own is one too', () {
      final film = Film.playing(time: 599)
        ..tell(const MpvEndFile(entryId: _entry, reason: MpvEndFileReason.eof));
      expect(film.settle().state, PlaybackState.ended);
    });

    // Advertisements in it have clocks of their own.
    test('of a film in parts is at its length', () {
      final film = Film.playing(time: 558, facts: {'file-format': 'hls'})
        ..settle();
      pass(quarter);
      film
        ..look(558.25)
        ..settle()
        ..change('eof-reached', true)
        ..look(560, {'eof-reached': true});
      expect(film.settle().state, PlaybackState.ended);
      expect(film.position, 600);
      // A setting that changes has mpv look at its last picture again.
      pass(quarter);
      film.look(560, {'eof-reached': true});
      final end = film.current;
      expect(film.settle(), end);

      film.seek(const Duration(minutes: 1));
      expect(film.settle().state, PlaybackState.buffering);
      film.land(60);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 60);
    });

    // mpv adds what the clock of an advertisement is ahead by.
    test('of a film in parts is where its list says', () {
      final film = Film.playing(time: 20, facts: {'file-format': 'hls'})
        ..change('duration', 706.0)
        ..comeUp(700);
      expect(film.settle().duration, const Duration(minutes: 10));
      // Nor is the film at its end there: it goes on from where it was.
      expect(film.position, 20);
      expect(film.reading.position, const Duration(seconds: 20));
      pass(quarter);
      film.look(700.25);
      expect(film.settle().clock.now, const Duration(milliseconds: 20250));
      film
        ..comeUp(558)
        ..settle()
        ..change('eof-reached', true)
        ..look(560, {'eof-reached': true});
      expect(film.settle().state, PlaybackState.ended);
      expect(film.position, 600);
    });

    test('of a film whose list is not complete comes with it', () {
      final film = Film.playing(
        duration: 21,
        isLive: false,
        facts: {'file-format': 'hls', 'demuxer-cache-state': cache(20)},
      )..look(15, {'duration': 41.0, 'demuxer-cache-state': cache(40)});
      expect(film.settle().duration, const Duration(seconds: 41));
    });

    test('is over with a seek away from it, and is no second end', () {
      final film = ended()
        ..seek(const Duration(minutes: 1))
        ..tell(const MpvSeek())
        // An older change that mpv was still to tell.
        ..change('eof-reached', true);
      expect(film.settle().state, PlaybackState.buffering);
      film.look(60);
      expect(film.settle().state, PlaybackState.buffering);
      film
        ..tell(const MpvPlaybackRestart())
        ..look(60);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 60);
    });

    test('comes again when the film gets there again', () {
      final film = ended()
        ..seek(const Duration(minutes: 9))
        ..land(540)
        ..settle()
        ..change('eof-reached', true)
        ..look(599.9, {'eof-reached': true});
      expect(film.settle().state, PlaybackState.ended);
    });
  });

  group('a failure', () {
    test('leaves what was known of the film, and nothing to seek in', () {
      final film = Film.playing(time: 10)
        ..tell(
          const MpvEndFile(
            entryId: _entry,
            reason: MpvEndFileReason.error,
            error: MpvError.loadingFailed,
          ),
        )
        ..change('duration', null);
      pass(quarter);
      expect(film.settle().state, PlaybackState.failed);
      expect(film.current.duration, const Duration(minutes: 10));
      expect(film.current.isSeekable, isFalse);
      expect(film.current.clock.playing, isFalse);
      expect(film.position, 10.25);
    });
  });

  group('opened again', () {
    const place = Duration(minutes: 2);

    test('it keeps what is known of it, and shows where it goes on', () {
      final film = Film.playing(time: 10);
      expect(film.state.reload(place), place);
      film.state.follow(2);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.current.clock.now, place);
      expect(film.current.duration, const Duration(minutes: 10));
      expect(film.current.isSeekable, isTrue);

      // The old file says goodbye.
      film
        ..tell(const MpvEndFile(entryId: _entry, reason: MpvEndFileReason.stop))
        ..change('duration', null)
        ..look(11);
      expect(film.settle().duration, const Duration(minutes: 10));
      expect(film.current.clock.now, place);

      film
        ..begin(entry: 2)
        ..comeUp(119.9);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 119.9);
    });

    test('it goes where a seek under way goes', () {
      const target = Duration(minutes: 5);
      final film = Film.playing(time: 10)..seek(target);
      expect(film.state.reload(place), target);
      expect(film.settle().clock.now, target);
      // That is no seek any more: the picture ends the wait.
      film
        ..state.follow(2)
        ..begin(entry: 2)
        ..comeUp(300);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('before its first picture it begins as it was to begin', () {
      const start = Duration(minutes: 5);
      final film = Film(start: start)..begin();
      expect(film.state.reload(place), start);
      expect(film.settle().state, PlaybackState.opening);
      expect(film.current.clock.now, start);

      expect(Film(isLive: true).state.reload(place), isNull);
    });

    test('its first picture says nothing while the buffer fills', () {
      final film = Film.playing(time: 10)
        ..state.reload(place)
        ..settle()
        ..state.follow(2)
        ..begin(entry: 2)
        ..tell(const MpvPlaybackRestart())
        ..look(119.9, {'paused-for-cache': true});
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.position, 119.9);
      film.change('paused-for-cache', false);
      expect(film.settle().state, PlaybackState.ready);
    });

    test('its end does not come from the file before', () {
      final film = Film.playing(time: 599)
        ..change('eof-reached', true)
        ..look(599.9, {'eof-reached': true})
        ..settle();
      expect(film.current.state, PlaybackState.ended);
      film.state.reload(place);
      expect(film.settle().state, PlaybackState.buffering);
    });
  });

  group('a live stream', () {
    /// One that is live by its source's word, a few seconds in.
    Film live({double time = 4}) => Film.playing(
      time: time,
      duration: 24,
      isLive: true,
      facts: {'demuxer-cache-state': cache(24)},
    );

    test('has no duration and a window', () {
      final film = live();
      expect(film.current.isLive, isTrue);
      expect(film.current.duration, Duration.zero);
      expect(film.current.isSeekable, isTrue);
      expect(film.current.seekableStart, Duration.zero);
      expect(film.current.seekableEnd, const Duration(seconds: 24));
      expect(film.current.buffered, const Duration(seconds: 24));
      expect(film.current.bufferedFrom, Duration.zero);
      expect(film.current.liveOffset, Duration.zero);
      expect(film.current.atLiveEdge, isTrue);
    });

    test('shows no duration while it may yet be a film', () {
      final film = Film.playing(
        duration: 18,
        facts: {'demuxer-cache-state': cache(18), 'file-format': 'hls'},
      );
      expect(film.current.duration, Duration.zero);
      expect(film.current.isLive, isFalse);
      pass(quarter);
      pass(quarter);
      film.look(0.5);
      expect(film.settle().isLive, isFalse);
      expect(film.current.seekableEnd, const Duration(seconds: 15));
      expect(film.reading.isLive, isTrue, reason: 'it is played as one');

      // One part of two seconds after the other, as fast as time passes.
      for (var i = 3; i <= 300 && !film.current.isLive; i++) {
        pass(quarter);
        final end = 18.0 + i ~/ 8 * 2;
        film
          ..look(i / 4, {'duration': end, 'demuxer-cache-state': cache(end)})
          ..settle();
        expect(film.current.duration, Duration.zero);
      }
      expect(film.current.isLive, isTrue);
      expect(film.current.isSeekable, isTrue);
      expect(
        film.current.seekableEnd,
        greaterThanOrEqualTo(const Duration(seconds: 78)),
      );
    });

    test('is no file that says nothing of its length', () {
      final film = Film.playing(
        duration: 18,
        facts: {'demuxer-cache-state': cache(18), 'file-format': 'mkv'},
      );
      pass(quarter);
      pass(quarter);
      film.look(0.5);
      expect(film.settle().isLive, isFalse);
      expect(film.current.isSeekable, isTrue);
      // What mpv says is what it has read, and grows with that.
      expect(film.current.duration, Duration.zero);
      film.look(1, {'demuxer-cache-state': cache(18, eof: true)});
      expect(film.settle().duration, const Duration(seconds: 18));
    });

    test('without a cache to seek in has no window', () {
      final film = Film.playing(
        isLive: true,
        facts: {
          'demuxer-cache-state': {'cache-end': 9.0},
        },
      );
      expect(film.current.seekableStart, isNull);
      expect(film.current.isSeekable, isFalse);
    });

    test('that comes as one endless file goes back in what is kept of it', () {
      final film = Film.playing(
        time: 30,
        facts: {
          'duration': 32.0,
          'seekable': false,
          'demuxer-cache-state': cache(32),
        },
      );
      // It may be a film whose server doesn't know how large it is.
      expect(film.current.isLive, isFalse);
      expect(film.current.isSeekable, isTrue);
      expect(film.current.duration, Duration.zero);
      expect(film.current.seekableStart, Duration.zero);
      expect(film.current.seekableEnd, const Duration(seconds: 29));
      expect(film.current.liveOffset, isNull);

      for (var i = 1; i <= 260 && !film.current.isLive; i++) {
        pass(quarter);
        final by = i / 4;
        film
          ..look(30 + by, {
            'duration': 32 + by,
            'demuxer-cache-state': cache(32 + by),
          })
          ..settle();
        expect(film.current.isSeekable, isTrue);
      }
      expect(film.current.isLive, isTrue);
      expect(
        film.current.seekableEnd,
        greaterThanOrEqualTo(const Duration(seconds: 92)),
      );
      expect(film.current.atLiveEdge, isTrue);
    });

    test('without the last line of its playlist a film has an end', () {
      final film = Film.playing(
        time: 100,
        facts: {
          'duration': 118.0,
          'demuxer-cache-state': cache(118, start: 100),
          'file-format': 'hls',
        },
      );
      expect(film.current.duration, Duration.zero);
      expect(film.current.isSeekable, isTrue);
      expect(film.current.seekableStart, const Duration(seconds: 100));
      expect(film.current.seekableEnd, const Duration(seconds: 115));
      for (var i = 1; i <= 64; i++) {
        pass(quarter);
        film
          ..look(100 + i / 4)
          ..settle();
        expect(film.current.isLive, isFalse);
      }
      expect(film.current.duration, const Duration(seconds: 118));
      expect(film.current.isSeekable, isTrue);
      expect(film.current.state, PlaybackState.ready);

      // mpv waits for a part that never comes.
      pass(const Duration(seconds: 2));
      film
        ..change('core-idle', true)
        ..look(117.4, {'paused-for-cache': true})
        ..settle();
      expect(film.current.state, PlaybackState.ended);
      expect(film.position, 118);
    });

    test('is not behind while its first buffer fills', () {
      final film = Film(isLive: true)
        ..begin()
        ..tell(const MpvPlaybackRestart())
        ..look(0, {'paused-for-cache': true})
        ..settle();
      pass(const Duration(seconds: 6));
      film
        ..look(0, {'paused-for-cache': true})
        ..settle()
        ..change('core-idle', false)
        ..look(0)
        ..settle();
      pass(const Duration(seconds: 4));
      film.look(4);
      expect(film.settle().liveOffset, Duration.zero);

      // A stall later on does count.
      pass(const Duration(seconds: 3));
      film.look(4, {'paused-for-cache': true});
      expect(film.settle().liveOffset, const Duration(seconds: 3));
    });

    test('that is paused falls behind the edge', () {
      final film = live()
        ..change('pause', true)
        ..settle();
      pass(const Duration(seconds: 10));
      film.look(4);
      expect(film.settle().liveOffset, const Duration(seconds: 10));
      expect(film.current.atLiveEdge, isTrue);
      pass(const Duration(seconds: 1));
      expect(film.settle().liveOffset, const Duration(seconds: 11));
      expect(film.current.atLiveEdge, isFalse);
    });

    test('that is paused is never still', () {
      Film paused({bool? isLive}) => Film.playing(isLive: isLive)
        ..change('pause', true)
        ..look(0, {'demuxer-cache-state': cache(20, idle: true)});
      expect(paused().state.isStill, isTrue);
      expect(paused(isLive: true).state.isStill, isFalse);
    });

    test('counts its positions on when it goes to its edge', () {
      final film = live()
        ..change('pause', true)
        ..settle();
      pass(const Duration(seconds: 30));
      expect(film.state.reload(film.current.clock.now), isNull);
      film.state.follow(2);
      expect(film.settle().state, PlaybackState.buffering);
      expect(film.position, 4);

      pass(const Duration(seconds: 2));
      film
        ..begin(entry: 2, facts: {'demuxer-cache-state': cache(18)})
        ..settle();
      // The window of the new file shows once its place is known.
      expect(film.current.seekableEnd, const Duration(seconds: 24));
      film
        ..comeUp(0.5)
        ..settle();
      expect(film.position, 36);
      expect(film.current.liveOffset, Duration.zero);
      expect(film.current.seekableStart, const Duration(seconds: 36));
      expect(film.current.seekableEnd, const Duration(milliseconds: 53500));
    });

    test('never goes back when it goes to its edge', () {
      // The sound device plays a little faster than the clock goes: 64 seconds in
      // the time of 62. So the viewer is ahead of where the edge should be.
      final film = live();
      pass(const Duration(seconds: 62));
      film
        ..look(68)
        ..settle()
        ..state.reload(film.current.clock.now)
        ..state.follow(2)
        ..begin(entry: 2)
        ..comeUp(0);
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 68);
      expect(film.current.liveOffset, Duration.zero);
    });

    test('goes on through a cut, and its window begins anew', () {
      final film = live(time: 40)
        ..look(40, {'demuxer-cache-state': cache(60)})
        ..settle();
      pass(quarter);
      // The newest part is hours ahead already, on the clock of another encoder.
      film.look(40.25, {'demuxer-cache-state': cache(7210)});
      expect(film.settle().seekableEnd, film.current.clock.now);
      expect(film.current.buffered, film.current.clock.now);

      pass(quarter);
      film.look(7200, {'demuxer-cache-state': cache(7210)});
      expect(film.settle().state, PlaybackState.ready);
      expect(film.position, 40.5);
      expect(film.current.seekableStart, const Duration(milliseconds: 40500));
      expect(film.current.seekableEnd, const Duration(milliseconds: 50500));
      expect(film.current.liveOffset, Duration.zero);
    });

    test('goes on through a cut back to zero', () {
      final film = live(time: 3600)
        ..look(3600, {'demuxer-cache-state': cache(3610, start: 3550)})
        ..settle();
      pass(quarter);
      // What is there ends on the old clock, but the newest part is on the new.
      film.look(0, {
        'demuxer-cache-state': cache(3610, start: 3550, newest: 8),
      });
      expect(film.settle().clock.now, const Duration(milliseconds: 3600250));
      expect(film.current.seekableStart, film.current.clock.now);
      expect(film.current.seekableEnd, const Duration(milliseconds: 3608250));
    });

    test('that began at another place does not know its edge', () {
      final film = Film(start: const Duration(seconds: 30), isLive: true)
        ..begin()
        ..comeUp(30);
      expect(film.settle().liveOffset, isNull);
      expect(film.current.atLiveEdge, isFalse);
      expect(film.position, 30);

      pass(const Duration(seconds: 5));
      film
        ..look(35)
        ..settle()
        ..state.reload(film.current.clock.now)
        ..state.follow(2)
        ..begin(entry: 2)
        ..comeUp(0);
      expect(film.settle().liveOffset, Duration.zero);
      expect(film.position, 35);
    });
  });

  test('with nothing open only the volume and the speed are left', () {
    final film = Film.playing(time: 10)
      ..change('volume', 40.0)
      ..change('speed', 1.5);
    expect(
      MpvState.idle(film.current, film.values),
      PlayerSnapshot(
        clock: PlaybackClock.zero.copyWith(rate: 1.5),
        volume: 0.4,
      ),
    );
    // An mpv that has just started hasn't said anything yet.
    expect(
      MpvState.idle(const PlayerSnapshot(volume: 0.7), MpvValues()).volume,
      0.7,
    );
  });
}
