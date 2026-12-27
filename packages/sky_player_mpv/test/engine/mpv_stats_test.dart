import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_stats.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test("mpv's values become the port's numbers", () {
    expect(
      playbackStats(
        {
          'track-list': [
            {'type': 'audio', 'selected': false, 'decoder': 'aac'},
            {'type': 'audio', 'selected': true, 'decoder': 'ac3'},
            {'type': 'video', 'selected': true, 'decoder': 'h264'},
          ],
          'hwdec-current': 'd3d11va',
          'video-bitrate': 6400123,
          'audio-bitrate': 447541.6,
          'decoder-frame-drop-count': 4,
          'demuxer-cache-state': {
            'total-bytes': 196960,
            'fw-bytes': 100000,
            'raw-input-rate': 1206250,
          },
          'file-size': 4000000000,
          'duration': 5000.0,
          'mpv-version': 'mpv v0.42.0',
          'ffmpeg-version': '8.1',
          'current-vo': 'gpu-next',
          'current-gpu-context': 'd3d11',
          'current-ao': 'wasapi',
          'video-params': {'primaries': 'bt.2020', 'gamma': 'pq', 'w': 3840},
          'video-target-params': {'primaries': 'bt.709', 'gamma': 'bt.1886'},
        },
        renderedFrames: 1234,
        lostFrames: 3,
        fromNetwork: 1250000,
      ),
      const PlaybackStats(
        videoDecoder: 'h264',
        audioDecoder: 'ac3',
        hardwareVideo: true,
        renderedFrames: 1234,
        droppedFrames: 7,
        videoBitrate: 6400123,
        audioBitrate: 447542,
        bufferedBytes: 196960,
        route: 'mpv',
        extra: {
          'mpv-version': 'mpv v0.42.0',
          'ffmpeg-version': '8.1',
          'current-vo': 'gpu-next',
          'current-gpu-context': 'd3d11',
          'current-ao': 'wasapi',
          'hwdec-current': 'd3d11va',
          'video-params': 'bt.2020 pq',
          'video-target-params': 'bt.709 bt.1886',
          'cache-speed': '9.7 Mbit/s',
          'networkBytesPerSecond': '1250000',
          'filmBitsPerSecond': '6400000',
        },
      ),
    );
  });

  group('what the film needs', () {
    String? needs(Map<String, Object?> values, {bool isInParts = false}) =>
        playbackStats(values, isInParts: isInParts).extra['filmBitsPerSecond'];
    const tracks = {'video-bitrate': 5000000, 'audio-bitrate': 192000};

    test('is its size over its length', () {
      const file = {'file-size': 3000000, 'duration': 24.0};
      expect(needs({...tracks, ...file}), '1000000');
      expect(needs(file), '1000000');
    });

    test('is what its tracks have where nobody knows its size', () {
      expect(needs(tracks), '5192000');
      expect(needs({...tracks, 'file-size': 3000000}), '5192000');
      expect(needs({...tracks, 'file-size': 0, 'duration': 24.0}), '5192000');
      expect(needs({...tracks, 'file-size': 9, 'duration': 0.0}), '5192000');
      expect(needs({'video-bitrate': 5000000}), '5000000');
    });

    test("isn't the size of a playlist", () {
      const list = {'file-size': 1800, 'duration': 7200.0};
      expect(needs({...tracks, ...list}, isInParts: true), '5192000');
      expect(needs(list, isInParts: true), isNull);
    });

    test('is unknown while only the sound is known', () {
      expect(needs({'audio-bitrate': 192000}), isNull);
    });
  });

  group('how fast it comes in', () {
    /// Looks four times a second at a film that comes at each of [rates] for a
    /// second.
    int? mean(List<int> rates) {
      final recent = RecentRate();
      var now = 7000000;
      recent.saw(rates.first, now);
      for (final rate in rates) {
        for (var i = 0; i < 4; i++) {
          recent.saw(rate, now += 250000);
        }
      }
      return recent.bytesPerSecond;
    }

    test('is the mean of the last five seconds', () {
      expect(mean([900]), 900);
      expect(mean([100, 200]), 150);
      expect(mean([9999, 9999, 100, 200, 300, 400, 500]), 300);
      expect(mean([500, 0, 0, 0, 0]), 100);
    });

    test('is unknown at first', () {
      expect(RecentRate().bytesPerSecond, isNull);
      final recent = RecentRate()..saw(5, 1000000);
      expect(recent.bytesPerSecond, isNull);
      recent.saw(5, 1900000);
      expect(recent.bytesPerSecond, isNull);
      recent.saw(5, 2000000);
      expect(recent.bytesPerSecond, 5);
    });

    test('counts a look for as long as nobody looked before it', () {
      final recent = RecentRate()
        ..saw(0, 0)
        ..saw(100, 1000000)
        ..saw(400, 4000000);
      expect(recent.bytesPerSecond, 325);
    });
  });

  test('a value that is not there is left out', () {
    expect(playbackStats(const {}), const PlaybackStats(route: 'mpv'));
    expect(
      playbackStats({for (final name in statsProperties) name: null}),
      const PlaybackStats(route: 'mpv'),
    );
    expect(
      playbackStats(const {
        'hwdec-current': 'no',
        'decoder-frame-drop-count': 2,
        'demuxer-cache-state': <String, Object?>{},
        'video-params': {'w': 320},
      }),
      const PlaybackStats(route: 'mpv', hardwareVideo: false, droppedFrames: 2),
    );
  });

  group('of the dropped pictures', () {
    Map<String, Object?> values(
      int dropped, {
      double film = 60,
      double? screen = 30,
      double speed = 1,
    }) => {
      'frame-drop-count': dropped,
      'estimated-vf-fps': film,
      'display-fps': screen,
      'speed': speed,
    };

    test('those that the screen has no time for are not lost', () {
      final lost = LostPictures();
      for (var second = 1; second <= 20; second++) {
        expect(lost.add(values(30 * second), shown: 30 * second), 0);
      }
    });

    test('those beyond that are', () {
      final lost = LostPictures()..add(values(150), shown: 150);
      // Only 10 of the 30 a second were there in time.
      expect(lost.add(values(400), shown: 200), 100);
      expect(lost.add(values(550), shown: 350), 100);
    });

    for (final (what, film, screen, speed) in [
      ('as many pictures as the film', 60.0, 59.94, 1.0),
      ('more', 24.0, 60.0, 1.0),
      ('nobody knows how many', 60.0, null, 1.0),
    ]) {
      test('all are lost where the screen has $what', () {
        final lost = LostPictures();
        final now = values(40, film: film, screen: screen, speed: speed);
        expect(lost.add(now, shown: 80), closeTo(40, 1));
        expect(LostPictures().add(now, shown: null), 40);
      });
    }

    test('a film that is hurried on has more of them', () {
      final lost = LostPictures();
      expect(lost.add(values(60, screen: 60, speed: 2), shown: 60), 0);
    });

    test('nobody can tell where nobody knows what was shown', () {
      expect(LostPictures().add(values(150), shown: null), 0);
    });

    test('mpv may begin to count anew', () {
      final lost = LostPictures()..add(values(40, screen: 60), shown: 100);
      expect(lost.add(values(5, screen: 60), shown: 200), 5);
      expect(lost.add(values(9, screen: 60), shown: 300), 9);
    });
  });

  group('pictures', () {
    Map<String, Object?> passes(Map<String, List<int>> samples) => {
      'fresh': [
        for (final MapEntry(key: name, value: times) in samples.entries)
          {'desc': name, 'count': times.length, 'samples': times},
      ],
      'redraw': [
        {
          'desc': 'blending',
          'count': 2,
          'samples': [1, 2],
        },
      ],
    };

    /// What the driver took for the pictures [from] to [to], each its own time.
    Map<String, Object?> pictures(int from, int to, {String of = 'upload'}) =>
        passes({
          of: [for (var n = from; n < to; n++) 40000 + n * 7919 % 10007],
          'scaling': [for (var n = 0; n < 256; n++) n],
        });

    test('new samples count as pictures, but not while paused', () {
      final counter = PictureCounter();
      expect(counter.add(pictures(0, 3), paused: false), 3);
      expect(counter.add(pictures(0, 5), paused: false), 5);
      // The picture stands still.
      expect(counter.add(pictures(0, 5), paused: false), 5);

      // A control was drawn over the paused picture.
      expect(counter.add(pictures(0, 6), paused: true), 5);
      expect(counter.add(pictures(0, 6), paused: false), 5);
      expect(counter.add(pictures(0, 8), paused: false), 7);
    });

    test('mpv keeps 256 samples, and the older ones make room', () {
      final counter = PictureCounter();
      expect(counter.add(pictures(0, 250), paused: false), 250);
      expect(counter.add(pictures(14, 270), paused: false), 270);
      expect(counter.add(pictures(15, 271), paused: false), 271);
      expect(counter.add(pictures(270, 526), paused: false), 526);
      // Longer ago than mpv keeps them: at least so many.
      expect(counter.add(pictures(2000, 2256), paused: false), 782);
    });

    test('pictures that took equally long are pictures too', () {
      final counter = PictureCounter();
      counter.add(
        passes({
          'upload': [7, 7],
        }),
        paused: false,
      );
      expect(
        counter.add(
          passes({
            'upload': [7, 7, 7],
          }),
          paused: false,
        ),
        3,
      );
    });

    test('a pass that begins anew starts from its first picture', () {
      final counter = PictureCounter();
      counter.add(pictures(0, 200), paused: false);
      expect(counter.add(pictures(200, 203), paused: false), 203);
      expect(
        counter.add(pictures(200, 210, of: 'mapping'), paused: false),
        213,
      );
      expect(
        counter.add(pictures(200, 211, of: 'mapping'), paused: false),
        214,
      );
    });

    test('before the first picture there are none', () {
      expect(PictureCounter().add(passes({}), paused: false), 0);
    });

    test('a driver without timers counts nothing', () {
      final counter = PictureCounter();
      expect(counter.add(passes({'upload': []}), paused: false), isNull);
      expect(counter.add(null, paused: false), isNull);
      // The first pass that has some is as good.
      expect(
        counter.add(
          passes({
            'upload': [],
            'scaling': [5, 6],
          }),
          paused: false,
        ),
        2,
      );
    });
  });
}
