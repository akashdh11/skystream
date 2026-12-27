// The numbers that the player shows over a film for whoever looks for a fault.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/view_models/player_stats.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_ar.dart';

/// Arabic with a word of its own for what the overlay says of the decoder.
class _Arabic extends AppLocalizationsAr {
  @override
  String get playerStatsHardware => 'عتاد';
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  Map<String, String> said(
    PlaybackStats stats, {
    PlaybackValue value = const PlaybackValue(),
    double? framesPerSecond,
  }) => {
    for (final (:label, :value) in PlayerStatsModel.of(
      stats,
      value,
      l10n,
      framesPerSecond: framesPerSecond,
    ).lines)
      label: value,
  };

  test('says all that the engine knows, its own words last', () {
    final lines = said(
      const PlaybackStats(
        route: 'mpv',
        videoDecoder: 'hevc',
        audioDecoder: 'eac3',
        hardwareVideo: true,
        renderedFrames: 900,
        droppedFrames: 3,
        videoBitrate: 8420000,
        audioBitrate: 640000,
        bufferedBytes: 40 << 20,
        extra: {'current-vo': 'gpu-next', 'empty': ''},
      ),
      value: const PlaybackValue(
        videoSize: Size(1920, 1080),
        position: Duration(seconds: 60),
        buffered: Duration(seconds: 102, milliseconds: 900),
      ),
      framesPerSecond: 23.7,
    );
    expect(lines, {
      'Engine': 'mpv',
      'Picture': '1920\u00A0×\u00A01080 · 24\u00A0fps',
      'Video': 'hevc · hardware · 8.4\u00A0Mbit/s',
      'Audio': 'eac3 · 640\u00A0kbit/s',
      'Buffer': '42\u00A0s · 40\u00A0MB',
      'Dropped frames': '3',
      'current-vo': 'gpu-next',
    });
    expect(lines.keys.last, 'current-vo');
  });

  test('an Arabic word leaves the number behind it in its place', () {
    final video = PlayerStatsModel.of(
      const PlaybackStats(
        videoDecoder: 'hevc',
        hardwareVideo: true,
        videoBitrate: 8420000,
      ),
      const PlaybackValue(),
      _Arabic(),
    ).lines.first.value;
    // As both windows draw it.
    final painter = TextPainter(
      text: TextSpan(text: video),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);
    double left(String part) {
      final at = video.indexOf(part);
      return painter
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + part.length),
          )
          .map((box) => box.left)
          .reduce((a, b) => a < b ? a : b);
    }

    expect(left('hevc'), lessThan(left('عتاد')));
    expect(left('عتاد'), lessThan(left('8.4')));
    expect(left('8.4'), lessThan(left('Mbit/s')));
  });

  test('leaves out what the engine doesn’t know', () {
    expect(said(const PlaybackStats()), {'Dropped frames': '0'});
    expect(said(const PlaybackStats(videoBitrate: 0, hardwareVideo: false)), {
      'Video': 'software',
      'Dropped frames': '0',
    });
  });

  test('has no buffer below nothing: a seek has gone past it', () {
    expect(
      said(
        const PlaybackStats(),
        value: const PlaybackValue(
          position: Duration(seconds: 90),
          buffered: Duration(seconds: 60),
        ),
      )['Buffer'],
      '0\u00A0s',
    );
  });

  test('is the same for the same numbers', () {
    PlayerStatsModel model(int dropped) => PlayerStatsModel.of(
      PlaybackStats(route: 'media3', droppedFrames: dropped),
      const PlaybackValue(),
      l10n,
    );
    expect(model(1), model(1));
    expect(model(1).hashCode, model(1).hashCode);
    expect(model(1), isNot(model(2)));
  });

  group('The rate of the pictures', () {
    const second = 1000000;
    late FrameRate rate;
    setUp(() => rate = FrameRate());

    double? at(num seconds, int? frames, {bool moving = true}) =>
        rate.add(frames, micros: (seconds * second).round(), moving: moving);

    test('is there from the second look on', () {
      expect(at(0, 100), isNull);
      expect(at(1, 124), 24);
    });

    test(
      'is that of the last five seconds, so a late look moves it little',
      () {
        at(0, 0);
        for (var s = 1; s <= 10; s++) {
          at(s, 24 * s);
        }
        // Half a second late, and then no picture for a second.
        expect(at(11.5, 24 * 11 + 12), closeTo(24, .01));
        expect(at(12.5, 24 * 11 + 12), closeTo(18.67, .01));
      },
    );

    test('begins anew after a pause and with another film', () {
      at(0, 0);
      expect(at(1, 24), 24);
      expect(at(2, 24, moving: false), isNull);
      expect(at(60, 24), isNull, reason: 'not 24 pictures in a minute');
      expect(at(61, 84), 60);
      expect(at(62, 5), isNull, reason: 'another film is counted from 0');
      expect(at(63, 30), 25);
    });

    test('is not known where the engine doesn’t count', () {
      expect(at(0, null), isNull);
      expect(at(1, null), isNull);
    });
  });
}
