// When a film stutters because the device can't keep up, by what the engine
// counts, and which qualities are lighter.
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/picture_drops.dart';

void main() {
  /// What [PictureDrops] says at the end of each window, where [windows] are the
  /// pictures dropped and shown in it. The first question comes before them.
  List<bool> verdicts(
    List<(int, int?)> windows, {
    Set<int> seeksIn = const {},
  }) {
    final drops = PictureDrops();
    // An engine that has played for a while already.
    var (dropped, shown, seeks) = (500, 90000, 3);
    bool ask(bool counts) => drops.counted(
      dropped: dropped,
      shown: counts ? shown : null,
      seeks: seeks,
    );
    expect(ask(windows.first.$2 != null), isFalse);
    return [
      for (final (index, (lost, drawn)) in windows.indexed)
        () {
          dropped += lost;
          shown += drawn ?? 0;
          if (seeksIn.contains(index)) seeks++;
          return ask(drawn != null);
        }(),
    ];
  }

  test('a good part of the pictures for ten seconds on end', () {
    expect(PictureDrops.window * 2, const Duration(seconds: 10));
    expect(verdicts([(40, 80), (40, 80)]), [false, true]);
    // 30 of a hundred are, and 29 aren't.
    expect(verdicts([(36, 84), (36, 84)]), [false, true]);
    expect(verdicts([(29, 71), (29, 71)]), [false, false]);
  });

  test('a bad moment is none, however bad', () {
    expect(verdicts([(120, 0), (0, 120), (120, 0), (0, 120)]), [
      false,
      false,
      false,
      false,
    ]);
    expect(verdicts([(120, 0), (0, 120), (120, 0), (120, 0)]).last, isTrue);
  });

  test('a few of very few pictures say nothing', () {
    expect(verdicts([(9, 1), (9, 1)]), [false, false]);
    expect(verdicts([(10, 1), (10, 1)]), [false, true]);
  });

  test('an engine that says only what it has dropped is judged by that', () {
    expect(verdicts([(40, null), (40, null)]), [false, true]);
    expect(verdicts([(39, null), (39, null)]), [false, false]);
  });

  test('what is dropped round a seek counts for nothing', () {
    expect(verdicts([(60, 60), (60, 60), (60, 60), (60, 60)], seeksIn: {1}), [
      false,
      false,
      false,
      true,
    ]);
  });

  test('another count, or a rest, begins anew', () {
    final drops = PictureDrops();
    bool ask(int dropped, int shown) =>
        drops.counted(dropped: dropped, shown: shown, seeks: 0);
    expect(ask(100, 1000), isFalse);
    expect(ask(160, 1060), isFalse);
    // Another film, whose count begins at nothing.
    expect(ask(60, 60), isFalse);
    expect(ask(120, 120), isFalse);
    drops.startOver();
    expect(ask(180, 180), isFalse);
    expect(ask(240, 240), isFalse);
    expect(ask(300, 300), isTrue);
  });

  test('how tall a picture is, in the sense of "1080p"', () {
    expect(linesOfPicture(null), isNull);
    expect(linesOfPicture(Size.zero), isNull);
    expect(linesOfPicture(const Size(1920, 1080)), 1080);
    expect(linesOfPicture(const Size(1920, 800)), 1080);
    expect(linesOfPicture(const Size(1080, 1920)), 1080);
    expect(linesOfPicture(const Size(1440, 1080)), 1080);
    expect(linesOfPicture(const Size(3840, 1600)), 2160);
  });

  test('how tall a source is by its label', () {
    int? lines(String label) =>
        linesOfSource(StreamResult(url: 'https://a.test/a', source: label));
    expect(lines('One 4K'), 2160);
    expect(lines('One 1080p'), 1080);
    expect(lines('One 720p'), 720);
    expect(lines('One'), isNull);
  });

  test('lighter is a lower quality, and not the same one cut otherwise', () {
    expect(isLighter(720, than: 1080), isTrue);
    expect(isLighter(1080, than: 1088), isFalse);
    expect(isLighter(1080, than: 1080), isFalse);
    expect(isLighter(2160, than: 1080), isFalse);
    expect(isLighter(null, than: 1080), isFalse);
  });
}
