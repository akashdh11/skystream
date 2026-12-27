import 'dart:ui' show Size;

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_mpv/src/engine/mpv_quality.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show BufferBudget;

import 'simulated_film.dart';

/// What a typical film has. The ids say what each quality needs, in Mbit/s.
const typical = [
  Quality(id: '0.8', bitrate: 800000, height: 360),
  Quality(id: '1.6', bitrate: 1600000, height: 480),
  Quality(id: '3', bitrate: 3000000, height: 720),
  Quality(id: '5.5', bitrate: 5500000, height: 1080),
  Quality(id: '8', bitrate: 8000000, height: 1440),
];

/// The least that the app asks for, but in bytes.
const small = BufferBudget(
  maxBytes: 64 << 20,
  minBuffer: Duration(seconds: 8),
  maxBuffer: Duration(seconds: 8),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

/// Only two, far apart.
const apart = [
  Quality(id: '1.2', bitrate: 1200000, height: 480),
  Quality(id: '6', bitrate: 6000000, height: 1080),
];

/// On two servers, of which the second has no 5.5.
const onTwo = [
  Quality(id: '1.6 a', bitrate: 1600000, height: 480, server: 0),
  Quality(id: '3 a', bitrate: 3000000, height: 720, server: 0),
  Quality(id: '5.5 a', bitrate: 5500000, height: 1080, server: 0),
  Quality(id: '1.6 b', bitrate: 1600000, height: 480, server: 1),
  Quality(id: '3 b', bitrate: 3000000, height: 720, server: 1),
];

/// A line known to carry [mbit].
LineSpeed lineOf(double mbit) {
  final line = LineSpeed();
  for (var second = 0; second < 16; second++) {
    line.learn((mbit * 1e6).round());
  }
  return line;
}

/// A film the test tells the controller about. mpv's part in it: it takes the
/// best quality its `hls-bitrate` allows, the first of two alike, and makes every
/// change.
class Film {
  /// Without a [line] nobody knows yet how fast it is.
  Film({
    double? line,
    this.qualities = typical,
    int? maxHeight,
    this.isDash = false,
    this.isLive = false,
    Duration at = const Duration(minutes: 5),
  }) : speed = line == null ? LineSpeed() : lineOf(line) {
    auto = AutoQuality(maxHeight: maxHeight, line: speed);
    open(at: at);
  }

  final List<Quality> qualities;
  final bool isDash;
  final bool isLive;

  /// What the controller knows of the line.
  final LineSpeed speed;
  late final AutoQuality auto;

  /// Whether the viewer is at the edge of a live stream.
  bool isAtEdge = true;

  /// Whether sound and picture come in the same parts.
  bool isInOneList = true;

  /// How many pictures mpv has dropped.
  int? dropped;

  /// What mpv may hold.
  BufferBudget? budget;

  int now = 1000 * 1000000;
  late int openedAt;

  /// The rate the stream was opened with.
  late int startRate;
  late String playing;

  void Function(QualityChange change)? onChange;

  /// The changes since the start, and the second the last one came at.
  final List<String> changes = [];
  double? changedAt;

  Duration _until = Duration.zero;
  double _bytes = 0;
  double _rate = 0;

  /// Goes on for one more look as it went last, but in a pause.
  late void Function() _goesOnPaused;

  void open({Duration at = const Duration(minutes: 5)}) {
    openedAt = now;
    _until = at;
    _bytes = 0;
    startRate = auto.open(now, at: at);
    int rate(Quality quality) => quality.bitrate ?? 0;
    final fitting = qualities.where((it) => rate(it) <= startRate);
    playing = (maxBy(fitting, rate) ?? qualities.first).id;
    make(auto.opened(qualities, playing: playing, isDash: isDash));
  }

  /// [seconds] in which [line] Mbit/s come, with so many seconds [ahead] of the
  /// picture. [rate] is what mpv says of the line, if it says something else.
  /// [pace] seconds of the film come in each, and the first picture shows once it
  /// is loaded up to [awaited].
  void goes(
    double seconds, {
    required double line,
    double? rate,
    double pace = 1,
    Duration? awaited,
    double ahead = 60,
    PictureState picture = PictureState.plays,
    Loading loading = Loading.runs,
  }) {
    _goesOnPaused = () => goes(
      0.25,
      line: line,
      rate: rate,
      ahead: ahead,
      picture: PictureState.paused,
      loading: loading,
    );
    for (var tick = 0; tick < seconds * 4; tick++) {
      now += 250000;
      if (line > 0 && loading == Loading.runs) {
        _until += Duration(milliseconds: (250 * pace).round());
        _bytes += line * 1e6 / 8 / 4;
        _rate = rate ?? line;
      }
      make(
        auto.tick(
          now,
          playing: playing,
          picture: picture,
          buffer: BufferState(
            loading: loading,
            ahead: Duration(milliseconds: (ahead * 1000).round()),
            until: _until,
            bytes: _bytes.round(),
            bytesPerSecond: (_rate * 1e6 / 8).round(),
          ),
          isLive: isLive,
          budget: budget,
          isAtEdge: isAtEdge,
          isInOneList: isInOneList,
          awaited: awaited,
          dropped: dropped,
        ),
      );
    }
  }

  /// [seconds] of a channel whose parts are two seconds long and there within one
  /// look, which then shows a line of so much.
  void airs(double seconds, {required double line}) {
    for (var part = 0; part < seconds / 2; part++) {
      goes(0.25, line: line, pace: 8, ahead: 5);
      goes(1.75, line: 0, ahead: 5);
    }
  }

  /// The picture stops for so long, though the line works.
  void stalls(double seconds, {required double line}) =>
      goes(seconds, line: line, ahead: 0, picture: PictureState.waits);

  /// The viewer, or mpv itself, goes to another place, [by] so much further on.
  void seeks({Duration by = Duration.zero}) {
    make(auto.seeking(now));
    _until += by;
  }

  /// The viewer pauses, and the next look finds that.
  void pauses() => _goesOnPaused();

  /// The server of what plays is lost. Answers whether it goes to another one.
  bool losesServer() {
    final change = auto.serverLost(now);
    make(change);
    return change != null;
  }

  /// The viewer picks a quality, and mpv takes it.
  void picks(String id) => auto.picked(playing = id);
  void givesBack() => make(auto.automatic(now));

  void make(QualityChange? change) {
    if (change == null) return;
    onChange?.call(change);
    playing = change.id;
    changes.add(change.reopen ? '${change.id} reopened' : change.id);
    changedAt = (now - openedAt) / 1e6;
    if (change.reopen) open();
  }
}

void main() {
  group('at the start', () {
    test('it starts at the best quality under seventy percent of the '
        'estimate', () {
      expect(Film(line: 8).startRate, 5600000);
      expect(Film(line: 7.857142).playing, '3');
      expect(Film(line: 7.857143).playing, '5.5');
      expect(Film(line: 100).playing, '8');
      expect(Film(line: 0.5).playing, '0.8');
    });

    test('the first film of all counts on 8 Mbit/s', () {
      expect(
        AutoQuality(line: LineSpeed()).open(0, at: Duration.zero),
        5600000,
      );
    });

    test('the next film starts with what this one showed of the line', () {
      addTearDown(() {
        for (var second = 0; second < 16; second++) {
          LineSpeed.shared.learn(8000000);
        }
      });
      final film = AutoQuality()..open(0, at: Duration.zero);
      film.opened(typical, playing: '5.5', isDash: true);
      for (var tick = 1; tick <= 100; tick++) {
        film.tick(
          tick * 250000,
          playing: '5.5',
          picture: PictureState.plays,
          buffer: BufferState(
            loading: Loading.runs,
            ahead: const Duration(seconds: 60),
            until: Duration(seconds: 60 + tick),
            bytes: tick * 1000,
            bytesPerSecond: 250000,
          ),
          isLive: false,
        );
      }
      expect(AutoQuality().open(0, at: Duration.zero), 1400000);
    });

    test('how fast a film fills its buffer shows the line at once', () {
      final film = Film(line: 8);
      film.goes(2, line: 40, rate: 8);
      film.goes(1, line: 0, loading: Loading.rests);
      expect(film.speed.bitsPerSecond, greaterThan(30000000));
    });

    test('a low rate says nothing at the start of a film in HLS, where every '
        'quality loads', () {
      for (final (at, isDash, learns) in [
        (Duration.zero, false, false),
        (Duration.zero, true, true),
        (const Duration(minutes: 5), false, true),
      ]) {
        final film = Film(line: 8, at: at, isDash: isDash);
        film.goes(20, line: 2);
        expect(film.speed.bitsPerSecond, learns ? 2000000 : 8000000);
      }
    });

    test('what mpv still says of the film before is not counted', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.auto.open(film.now, at: Duration.zero);
      film.goes(1, line: 8);
      film.goes(1, line: 0, loading: Loading.rests);
      expect(film.speed.bitsPerSecond, 8000000);
    });

    test('the height limit holds, and where all are taller the lowest '
        'plays', () {
      final film = Film(line: 100, maxHeight: 720);
      expect(film.changes, ['3'], reason: 'mpv took 8, before any picture');
      film.goes(300, line: 100);
      film.pauses();
      expect(film.changes, ['3']);
      film.open();
      expect(film.startRate, 3000000, reason: 'the second open knows better');

      expect(Film(line: 100, maxHeight: 200).playing, '0.8');
      expect(Film(line: 100, maxHeight: 1079).playing, '3');
      expect(Film(line: 100, maxHeight: 1080).playing, '5.5');
    });

    test('a quality that keeps its height to itself may play', () {
      const qualities = [
        Quality(id: 'small', bitrate: 800000, height: 360),
        Quality(id: 'unknown', bitrate: 3000000),
      ];
      final film = Film(line: 8, qualities: qualities, maxHeight: 720);
      expect(film.playing, 'unknown');
      expect(film.changes, isEmpty);
    });

    test('where the bitrates say nothing, the heights order the '
        'qualities', () {
      for (final (low, middle, high) in <(int?, int?, int?)>[
        (null, null, null),
        (0, 0, 0),
        (2000000, 2000000, 2000000),
        (800000, 0, 5500000),
        (800000, null, 5500000),
      ]) {
        final qualities = [
          Quality(id: '1080', bitrate: high, height: 1080),
          Quality(id: '360', bitrate: low, height: 360),
          Quality(id: '720', bitrate: middle, height: 720),
        ];
        // 1080 counts as 5.8 Mbit/s, 720 as 2.6.
        String playsOn(double line) =>
            Film(line: line, qualities: qualities).playing;
        expect(playsOn(8.4), '1080', reason: '$low, $middle, $high');
        expect(playsOn(8.2), '720', reason: '$low, $middle, $high');
        expect(playsOn(3.6), '360', reason: '$low, $middle, $high');
      }
    });

    test('where nothing orders them, or there is only one, it stays out', () {
      for (final qualities in const [
        [
          Quality(id: 'a', bitrate: 2000000, height: 720),
          Quality(id: 'b', bitrate: 2000000, height: 720),
        ],
        [Quality(id: 'a'), Quality(id: 'b', height: 720)],
        [Quality(id: 'a', bitrate: 8000000, height: 1080)],
      ]) {
        final film = Film(line: 25, qualities: qualities);
        film.stalls(60, line: 0.5);
        film.goes(300, line: 100);
        film
          ..pauses()
          ..seeks();
        expect(film.changes, isEmpty);
        expect(film.speed.bitsPerSecond, 25000000, reason: 'it costs nothing');
      }
      // A film in one file.
      final auto = AutoQuality(line: lineOf(8))..open(0, at: Duration.zero);
      expect(auto.opened(const [], playing: 'v:1', isDash: false), isNull);
      expect(auto.seeking(0), isNull);
    });

    test('of two that are the same, the first plays: the other is the spare '
        'server', () {
      const qualities = [
        Quality(id: 'low', bitrate: 800000, height: 360),
        Quality(id: 'high', bitrate: 3000000, height: 720),
        Quality(id: 'spare low', bitrate: 800000, height: 360),
        Quality(id: 'spare high', bitrate: 3000000, height: 720),
      ];
      final film = Film(line: 1, qualities: qualities);
      film.speed.carried(100000000);
      film.goes(40, line: 100);
      expect(film.changes, ['high']);
      film.stalls(1, line: 100);
      film.goes(1, line: 100);
      film.stalls(11, line: 100);
      expect(film.changes, ['high', 'low']);

      // mpv took the spare one: that is as good.
      final auto = AutoQuality(line: lineOf(8))..open(0, at: Duration.zero);
      expect(
        auto.opened(qualities, playing: 'spare high', isDash: false),
        isNull,
      );
    });

    test('a film without a picture is left alone', () {
      final auto = AutoQuality(line: lineOf(100))..open(0, at: Duration.zero);
      expect(auto.opened(typical, playing: null, isDash: false), isNull);
      expect(auto.seeking(0), isNull);
    });
  });

  group('the largest screen', () {
    /// The tallest quality of [heights] that automatic quality takes on a fast
    /// line, each as wide as [aspect] makes it.
    int? tallest(
      List<int> heights, {
      required List<Size> screens,
      double? aspect = 16 / 9,
      int? maxHeight,
    }) {
      final auto = AutoQuality(maxHeight: maxHeight, line: lineOf(900))
        ..open(0, at: Duration.zero);
      final qualities = [
        for (final height in heights)
          Quality(
            id: '$height',
            bitrate: height * 5000,
            width: aspect == null ? null : (height * aspect).round(),
            height: height,
          ),
      ];
      final to = auto.opened(
        qualities,
        playing: qualities.first.id,
        isDash: false,
        screens: screens,
      );
      return int.parse(to?.id ?? qualities.first.id);
    }

    const fullHd = Size(1920, 1080);
    const wqhd = Size(2560, 1440);
    const uhd = Size(3840, 2160);

    test('takes the smallest quality that covers it', () {
      const all = [480, 720, 1080, 1440, 2160];
      expect(tallest(all, screens: [fullHd]), 1080);
      expect(tallest(all, screens: [wqhd]), 1440);
      expect(tallest(all, screens: [uhd]), 2160);
      expect(tallest(all, screens: [const Size(1920, 1200)]), 1080);
      expect(tallest(all, screens: [const Size(1366, 768)]), 720);
      // Exactly 80 percent.
      expect(tallest(all, screens: [const Size(1600, 900)]), 720);
    });

    test('and one that is larger than the screen where the next covers too '
        'little of it', () {
      const few = [480, 1080, 2160];
      expect(tallest(few, screens: [fullHd]), 1080);
      expect(tallest(few, screens: [wqhd]), 2160);
      expect(tallest([480, 720, 2160], screens: [fullHd]), 2160);
    });

    test('takes the best where none covers it', () {
      expect(tallest([480, 720, 1080], screens: [uhd]), 1080);
    });

    test('counts what a film in cinema format takes of it', () {
      // 1920 x 804 fills the width of the one, and 3840 x 1608 of the other.
      const few = [536, 804, 1608];
      expect(tallest(few, screens: [fullHd], aspect: 2.39), 804);
      expect(tallest(few, screens: [uhd], aspect: 2.39), 1608);
    });

    test('goes by the height where a stream says no more', () {
      const all = [480, 720, 1080, 1440, 2160];
      expect(tallest(all, screens: [wqhd], aspect: null), 1440);
    });

    test('is the one that needs the most, of several', () {
      const all = [480, 720, 1080, 1440, 2160];
      expect(tallest(all, screens: [fullHd, uhd]), 2160);
      expect(tallest(all, screens: [uhd, fullHd]), 2160);
    });

    test('sets no limit when nobody knows of it', () {
      expect(tallest([480, 1080, 2160], screens: []), 2160);
    });

    test('that stands on its side is one that lies', () {
      const all = [480, 720, 1080, 1440, 2160];
      expect(tallest(all, screens: [const Size(1080, 1920)]), 1080);
    });

    test("never goes over the viewer's limit", () {
      const few = [480, 1080, 2160];
      expect(tallest(few, screens: [wqhd], maxHeight: 1080), 1080);
      expect(tallest(few, screens: [fullHd], maxHeight: 720), 480);
    });

    test('leaves every bitrate of that size to the line', () {
      final auto = AutoQuality(line: lineOf(900))..open(0, at: Duration.zero);
      const qualities = [
        Quality(id: 'low', bitrate: 3000000, width: 1920, height: 1080),
        Quality(id: 'high', bitrate: 9000000, width: 1920, height: 1080),
        Quality(id: 'uhd', bitrate: 20000000, width: 3840, height: 2160),
      ];
      final to = auto.opened(
        qualities,
        playing: 'uhd',
        isDash: false,
        screens: [fullHd],
      );
      expect(to?.id, 'high');
    });
  });

  group('when the line is too slow', () {
    test('a low buffer and a low estimate go down once', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.goes(60, line: 2, ahead: 3.75);
      expect(film.changes, ['1.6']);
      // It takes seven to see that the line is too slow.
      expect(film.changedAt, closeTo(60 + 7 + 5, 1));
    });

    test('once the line has been too slow for five seconds', () {
      final film = Film(line: 8);
      film.goes(20, line: 8, ahead: 3);
      film.auto.speed = 2;
      film.goes(5, line: 8, ahead: 3);
      expect(film.changes, isEmpty);
      film.goes(0.25, line: 8, ahead: 3);
      expect(film.changes, hasLength(1));
    });

    test('a buffer that is full is not low, however small', () {
      final film = Film(line: 8);
      for (var second = 0; second < 16; second++) {
        film.speed.learn(2000000);
      }
      film.goes(60, line: 0, ahead: 3, loading: Loading.rests);
      expect(film.changes, isEmpty);
    });

    test('a buffer of four seconds is enough to go on', () {
      final film = Film(line: 8);
      film.goes(120, line: 2, ahead: 4);
      expect(film.changes, isEmpty);
    });

    test('a line that is just fast enough is enough to go on', () {
      final film = Film(line: 8);
      film.goes(120, line: 5.5, ahead: 1);
      expect(film.changes, isEmpty);
    });

    test('it never changes in the first ten seconds', () {
      final film = Film(line: 8);
      film.goes(1, line: 1, ahead: 1);
      film.stalls(3, line: 1);
      film.goes(1, line: 1, ahead: 1);
      film.stalls(3, line: 1);
      expect(film.changes, isEmpty);
      film.goes(5, line: 1, ahead: 1);
      expect(film.changes, hasLength(1));
      expect(film.changedAt, 10);
    });

    test('nor in the first ten after a seek', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.stalls(3, line: 8);
      film.goes(1, line: 8, ahead: 1);
      film.seeks();
      film.goes(1, line: 8, ahead: 1);
      film.stalls(3, line: 8);
      expect(film.changes, isEmpty);
      film.goes(10, line: 8, ahead: 1);
      expect(film.changes, ['3']);
      expect(film.changedAt, 64 + 10);
    });

    test('it goes down again after half a minute at the earliest', () {
      final film = Film(line: 8);
      film.goes(60, line: 1, ahead: 3);
      expect(film.changes, ['1.6', '0.8']);
      final second = film.changedAt!;
      final again = Film(line: 8)..goes(second - 30.25, line: 1, ahead: 3);
      expect(again.changes, isEmpty);
      again.goes(0.25, line: 1, ahead: 3);
      expect(again.changes, ['1.6']);
    });

    test('two stalls in a minute go down', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.stalls(3, line: 8);
      film.goes(56.75, line: 8, ahead: 5);
      expect(film.changes, isEmpty);
      film.stalls(3, line: 8);
      expect(film.changes, ['3'], reason: 'one lower, as 5.5 should do');

      final slower = Film(line: 8);
      slower.goes(60, line: 8);
      for (var second = 0; second < 16; second++) {
        slower.speed.learn(2500000);
      }
      slower.stalls(3, line: 2.5);
      slower.goes(1, line: 2.5, ahead: 5);
      slower.stalls(3, line: 2.5);
      expect(slower.changes, ['1.6'], reason: 'the best that fits');
    });

    test('short stalls count too, once they are over', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.stalls(1, line: 8);
      film.goes(5, line: 8, ahead: 5);
      film.stalls(1, line: 8);
      expect(film.changes, isEmpty);
      film.goes(1, line: 8, ahead: 5);
      expect(film.changes, ['3']);
    });

    test('two stalls in more than a minute stay as they are', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      for (var stall = 0; stall < 5; stall++) {
        film.stalls(3, line: 8);
        film.goes(57.5, line: 8, ahead: 5);
      }
      expect(film.changes, isEmpty);
    });

    test('one stall of ten seconds goes down as well', () {
      final film = Film(line: 8);
      film.goes(60, line: 8);
      film.stalls(10, line: 8);
      expect(film.changes, isEmpty);
      film.stalls(0.5, line: 8);
      expect(film.changes, ['3']);
    });

    test('waiting for the first picture, a seek or a change is no stall', () {
      final film = Film(line: 8);
      film.stalls(30, line: 8);
      film.goes(60, line: 8);
      film.seeks();
      film.stalls(30, line: 8);
      expect(film.changes, isEmpty);
      film.goes(1, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, ['3']);
      film.stalls(60, line: 8);
      expect(film.changes, ['3']);

      final up = Film(line: 1);
      up.speed.carried(32000000);
      up.goes(30.25, line: 32);
      up.stalls(30, line: 32);
      expect(up.changes, ['8']);

      final stalled = Film(line: 8);
      stalled.goes(20, line: 8);
      stalled.stalls(1, line: 8);
      stalled.seeks();
      stalled.stalls(30, line: 8);
      expect(stalled.changes, isEmpty);
    });

    test('nor is a pause', () {
      final film = Film(line: 8);
      film.goes(20, line: 8);
      film.goes(60, line: 8, ahead: 1, picture: PictureState.paused);
      film.stalls(30, line: 8);
      expect(film.changes, isEmpty);
    });

    test('a quality that kept stopping though the line should carry it is '
        'not tried again in this film', () {
      final film = Film(line: 100);
      expect(film.playing, '8');
      film.goes(20, line: 100);
      film.stalls(11, line: 100);
      expect(film.changes, ['5.5']);
      film.goes(3600, line: 100);
      film.pauses();
      film.open();
      expect(film.playing, '5.5');
      expect(film.changes, ['5.5']);
      expect(Film(line: 100).playing, '8', reason: 'the next film');
      film.goes(60, line: 2, ahead: 3);
      expect(film.changes, ['5.5', '0.8'], reason: 'the line counts as before');
    });

    test('but it is if it failed while every other quality loaded beside '
        'it', () {
      final film = Film(line: 8, at: Duration.zero);
      film.goes(20, line: 0.5);
      film.stalls(11, line: 0.5);
      expect(film.changes, ['3']);
      film.speed.carried(100000000);
      film.goes(31, line: 100);
      expect(film.changes, ['3', '8']);
    });

    test('at the lowest quality there is nothing to do, and nothing is held '
        'against it', () {
      final film = Film(line: 1);
      film.goes(20, line: 1, ahead: 1);
      film.stalls(30, line: 1);
      film.goes(20, line: 1, ahead: 1);
      expect(film.changes, isEmpty);
      film.goes(60, line: 100);
      expect(film.changes, ['8']);
    });

    test('at double speed a quality needs twice the line', () {
      final film = Film(line: 8);
      film.goes(20, line: 8, ahead: 3);
      expect(film.changes, isEmpty);
      film.auto.speed = 2;
      film.goes(20, line: 8, ahead: 3);
      expect(film.changes, ['1.6']);
    });
  });

  group('when nothing comes at all', () {
    test('a line that is down is not a slow line', () {
      final film = Film(line: 8);
      film.goes(30, line: 8, ahead: 20);
      film.goes(20, line: 0, ahead: 3);
      film.stalls(60, line: 0);
      // Behind the gap mpv's rate still has the gap in it.
      film.goes(2.75, line: 8, rate: 0.5, ahead: 1);
      film.goes(60, line: 8, ahead: 5);
      expect(film.changes, isEmpty);
      expect(film.speed.bitsPerSecond, 8000000);
    });

    test('a stall that turns out to be an outage does not count', () {
      final film = Film(line: 8);
      film.goes(30, line: 8);
      for (var i = 0; i < 4; i++) {
        film.stalls(2, line: 8);
        film.stalls(20, line: 0);
        film.goes(4, line: 8, ahead: 5);
      }
      expect(film.changes, isEmpty);
    });

    test('no quality is changed for an outage', () {
      final film = Film(line: 8);
      film.goes(30, line: 8);
      film.stalls(1, line: 8);
      film.goes(4, line: 8, ahead: 5);
      film.stalls(1.5, line: 8);
      film.goes(0.25, line: 0, ahead: 3);
      expect(film.changes, ['3'], reason: 'the line works');

      final down = Film(line: 8);
      down.goes(30, line: 8);
      down.stalls(1, line: 8);
      down.goes(2, line: 0, ahead: 5);
      down.stalls(3, line: 0);
      down.goes(30, line: 0, ahead: 3);
      expect(down.changes, isEmpty);

      // It would have changed as soon as the first ten seconds were over.
      final young = Film(line: 8);
      for (var i = 0; i < 2; i++) {
        young.goes(1, line: 8, ahead: 1);
        young.stalls(3, line: 8);
      }
      young.goes(30, line: 0, ahead: 3);
      expect(young.changes, isEmpty);
    });

    test('nor for a better one: what is loaded has to last', () {
      final film = Film(line: 1);
      film.speed.carried(32000000);
      film.goes(28, line: 32);
      film.goes(20, line: 0);
      film.pauses();
      film.goes(20, line: 0, picture: PictureState.paused);
      film.seeks();
      expect(film.changes, isEmpty);
    });
  });

  group('when the line is faster than it needs', () {
    test('on a fast line it goes up straight to the best that fits', () {
      final film = Film(line: 1);
      film.speed.carried(32000000);
      film.goes(30, line: 32, ahead: 10);
      expect(film.changes, isEmpty);
      film.goes(0.25, line: 32, ahead: 10);
      expect(film.changes, ['8']);
      // The change is still in what mpv says of the line.
      film.goes(3, line: 32, rate: 0.5);
      expect(film.speed.bitsPerSecond, 32000000);
    });

    test('on a slower one it waits for a seek or a pause', () {
      for (final hide in [
        (Film film) => film.seeks(),
        (Film film) => film.pauses(),
      ]) {
        final film = Film(line: 4.3);
        expect(film.playing, '3');
        film.goes(600, line: 11.9);
        expect(film.changes, isEmpty);
        hide(film);
        expect(film.changes, ['8']);
        // Once is enough.
        hide(film);
        expect(film.changes, ['8']);
      }
    });

    test('a pause that is on is used as soon as the buffer is healthy', () {
      final film = Film(line: 4.3);
      film.goes(25, line: 11.9);
      film.pauses();
      expect(film.changes, isEmpty);
      film.goes(30, line: 11.9, picture: PictureState.paused);
      expect(film.changes, hasLength(1));
    });

    test('it goes up at once as far as the line is four times as fast, and '
        'the rest of the way later', () {
      final film = Film(line: 1);
      film.speed.carried(12000000);
      film.goes(30.25, line: 12);
      expect(film.changes, ['3']);
      film.goes(119.5, line: 12);
      film.pauses();
      expect(film.changes, ['3'], reason: 'not twice in two minutes');
      film.pauses();
      expect(film.changes, ['3', '8']);

      final slower = Film(line: 1);
      slower.speed.carried(11900000);
      slower.goes(40, line: 11.9);
      expect(slower.changes, ['1.6']);
    });

    test('a buffer that runs low is not healthy', () {
      final film = Film(line: 1);
      film.speed.carried(32000000);
      for (var i = 0; i < 10; i++) {
        film.goes(25, line: 32, ahead: 10);
        film.goes(1, line: 32, ahead: 9.75);
      }
      film.goes(10, line: 32, ahead: 60);
      film.goes(1, line: 32, ahead: 60, picture: PictureState.waits);
      film.goes(29, line: 32, ahead: 60);
      expect(film.changes, isEmpty);
    });

    test('a small buffer is healthy if its reader comes to rest', () {
      // It has to rest again within twenty seconds.
      for (final (between, changes) in [
        (19.75, ['8']),
        (20.0, <String>[]),
      ]) {
        final film = Film(line: 1);
        film.speed.carried(32000000);
        for (var i = 0; i < 3; i++) {
          film.goes(0.25, line: 32, ahead: 5, loading: Loading.rests);
          film.goes(between, line: 32, ahead: 3);
        }
        expect(film.changes, changes);
      }
    });

    test('a seek leaves the buffer to prove itself again', () {
      final film = Film(line: 4.3);
      film.goes(25, line: 11.9);
      film.seeks();
      film.goes(29, line: 11.9);
      film.pauses();
      expect(film.changes, isEmpty);

      final small = Film(line: 4.3);
      small.goes(25, line: 11.9, ahead: 5, loading: Loading.rests);
      small.seeks();
      small.goes(18, line: 11.9, ahead: 5);
      small.goes(13, line: 11.9, ahead: 5, loading: Loading.rests);
      small.pauses();
      expect(small.changes, isEmpty);
    });

    test('a film that is loaded to its end stays as it is', () {
      final film = Film(line: 1);
      film.speed.carried(100000000);
      film.goes(20, line: 100);
      film.goes(60, line: 100, loading: Loading.done);
      film
        ..pauses()
        ..seeks();
      expect(film.changes, isEmpty);

      final low = Film(line: 8);
      for (var i = 0; i < 2; i++) {
        low.goes(1, line: 8, ahead: 1);
        low.stalls(3, line: 8);
      }
      low.goes(20, line: 8, ahead: 3, loading: Loading.done);
      expect(low.changes, isEmpty);
    });
  });

  group('the first film of all, which opened on a guess of the line', () {
    const large = [
      ...typical,
      Quality(id: '16', bitrate: 16000000, height: 2160),
      Quality(id: '30', bitrate: 30000000, height: 4320),
    ];
    // Where its first picture was to come: a channel has no such place.
    const awaited = Duration(minutes: 5, seconds: 1);

    /// The film as it opens over [line]: its picture comes after a second.
    Film opened(double line, {double? known, int? maxHeight}) =>
        Film(line: known, qualities: large, maxHeight: maxHeight)..goes(
          1,
          line: line,
          pace: 8,
          ahead: 5,
          picture: PictureState.waits,
          awaited: awaited,
        );

    test('goes up within its first seconds, as far as the line is four times '
        'as fast', () {
      for (final (line, quality) in [(64.0, '16'), (63.0, '8'), (32.0, '8')]) {
        final film = opened(line);
        expect(film.playing, '5.5');
        film.goes(12, line: line, pace: 4, awaited: awaited);
        expect(film.changes, [quality], reason: '$line');
        expect(film.changedAt, inInclusiveRange(4, 8), reason: '$line');
      }
      final slower = opened(31)..goes(29, line: 31, awaited: awaited);
      expect(slower.changes, isEmpty);
    });

    test('as soon as a load that is over has shown the line', () {
      final film = opened(140)
        ..goes(1, line: 140, pace: 40, awaited: awaited)
        ..goes(2, line: 0, loading: Loading.rests, awaited: awaited);
      expect(film.changes, isEmpty, reason: 'it has played for three seconds');
      film.goes(0.5, line: 0, loading: Loading.rests, awaited: awaited);
      expect(film.changes, ['30']);
    });

    test('does so once, and the rest of the way waits for a seek', () {
      final film = opened(50)..goes(12, line: 50, awaited: awaited);
      expect(film.changes, ['8']);
      film.goes(105, line: 200, awaited: awaited);
      expect(film.changes, ['8'], reason: 'the viewer would see it');
      film.seeks();
      expect(film.changes, ['8', '30']);
    });

    test('where nobody sees it, after a second of play and as far as the line '
        'carries it, and again once that shows more', () {
      final film = opened(24)..auto.goesUnseen = true;
      expect(film.playing, '5.5');
      film.goes(0.75, line: 24, pace: 4, ahead: 8, awaited: awaited);
      expect(film.changes, isEmpty);
      // The line is known after two seconds of loading, and one before them. The
      // first of these brings many servers' burst, and tells too much.
      film.goes(5, line: 24, pace: 4, ahead: 8, awaited: awaited);
      expect(film.changes, ['16']);
      expect(film.changedAt, lessThanOrEqualTo(4));
      film.goes(60, line: 90, pace: 4, awaited: awaited);
      expect(film.changes, ['16', '30']);
      // Not before the buffer is sound, or nearly as full as it gets.
      for (final (budget, ahead, goesUp) in [
        (null, 6.75, false),
        (small, 6.25, false),
        (small, 6.5, true),
      ]) {
        final low = opened(24)
          ..auto.goesUnseen = true
          ..budget = budget
          ..goes(9, line: 24, ahead: ahead, awaited: awaited);
        expect(low.changes, goesUp ? ['16'] : isEmpty, reason: '$ahead');
      }
    });

    test('goes no higher than the viewer lets it', () {
      final film = opened(200, maxHeight: 1440);
      film.goes(12, line: 200, awaited: awaited);
      expect(film.changes, ['8']);
    });

    test('stays as it is where the line was known, or the viewer has '
        'picked', () {
      final known = opened(200, known: 8);
      expect(known.playing, '5.5');
      final picked = opened(200)..picks('3');
      for (final film in [known, picked]) {
        film.goes(29, line: 200, awaited: awaited);
        expect(film.changes, isEmpty);
      }
    });

    test('waits while the picture does, and in the ten seconds after a '
        'seek', () {
      final film = opened(200)
        ..goes(20, line: 200, picture: PictureState.waits, awaited: awaited);
      expect(film.changes, isEmpty);
      film
        ..goes(2, line: 200, awaited: awaited)
        ..seeks();
      final sought = film.now;
      film.goes(9.75, line: 200, awaited: awaited);
      expect(film.changes, isEmpty);
      film.goes(1, line: 200, awaited: awaited);
      expect(film.changes, ['30']);
      expect((film.now - sought) / 1e6, lessThan(11));
    });

    test('is a film: what may be a channel has rules of its own', () {
      final film = opened(200)..goes(20, line: 200);
      expect(film.changes, isEmpty);
    });
  });

  test('a buffer that holds five seconds at most is not short at three', () {
    final film = Film(line: 8)
      ..budget = small.copyWith(maxBuffer: const Duration(seconds: 5))
      ..goes(20, line: 3, ahead: 3);
    expect(film.changes, isEmpty);
    expect((film..goes(10, line: 3, ahead: 2.25)).changes, ['1.6']);
  });

  group('where the old quality plays until the new one is there', () {
    Film unseen({required double line}) =>
        Film(line: line, at: Duration.zero)..auto.goesUnseen = true;

    /// It has begun over a line of two, which is one of [line] by now.
    Film faster(double line) => unseen(line: 2)
      ..goes(30, line: line, ahead: 8)
      ..changes.clear();

    test('it goes up to what the line carries, without a pause', () {
      final film = faster(5);
      expect(film.changes, isEmpty, reason: 'It has no ten seconds ahead.');
      expect((film..goes(4, line: 5, ahead: 11)).changes, isEmpty);
      expect((film..goes(2, line: 5, ahead: 11)).changes, ['3']);
    });

    test('and again when the line gets faster, but not every second', () {
      final film = faster(5)..goes(6, line: 5);
      expect((film..goes(20, line: 20)).changes, ['3']);
      expect((film..goes(20, line: 20)).changes, ['3', '8']);
    });

    test('not in the minute after it had to go down', () {
      final film = Film(line: 8)..auto.goesUnseen = true;
      film
        ..goes(60, line: 8)
        ..goes(20, line: 2, ahead: 3.75);
      expect(film.changes, ['1.6']);
      final downAt = film.changedAt!;
      film.goes(90, line: 20);
      expect(film.changes, ['1.6', '8']);
      expect(film.changedAt! - downAt, closeTo(60, 1));
    });

    test(
      'a small budget never holds ten seconds, and what it can is enough',
      () {
        // It has room for eight seconds, five of the quality that plays, or as many
        // on disk as it likes.
        for (final (budget, ahead, goesUp) in [
          (small, 6.5, true),
          (small, 6.25, false),
          (small.copyWith(maxBytes: 750000), 4.25, true),
          (small.copyWith(maxBytes: 750000), 3.75, false),
          (
            small.copyWith(maxBytes: 750000, diskCacheBytes: 1 << 30),
            4.25,
            false,
          ),
        ]) {
          // Its reader never rests.
          final film = unseen(line: 2)..budget = budget;
          expect(film.playing, '0.8');
          film.goes(30, line: 5, ahead: ahead);
          expect(film.changes, goesUp ? isNotEmpty : isEmpty, reason: '$ahead');
        }
      },
    );

    test('a channel keeps its rules', () {
      final film = Film(line: 2, isLive: true)..auto.goesUnseen = true;
      expect((film..airs(50, line: 5)).changes, isEmpty);
    });
  });

  group('live', () {
    /// One that began on a line of 1 Mbit/s, at its edge.
    Film slowBegun() => Film(line: 1, isLive: true, at: Duration.zero);

    // At its edge a channel has a few seconds, and its reader never rests.
    test('it goes up once as it plays, as far as the line is four times as '
        'fast', () {
      final film = slowBegun()..airs(60, line: 24);
      expect(film.changes, isEmpty);
      film.airs(2, line: 24);
      expect(film.changes, ['5.5']);
      expect(film.playing, '5.5');
      // Never a second time, however fast the line is by then.
      film.airs(600, line: 100);
      expect(film.changes, ['5.5']);
    });

    test('or twice as fast on DASH, which shows its line only while it '
        'opens', () {
      final film = Film(line: 1, isLive: true, isDash: true);
      film.speed.carried(12000000);
      film.goes(59, line: 12, ahead: 5);
      expect(film.changes, isEmpty);
      film.goes(3, line: 12, ahead: 5);
      expect(film.changes, ['5.5 reopened']);
      expect(film.playing, '5.5');
      film.speed.carried(100000000);
      film.goes(600, line: 100, ahead: 5);
      expect(film.changes, ['5.5 reopened']);
    });

    test('where the sound has parts of its own, only the beginning shows the '
        'line', () {
      // A part of the picture waits for one of the sound, and is there at once.
      final film = slowBegun()..isInOneList = false;
      film
        ..goes(4, line: 1, ahead: 5)
        ..goes(1.75, line: 0, ahead: 5)
        ..airs(600, line: 100);
      expect(film.speed.bitsPerSecond, 1000000);
      expect(film.changes, isEmpty);
      expect(film.auto.wantsCloserLooks(film.now), isFalse);

      // Here all five parts of the beginning have come in two seconds.
      final other = slowBegun()..isInOneList = false;
      other
        ..goes(2, line: 12, pace: 5, ahead: 5)
        ..goes(1.75, line: 0, ahead: 5)
        ..airs(54, line: 100);
      expect(other.speed.bitsPerSecond, 12000000);
      expect(other.changes, isEmpty);
      other.airs(6, line: 100);
      expect(other.changes, ['3']);
      other.airs(600, line: 100);
      expect(other.changes, ['3']);
    });

    test('there too, a part that comes slowly holds it back', () {
      // It can only have come later than it seems, never sooner.
      final film = slowBegun()..isInOneList = false;
      film
        ..goes(2, line: 100, pace: 5, ahead: 5)
        ..goes(1.75, line: 0, ahead: 5)
        ..airs(300, line: 2);
      expect(film.speed.bitsPerSecond, 100000000);
      expect(film.changes, isEmpty);
    });

    test('a subtitle that is turned on brings no good seconds back', () {
      final film = slowBegun()
        ..airs(40, line: 2)
        ..airs(10, line: 100)
        ..airs(60, line: 2);
      film.isInOneList = false;
      film.airs(300, line: 2);
      expect(film.changes, isEmpty);
    });

    test('a part that has waited for the subtitle says nothing, though that '
        'is off by then', () {
      final film = slowBegun()..isInOneList = false;
      film
        ..goes(4, line: 1, ahead: 5)
        ..goes(1.75, line: 0, ahead: 5)
        ..goes(0.25, line: 100, pace: 8, ahead: 5);
      film.isInOneList = true;
      film.goes(1.75, line: 0, ahead: 5);
      expect(film.speed.bitsPerSecond, 1000000);
      // The next one does.
      film.airs(2, line: 100);
      expect(film.speed.bitsPerSecond, 100000000);
    });

    test('a step that was called off comes later, one that was made does '
        'not', () {
      for (final (isCalledOff, changes) in [
        (true, ['8', '8']),
        (false, ['8']),
      ]) {
        final film = slowBegun();
        QualityChange? step;
        film.onChange = (change) => step = change;
        film.airs(66, line: 100);
        expect(step?.id, '8');
        if (isCalledOff) {
          film.auto.calledOff(step!);
          film.playing = '0.8';
        }
        film.airs(300, line: 100);
        expect(film.changes, changes);
      }
    });

    test('one that was opened behind its edge stays there', () {
      final film = slowBegun()..open();
      film.isAtEdge = false;
      film.airs(300, line: 100);
      expect(film.changes, isEmpty);
      film.isAtEdge = true;
      film.airs(66, line: 100);
      expect(film.changes, ['8']);
    });

    test('and still goes down after that, but not up again', () {
      final film = slowBegun()..airs(66, line: 100);
      expect(film.changes, ['8']);
      film.stalls(30, line: 1);
      expect(film.changes, hasLength(2));
      film.airs(600, line: 100);
      expect(film.changes, hasLength(2));
    });

    test('a few good seconds are no reason, though the line is known for '
        'them', () {
      final film = slowBegun()
        ..airs(40, line: 2)
        ..airs(10, line: 100);
      expect(film.speed.bitsPerSecond, 100000000);
      film.airs(300, line: 2);
      expect(film.changes, isEmpty);
    });

    test('a slow line, a stall, a pause and a place behind the edge keep it '
        'from that', () {
      expect((slowBegun()..airs(300, line: 3)).changes, isEmpty);

      final film = slowBegun()..airs(56, line: 100);
      film.stalls(1, line: 100);
      film.airs(56, line: 100);
      film
        ..pauses()
        ..seeks();
      film.goes(60, line: 100, picture: PictureState.paused);
      film.isAtEdge = false;
      film.goes(60, line: 100);
      expect(film.changes, isEmpty);
      film.isAtEdge = true;
      film.airs(66, line: 100);
      expect(film.changes, ['8']);
    });

    test('one that its line has left behind the edge goes up too', () {
      final film = slowBegun()..goes(20, line: 1, ahead: 5);
      film.isAtEdge = false;
      film.airs(66, line: 100);
      expect(film.changes, ['8']);
    });

    test('nor one that falls behind, whatever the line is taken for', () {
      for (final isDash in [false, true]) {
        final film = Film(line: 1, isLive: true, isDash: isDash);
        film.speed.carried(100000000);
        film.goes(300, line: 100, ahead: 5, pace: 0.9);
        expect(film.changes, isEmpty);
      }
    });

    test('nor does it go up where pictures were lost', () {
      for (final (lost, changes) in [
        (10, <String>[]),
        (9, ['8']),
      ]) {
        final film = slowBegun()..dropped = 0;
        film.airs(2, line: 100);
        // Those of the beginning say nothing.
        film.dropped = 40;
        film.airs(18, line: 100);
        film.dropped = 40 + lost;
        film.airs(100, line: 100);
        expect(film.changes, changes);
      }
    });

    test('a pick of the viewer stays, live too', () {
      final film = slowBegun()..picks('1.6');
      film.airs(300, line: 100);
      expect(film.changes, isEmpty);
    });

    test('a channel that began too low comes up without a stall, however long '
        'its parts are', () {
      for (final (parts, line, hls, dash) in [
        (2.0, 12.0, '3', '3'),
        (2.0, 25.0, '5.5', '5.5'),
        (4.0, 25.0, '5.5', '5.5'),
        // mpv counts what it needs to keep a packet too, so it seems faster.
        (6.0, 25.0, '8', '8'),
        (10.0, 25.0, '8', '8'),
        (2.0, 40.0, '8', '5.5'),
      ]) {
        for (final (kind, up) in [(Kind.liveHls, hls), (Kind.liveDash, dash)]) {
          final film = SimulatedFilm(
            AutoQuality(line: lineOf(1.2)),
            line: (_) => line,
            qualities: typical,
            kind: kind,
            minutes: 10,
            segmentsAtOnce: 1,
            segment: parts,
          )..watch();
          final reason = '${kind.name}, $parts s, $line: ${film.changes}';
          expect(film.path, ['0.8', up], reason: reason);
          expect(film.changes.last.at, lessThan(100), reason: reason);
          expect(film.stalls, 0, reason: reason);
          expect(film.stood, lessThan(4), reason: reason);
        }
      }
    });

    test('five good seconds of a slow line leave it where it is', () {
      for (final parts in [2.0, 4.0, 6.0, 10.0]) {
        final film = SimulatedFilm(
          AutoQuality(line: lineOf(1.2)),
          line: (second) => second >= 30 && second < 35 ? 25 : 2,
          qualities: typical,
          kind: Kind.liveHls,
          minutes: 10,
          segmentsAtOnce: 1,
          segment: parts,
        )..watch();
        expect(film.path, ['0.8'], reason: '$parts s: ${film.changes}');
      }
    });

    test('its line is measured more closely while the one step is still to '
        'come and its parts are there at once', () {
      Film channel({
        bool isLive = true,
        bool isDash = false,
        double line = 1,
      }) =>
          Film(line: line, isLive: isLive, isDash: isDash)..airs(6, line: 6.4);

      bool isWanted(Film film) => film.auto.wantsCloserLooks(film.now);

      expect(isWanted(slowBegun()..goes(6, line: 1)), isFalse);
      expect(isWanted(channel()), isTrue);
      expect(isWanted(channel(isLive: false)), isFalse);
      expect(isWanted(channel(isDash: true)), isFalse);
      expect(isWanted(channel(line: 100)), isFalse, reason: 'It has the best.');
      expect(isWanted(channel()..picks('1.6')), isFalse);
      expect(isWanted(channel()..pauses()), isFalse);
      final loses = slowBegun()..dropped = 0;
      loses.airs(12, line: 6.4);
      expect(isWanted(loses), isTrue);
      loses.dropped = 10;
      loses.airs(2, line: 6.4);
      expect(isWanted(loses), isFalse);

      // Four looks a second show 6.4 Mbit/s here, and that isn't enough.
      final film = channel();
      expect(film.speed.bitsPerSecond, 6400000);
      const look = BufferState(
        loading: Loading.runs,
        ahead: Duration(seconds: 5),
        until: Duration.zero,
        bytes: 0,
        bytesPerSecond: 0,
      );
      film.auto.measure(film.now, look);
      film.now += 89 * 1000000;
      expect(isWanted(film), isTrue);
      film.now += 1000000;
      expect(isWanted(film), isFalse, reason: 'It is enough by then.');
      film.now += 509 * 1000000;
      expect(isWanted(film), isFalse);
      film.now += 1000000;
      expect(isWanted(film), isTrue, reason: 'The line may be better by now.');
    });

    test('while it plays or is paused, its pace says nothing of the '
        'line', () {
      final film = Film(line: 8, isLive: true);
      film.goes(60, line: 2);
      film.goes(60, line: 2, picture: PictureState.paused);
      expect(film.speed.bitsPerSecond, 8000000);
      film.stalls(20, line: 2);
      expect(film.speed.bitsPerSecond, 2000000);
    });

    // Three qualities of a channel, as the test server sends them.
    // In 480p, 720p and 1080p, whose names say what they need.
    SimulatedFilm overSlowerLine(
      Kind kind, {
      required double before,
      required double after,
      double needs = 1,
    }) => SimulatedFilm(
      AutoQuality(line: lineOf(before)),
      line: (second) => second < 60 ? before : after,
      qualities: const [
        Quality(id: '1.5', bitrate: 1460000, height: 480),
        Quality(id: '3.4', bitrate: 3400000, height: 720),
        Quality(id: '6.7', bitrate: 6700000, height: 1080),
      ],
      kind: kind,
      minutes: 5,
      segmentsAtOnce: 1,
      realNeeds: {'3.4': needs},
    )..watch();

    test('a line that gets too slow is noticed in good time', () {
      for (final kind in [Kind.liveHls, Kind.liveDash]) {
        for (final (before, after) in [
          (8.0, 2.0),
          (200.0, 2.0),
          (200.0, 4.0),
        ]) {
          final film = overSlowerLine(kind, before: before, after: after);
          final reason = '${kind.name}, $before then $after: ${film.changes}';
          expect(film.path, hasLength(2), reason: reason);
          expect(
            film.changes.last.at,
            inInclusiveRange(60, 120),
            reason: reason,
          );
          // Most of it is the change itself. It was 17 before.
          expect(film.stood, lessThan(7), reason: reason);
        }
      }
    });

    test('also where a quality needs more than it says', () {
      for (final kind in [Kind.liveHls, Kind.liveDash]) {
        for (final needs in [1.8, 2.2]) {
          final film = overSlowerLine(
            kind,
            before: 8,
            after: 3.6,
            needs: needs,
          );
          final reason = '${kind.name}, $needs times: ${film.changes}';
          expect(film.path, ['3.4', '1.5'], reason: reason);
          expect(film.stalls, 0, reason: reason);
          expect(film.stood, lessThan(6), reason: reason);
        }
      }
    });

    test('live HLS goes down at once', () {
      final film = Film(line: 8, isLive: true);
      film.goes(20, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, ['3']);
    });

    test('live DASH is opened again for it, and starts with that quality', () {
      final film = Film(line: 8, isLive: true, isDash: true);
      film.goes(20, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, ['3 reopened']);
      expect(film.startRate, 3000000);
      expect(film.playing, '3');
    });

    test('also when the line has left the viewer behind the edge, but not when '
        'they went there', () {
      final film = Film(line: 8, isLive: true, isDash: true);
      film.goes(20, line: 8, ahead: 5);
      film.seeks();
      film.isAtEdge = false;
      film.goes(20, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, isEmpty);
      // Back at the edge, and left behind by the line.
      film.isAtEdge = true;
      film.goes(20, line: 8, ahead: 5);
      film.isAtEdge = false;
      film.stalls(11, line: 8);
      expect(film.changes.first, '3 reopened');
    });

    test(
      'live DASH is not opened again in a pause, though it is at the edge',
      () {
        final film = Film(line: 8, isLive: true, isDash: true);
        film.goes(20, line: 8, ahead: 5);
        film.stalls(6, line: 2);
        expect(film.changes, isEmpty);
        film.goes(8, line: 2, ahead: 3, picture: PictureState.paused);
        expect(film.changes, isEmpty);
        film.goes(8, line: 2, ahead: 3);
        expect(film.changes, hasLength(1));
      },
    );

    test('a film in DASH is not', () {
      final film = Film(line: 8, isDash: true);
      film.goes(20, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, ['3']);
    });
  });

  group('when the viewer picks', () {
    test('a picked quality stays through stalls and repairs', () {
      final film = Film(line: 8, maxHeight: 1080);
      film.picks('8');
      film.goes(20, line: 1, ahead: 1);
      film.stalls(60, line: 1);
      expect(film.changes, isEmpty);
      film.open();
      expect(film.startRate, 8000000);
      expect(film.playing, '8');
      expect(film.changes, isEmpty);

      film.picks('0.8');
      film.speed.carried(100000000);
      film.goes(300, line: 100);
      film
        ..pauses()
        ..seeks();
      expect(film.changes, isEmpty);
    });

    test('it is put right if mpv comes back with another', () {
      final auto = AutoQuality(line: lineOf(8))
        ..open(0, at: Duration.zero)
        ..opened(typical, playing: '5.5', isDash: false)
        ..picked('1.6')
        ..open(1000000, at: Duration.zero);
      expect(auto.opened(typical, playing: '3', isDash: false)?.id, '1.6');
    });

    test('one that is gone after a repair changes nothing', () {
      final auto = AutoQuality(line: lineOf(8))
        ..open(0, at: Duration.zero)
        ..opened(typical, playing: '5.5', isDash: false)
        ..picked('8')
        ..open(1000000, at: Duration.zero);
      expect(auto.opened(apart, playing: '6', isDash: false), isNull);
    });

    test('auto starts it again, at once', () {
      final film = Film(line: 8);
      film.goes(1, line: 8);
      film.picks('0.8');
      film.givesBack();
      expect(film.changes, ['5.5']);
      film.goes(20, line: 8, ahead: 5);
      film.stalls(11, line: 8);
      expect(film.changes, ['5.5', '3']);

      film.picks('8');
      film.givesBack();
      expect(film.changes, ['5.5', '3', '3']);
    });

    test('auto chosen while the stream opens again comes with it', () {
      final film = Film(line: 8);
      film.goes(1, line: 8);
      film.picks('0.8');
      film.auto.open(film.now, at: Duration.zero);
      film.givesBack();
      expect(film.changes, isEmpty);
      film.make(film.auto.opened(typical, playing: '0.8', isDash: false));
      expect(film.changes, ['5.5']);
    });

    test('auto chosen again takes a better quality at once, and only '
        'once', () {
      final film = Film(line: 4.3);
      film.goes(20, line: 11.9);
      expect(film.changes, isEmpty);
      film.givesBack();
      expect(film.changes, ['8']);
      film.givesBack();
      expect(film.changes, ['8']);
    });

    test('auto brings a live stream to the best quality too', () {
      for (final (isDash, changes) in [
        (false, ['5.5']),
        (true, ['5.5 reopened']),
      ]) {
        final film = Film(line: 8, isLive: true, isDash: isDash);
        film.goes(1, line: 8);
        film.picks('0.8');
        film.givesBack();
        expect(film.changes, changes);
      }
    });
  });

  group('when its server is lost', () {
    test('the same quality from another one plays, else the next below', () {
      final film = Film(line: 4.5, qualities: onTwo);
      film.goes(20, line: 4.5);
      expect(film.playing, '3 a');
      expect(film.losesServer(), isTrue);
      expect(film.playing, '3 b');

      final better = Film(line: 8, qualities: onTwo)..goes(1, line: 8);
      expect(better.playing, '5.5 a');
      better.losesServer();
      expect(better.playing, '3 b');
    });

    test('what plays beside the picture is told which one it leaves', () {
      final film = Film(line: 8, qualities: onTwo)..goes(1, line: 8);
      expect(film.auto.serverLost(film.now)?.leaves, 0);
      expect(film.auto.seeking(film.now)?.leaves, isNull);
    });

    test('nothing comes from that one until the other is lost, too', () {
      final film = Film(line: 8, qualities: onTwo);
      film.goes(20, line: 100);
      film.losesServer();
      film.goes(50, line: 100);
      film
        ..pauses()
        ..seeks();
      expect(film.changes, ['3 b']);

      expect(film.losesServer(), isTrue);
      expect(film.playing, '3 a');
      film.goes(60, line: 100);
      expect(film.playing, '5.5 a');
    });

    test('or until a minute has passed, and longer each time', () {
      final film = Film(line: 8, qualities: onTwo)..auto.goesUnseen = true;
      film.goes(20, line: 100);
      for (final minutes in [1, 2, 4, 8, 16, 32, 32]) {
        film.losesServer();
        expect(film.playing, '3 b');
        film.goes(minutes * 60 - 1, line: 100);
        expect(film.playing, '3 b', reason: '$minutes');
        film.goes(2, line: 100);
        expect(film.playing, '5.5 a', reason: '$minutes');
      }
    });

    test('what the viewer picked comes back then, and only once', () {
      final film = Film(line: 8, qualities: onTwo)..auto.goesUnseen = true;
      film
        ..picks('5.5 a')
        ..goes(20, line: 8);
      film.losesServer();
      expect(film.playing, '3 b');
      // Not while there is little to play until it comes.
      film.goes(100, line: 8, ahead: 3);
      expect(film.playing, '3 b');
      film.goes(6, line: 8, ahead: 20);
      expect(film.playing, '5.5 a');
      film
        ..losesServer()
        ..picks('3 b');
      film.goes(300, line: 100);
      expect(film.changes, ['3 b', '5.5 a', '3 b']);
    });

    test('it does not go from one dead server to the other and back', () {
      final film = Film(line: 8, qualities: onTwo)..goes(1, line: 8);
      film.losesServer();
      film.goes(8, line: 0);
      expect(film.losesServer(), isFalse);
      film.goes(8, line: 0);
      expect(film.losesServer(), isTrue);
      expect(film.changes, ['3 b', '3 a']);
    });

    test('one quality on two servers is enough', () {
      const same = [Quality(id: 'a', server: 0), Quality(id: 'b', server: 1)];
      final film = Film(line: 8, qualities: same);
      film.goes(60, line: 100);
      film
        ..pauses()
        ..seeks();
      expect(film.changes, isEmpty);
      expect(film.losesServer(), isTrue);
      expect(film.playing, 'b');
    });

    test('without another one it waits', () {
      final film = Film(line: 8);
      expect(film.losesServer(), isFalse);
      const one = [
        Quality(id: '1', bitrate: 1000000, server: 0),
        Quality(id: '3', bitrate: 3000000, server: 0),
        Quality(id: '5', bitrate: 5000000),
      ];
      expect(Film(line: 4.5, qualities: one).losesServer(), isFalse);
      expect(Film(line: 8, qualities: one).losesServer(), isFalse);
    });

    test('a taller one than allowed is better than none', () {
      const tall = [
        Quality(id: 'low', bitrate: 1000000, height: 480, server: 0),
        Quality(id: 'high', bitrate: 5000000, height: 1080, server: 1),
        Quality(id: 'highest', bitrate: 9000000, height: 2160, server: 1),
      ];
      final film = Film(line: 8, qualities: tall, maxHeight: 720);
      film.goes(1, line: 8);
      expect(film.playing, 'low');
      film.losesServer();
      expect(film.playing, 'high');
    });

    test('a pick of the viewer gives way to its like', () {
      final film = Film(line: 1, qualities: onTwo)..picks('5.5 a');
      expect(film.losesServer(), isTrue);
      film.goes(60, line: 1, ahead: 1);
      expect(film.changes, ['3 b'], reason: 'it stays there on a slow line');
      film.losesServer();
      film.goes(20, line: 1);
      film.losesServer();
      film.open();
      expect(film.playing, '5.5 a', reason: 'the pick itself is kept');
    });

    test('a live DASH stream opens again, and with that one', () {
      final film = Film(
        line: 4.5,
        qualities: onTwo,
        isDash: true,
        isLive: true,
      );
      film.goes(20, line: 4.5);
      film.losesServer();
      // mpv takes the first of two alike, and is told at once.
      expect(film.changes, ['3 b reopened', '3 b']);
      film.goes(60, line: 4.5);
      expect(film.changes, hasLength(2));
    });
  });

  group('before the first picture', () {
    // As the test server's film, whose names say what they need.
    const film = [
      Quality(id: '1.7', bitrate: 1700000, height: 480),
      Quality(id: '3.6', bitrate: 3600000, height: 720),
      Quality(id: '6.4', bitrate: 6400000, height: 1080),
    ];

    /// The first minute of it from the hundredth second on, over [line], when it
    /// was believed to carry [before]. For [gap] seconds from [gapAt] on nothing
    /// comes.
    SimulatedFilm opened(
      double line, {
      double before = 40,
      Kind kind = Kind.hls,
      double from = 100,
      AutoQuality? auto,
      double gapAt = 0,
      double gap = 0,
    }) => SimulatedFilm(
      auto ?? AutoQuality(line: lineOf(before)),
      line: (second) => second >= gapAt && second < gapAt + gap ? 0 : line,
      qualities: film,
      kind: kind,
      minutes: (from + 60) / 60,
      segmentsAtOnce: 1,
      realNeeds: const {'1.7': 0.7, '3.6': 0.7, '6.4': 0.7},
      from: from,
    )..watch();

    test('a quality that would be long in coming goes down, once', () {
      for (final kind in [Kind.hls, Kind.dash]) {
        for (final from in [100.0, 101.5, 107.0]) {
          for (final line in [1.5, 2.0, 2.5, 3.0]) {
            final it = opened(line, kind: kind, from: from);
            final reason = '${kind.name} at $from over $line: ${it.changes}';
            expect(it.path, ['6.4', '1.7'], reason: reason);
            expect(
              it.changes.last.at,
              lessThan(it.firstPicture!),
              reason: reason,
            );
          }
        }
      }
    });

    test('on a line that carries it nothing changes', () {
      for (final kind in [Kind.hls, Kind.dash]) {
        for (final from in [0.0, 96.0, 100.0, 101.5]) {
          for (final line in [6.0, 7.0, 9.0, 15.0, 40.0]) {
            final it = opened(line, kind: kind, from: from);
            expect(
              it.changes.where((change) => change.at <= it.firstPicture!),
              hasLength(1),
              reason: '${kind.name} at $from over $line: ${it.changes}',
            );
          }
        }
      }
    });

    test('nor when the server stops for a moment', () {
      for (final line in [9.0, 12.0, 20.0]) {
        for (final gap in [0.3, 0.5, 1.0, 2.0]) {
          for (var at = 0.0; at < 6; at += 0.1) {
            final it = opened(line, gapAt: at, gap: gap);
            expect(
              it.changes.where((change) => change.at <= it.firstPicture!),
              hasLength(1),
              reason: '$gap s at $at over $line: ${it.changes}',
            );
          }
        }
      }
    });

    test('nor with a pick of the viewer', () {
      final auto = AutoQuality(line: lineOf(40))..picked('6.4');
      expect(opened(2.5, auto: auto).path, ['6.4']);
    });

    /// A film whose first picture takes long over a line of 6.
    void waits(Film it, double seconds, {Duration by = Duration.zero}) =>
        it.goes(
          seconds,
          line: 6,
          pace: 0.5,
          ahead: 0,
          picture: PictureState.waits,
          awaited: const Duration(minutes: 5, seconds: 10) + by,
        );

    test('the next change after it waits its half minute', () {
      final it = Film(line: 40, qualities: film);
      waits(it, 2);
      expect(it.changes, ['3.6']);
      it
        ..seeks()
        ..goes(28, line: 1, ahead: 3);
      expect(it.changes, ['3.6']);
      it.goes(3, line: 1, ahead: 3);
      expect(it.changes, ['3.6', '1.7']);
    });

    test('a seek before it begins the count anew', () {
      const far = Duration(minutes: 1);
      final it = Film(line: 40, qualities: film);
      waits(it, 0.75);
      it.seeks(by: far);
      waits(it, 0.75, by: far);
      expect(it.changes, isEmpty);
      waits(it, 1, by: far);
      expect(it.changes, ['3.6']);
    });
  });

  // Whole evenings: two films of an hour behind each other, which the viewer
  // only watches, or pauses and seeks in.
  group('an evening', () {
    const pausesAndSeeks = <Act>[
      (at: 400, seek: 10, pause: 0),
      (at: 405, seek: 10, pause: 0),
      (at: 900, seek: 0, pause: 60),
      (at: 1500, seek: -30, pause: 0),
      (at: 2100, seek: 600, pause: 0),
      (at: 2700, seek: 0, pause: 180),
      (at: 3300, seek: 90, pause: 0),
    ];

    /// Every way to spend it: with HLS that loads two segments at once or one,
    /// and with DASH.
    List<(String, List<SimulatedFilm>)> evenings(
      double Function(double second) line,
      List<Quality> qualities, {
      Map<String, double> realNeeds = const {},
    }) => [
      for (final acts in [const <Act>[], pausesAndSeeks])
        for (final (kind, atOnce) in [
          (Kind.hls, 2),
          (Kind.hls, 1),
          (Kind.dash, 1),
        ])
          (
            '${kind.name}, $atOnce at once, ${acts.length} acts',
            () {
              final speed = LineSpeed();
              final films = <SimulatedFilm>[];
              for (var i = 0; i < 2; i++) {
                films.add(
                  SimulatedFilm(
                    AutoQuality(line: speed),
                    line: line,
                    qualities: qualities,
                    kind: kind,
                    segmentsAtOnce: atOnce,
                    acts: acts,
                    realNeeds: realNeeds,
                    startsAt: i == 0 ? 0 : films.last.now,
                  )..watch(),
                );
              }
              return films;
            }(),
          ),
    ];

    /// For each film: how long the picture may stand, and how often the
    /// quality may go down and up. For the evening: the bitrate seen.
    void check(
      double Function(double second) line,
      List<Quality> qualities, {
      required double stands,
      required int downs,
      required int ups,
      required double sees,
      Map<String, double> realNeeds = const {},
    }) {
      for (final (name, films) in evenings(
        line,
        qualities,
        realNeeds: realNeeds,
      )) {
        for (final film in films) {
          final path = [for (final id in film.path) double.parse(id)];
          var down = 0;
          var up = 0;
          for (var i = 1; i < path.length; i++) {
            path[i] < path[i - 1] ? down++ : up++;
          }
          final reason = '$name: ${film.path}, stood ${film.stood}';
          expect(film.stood, lessThanOrEqualTo(stands), reason: reason);
          expect(down, lessThanOrEqualTo(downs), reason: reason);
          expect(up, lessThanOrEqualTo(ups), reason: reason);
        }
        final mean = (films[0].meanBitrate + films[1].meanBitrate) / 2;
        expect(mean, greaterThanOrEqualTo(sees), reason: name);
      }
    }

    test('at 3 Mbit/s plays on, in what the line carries', () {
      double line(double second) => 3;
      check(line, typical, stands: 22, downs: 2, ups: 1, sees: 1.55);
      check(line, apart, stands: 0, downs: 0, ups: 0, sees: 1.19);
    });

    test('at 8 Mbit/s stays sharp', () {
      double line(double second) => 8;
      check(line, typical, stands: 10, downs: 0, ups: 1, sees: 4.2);
      check(line, apart, stands: 0, downs: 0, ups: 0, sees: 1.19);
    });

    test('at 25 Mbit/s never stops, and ends in the best quality', () {
      double line(double second) => 25;
      check(line, typical, stands: 0, downs: 0, ups: 1, sees: 6.7);
      // The one step stands for 1.5 to 2.4 s, by where in a part it falls.
      check(line, apart, stands: 2.4, downs: 0, ups: 1, sees: 3.5);
    });

    test('goes down once when the line halves', () {
      double line(double second) => second < 1200 ? 8 : 4;
      check(line, typical, stands: 14, downs: 1, ups: 2, sees: 2.4);
      check(line, apart, stands: 0, downs: 0, ups: 0, sees: 1.19);
    });

    test('does not follow a line that swings every ten seconds', () {
      double line(double second) => second % 20 < 10 ? 13 : 3;
      check(line, typical, stands: 14, downs: 1, ups: 0, sees: 3);
      check(line, apart, stands: 0, downs: 0, ups: 0, sees: 1.19);
    });

    test('plays over short gaps', () {
      for (final (every, gap) in [(45, 3), (300, 10)]) {
        double line(double second) =>
            second > 30 && second % every < gap ? 0 : 8;
        check(line, typical, stands: 10, downs: 0, ups: 1, sees: 4.2);
        check(line, apart, stands: 0, downs: 0, ups: 0, sees: 1.19);
      }
    });

    test('comes back from three bad minutes', () {
      for (final fast in [25.0, 100.0]) {
        double line(double second) => second > 1200 && second < 1380 ? 1 : fast;
        check(line, typical, stands: 10, downs: 1, ups: 4, sees: 5.6);
        // By where in the film the buffer runs out: 13 to 18 s.
        check(line, apart, stands: 18, downs: 1, ups: 2, sees: 2);
      }
    });

    test('tries a quality that needs more than it says once more at '
        'most', () {
      check(
        (second) => 8,
        typical,
        realNeeds: {'5.5': 2},
        stands: 22,
        downs: 2,
        ups: 1,
        sees: 3,
      );
    });
  });

  group('channel after channel', () {
    /// The quality each of ten channels plays last, five minutes each.
    List<String> zap(Kind kind, int atOnce, double Function(double) line) {
      final speed = LineSpeed();
      final channels = <SimulatedFilm>[];
      for (var i = 0; i < 10; i++) {
        final startsAt = i == 0 ? 0.0 : channels.last.now;
        channels.add(
          SimulatedFilm(
            AutoQuality(line: speed),
            line: (second) => line(startsAt + second),
            qualities: typical,
            kind: kind,
            minutes: 5,
            segmentsAtOnce: atOnce,
            startsAt: startsAt,
          )..watch(),
        );
      }
      return [for (final channel in channels) channel.path.last];
    }

    for (final (kind, atOnce) in [
      (Kind.liveHls, 2),
      (Kind.liveHls, 1),
      (Kind.liveDash, 1),
    ]) {
      test('the quality neither sinks nor climbs too high '
          '(${kind.name}, $atOnce at once)', () {
        expect(zap(kind, atOnce, (second) => 25).skip(1), everyElement('8'));
        expect(zap(kind, atOnce, (second) => 8), everyElement('5.5'));
        expect(
          zap(kind, atOnce, (second) => 3).skip(1),
          everyElement(anyOf('1.6', '3')),
        );
        // One bad minute isn't held against the rest of the evening.
        expect(
          zap(kind, atOnce, (second) => second ~/ 60 == 15 ? 1 : 25).skip(5),
          everyElement('8'),
        );
      });
    }
  });
}
