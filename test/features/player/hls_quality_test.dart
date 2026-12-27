import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/hls_quality.dart';

TrackInfo _video(int? height) => TrackInfo(
  ref: TrackRef(TrackType.video, '${height ?? 'none'}'),
  label: '',
  height: height,
);

void main() {
  group('videoLadderOf', () {
    test('each height once, tallest first', () {
      // Apple's sample lists 1080p six times over: three audio groups, two
      // bitrates each.
      expect(videoLadderOf([540, 1080, 1080, 720, 540].map(_video)), [
        1080,
        720,
        540,
      ]);
    });

    test('a track that says no height is left out, so a stream without them '
        'offers no choice', () {
      expect(videoLadderOf([null, null].map(_video)), isEmpty);
      expect(videoLadderOf([720, null, 0].map(_video)), [720]);
    });

    test('of the video tracks alone', () {
      expect(
        videoLadderOf([
          _video(720),
          const TrackInfo(
            ref: TrackRef(TrackType.text, 't'),
            label: '',
            height: 1080,
          ),
        ]),
        [720],
      );
    });
  });

  group('heightUnderCap', () {
    const ladder = [1080, 720, 480];

    test('the tallest at or below the cap', () {
      expect(heightUnderCap(1080, ladder), 1080);
      expect(heightUnderCap(900, ladder), 720);
      expect(heightUnderCap(2160, ladder), 1080);
    });

    test('the lowest, when every height is above the cap', () {
      expect(heightUnderCap(360, ladder), 480);
    });

    test('nothing, for no ladder', () {
      expect(heightUnderCap(720, const []), isNull);
    });
  });

  group('nearestLadderHeight', () {
    const ladder = [1080, 720, 540];

    test('the rung the picture is', () {
      expect(nearestLadderHeight(1088, ladder), 1080);
      expect(nearestLadderHeight(534, ladder), 540);
      expect(nearestLadderHeight(720, ladder), 720);
    });

    test('nothing before the engine reports a size', () {
      expect(nearestLadderHeight(null, ladder), isNull);
      expect(nearestLadderHeight(0, ladder), isNull);
      expect(nearestLadderHeight(1080, const []), isNull);
    });
  });
}
