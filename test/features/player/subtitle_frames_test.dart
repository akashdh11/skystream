/// Subtitle files that count the film's pictures, written as SubRip.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/subtitle_cues.dart';
import 'package:skystream/features/player/domain/subtitle_frames.dart';

/// What the app's own reader makes of [text] written as SubRip.
List<SubtitleCue>? _cues(String text, {double? frameRate}) {
  final file = subRipOfFrames(utf8.encode(text), frameRate: frameRate);
  return file == null ? null : parseSubtitles(utf8.decode(file));
}

List<(int, int)> _times(String text, {double? frameRate}) => [
  for (final cue in _cues(text, frameRate: frameRate)!)
    (cue.start.inMilliseconds, cue.end.inMilliseconds),
];

void main() {
  test('it is known by its first line', () {
    bool isIt(String text) => isTimedInFrames(utf8.encode(text));

    expect(isIt('{25}{50}Hello'), isTrue);
    expect(isIt('\u{FEFF}\r\n  {25}{}Hello'), isTrue);
    expect(isIt('{25}{50}${'long ' * 1000}\n{60}{70}more'), isTrue);
    expect(isIt('{DEFAULT}{}{C:\$00FFFF}\n{25}{50}Hello'), isTrue);
    for (final other in [
      '',
      'Encoded at {25}{50}Hello',
      'A note\n{25}{50}Hello',
      '1\n00:00:01,000 --> 00:00:02,000\n{25}{50}Hello',
      'WEBVTT\n\n00:01.000 --> 00:02.000\nHello',
      '{\\an8}Hello',
      '{DEFAULT}{}{C:\$00FFFF}\nHello',
    ]) {
      expect(isIt(other), isFalse, reason: other);
      expect(subRipOfFrames(utf8.encode(other)), isNull, reason: other);
    }
  });

  test('its pictures are counted at the rate that it names, or else at the '
      "film's, or else at the usual one", () {
    const lines = '{240}{480}Hello';
    expect(_times('{1}{1}24\n$lines', frameRate: 25), [(10000, 20000)]);
    expect(_times('{0}{0}24,000\n$lines', frameRate: 25), [(10000, 20000)]);
    expect(_times(lines, frameRate: 25), [(9600, 19200)]);
    expect(_times(lines, frameRate: 30), [(8000, 16000)]);
    // Each picture twice.
    expect(_times(lines, frameRate: 50), [(9600, 19200)]);
    for (final none in [null, 0.0, double.nan, double.infinity, 1000.0]) {
      expect(_times(lines, frameRate: none), [(10010, 20020)], reason: '$none');
    }
    // Two hours in: no error adds up.
    expect(_times('{180000}{180025}Hello', frameRate: 25), [
      (7200000, 7201000),
    ]);
  });

  test('a rate is known by its short names, and wherever the first line has '
      'it', () {
    // Two hours in, 23.98 would come more than a second early.
    const lines = '{172800}{172848}Hello';
    for (final named in [
      '{1}{1}23.976',
      '{1}{1}23.97',
      '{0}{0}23,98',
      '{1}{1}23.976 fps',
      '{1}{1}{y:b}23.976',
      '{1}{72}movie info: XVID  640x272 23.976fps 700.0 MB|/SubEdit b.4072/',
      '{1}{100}23.976',
    ]) {
      expect(_times('$named\n$lines', frameRate: 25), [
        (7207200, 7209202),
      ], reason: named);
    }
    for (final film in [23.98, 23.976, 47.952]) {
      expect(_times(lines, frameRate: film), [
        (7207200, 7209202),
      ], reason: '$film');
    }
    expect(_times('{1}{1}25 FPS\n$lines').single.$1, 6912000);
  });

  test('its first line is shown where it names no rate', () {
    List<String> shown(String first) => [
      for (final cue in _cues('$first\n{48}{72}Later')!) cue.text,
    ];
    for (final said in ['2012', '42', '24', 'At 640x272']) {
      expect(shown('{1}{24}$said'), [said, 'Later']);
    }
    expect(shown('{1}{1}23.976'), ['Later']);
  });

  test(
    'a line without an end stays until the next, and five seconds at most',
    () {
      expect(_times('{25}{}One\n{50}{}Two\n{500}{}Three', frameRate: 25), [
        (1000, 2000),
        (2000, 7000),
        (20000, 25000),
      ]);
    },
  );

  test('lines that show nothing are left out', () {
    expect(
      _times(
        '{25}{50}One\n{75}{100}\n{150}{125}Two\nx\n{200}{225}| ',
        frameRate: 25,
      ),
      [(1000, 2000)],
    );
    expect(_cues('{25}{50}\n{75}{100}|'), isNull);
  });

  test('its breaks, italics and bold are SubRip\'s, and the rest of its look '
      'is gone', () {
    String of(String line) => utf8
        .decode(subRipOfFrames(utf8.encode('{25}{50}$line'), frameRate: 25)!)
        .split('\n')
        .skip(2)
        .join('\n')
        .trimRight();

    expect(of('One|two || three'), 'One\ntwo\nthree');
    expect(of('{y:i}One|two'), '<i>One</i>\ntwo');
    expect(of('{Y:i}One|two'), '<i>One</i>\n<i>two</i>');
    expect(of('{y:b,i}One'), '<b><i>One</i></b>');
    expect(of('/One|/two'), '<i>One</i>\n<i>two</i>');
    expect(of(r'{c:$0000FF}{s:24}{f:Arial}{P:0}One'), 'One');
    expect(of('{Hello} there'), '{Hello} there');
  });

  test('a file made to be slow is read as fast as any', () {
    final watch = Stopwatch()..start();
    for (final row in [
      '{25}{50}${'{a:' * 100000}',
      '{25}{50}x${' ' * 100000}y',
      '{25}{50}${'{Y:ib}|' * 500}',
    ]) {
      subRipOfFrames(utf8.encode('{1}{24}One\n$row\n' * 20));
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    final tooLong = utf8.encode('{1}{24}One\n${'x' * largestFramesFile}');
    expect(subRipOfFrames(tooLong), isNull);
  });

  test('its letters stay as they are, in whatever encoding', () {
    List<int> written(List<int> line) => subRipOfFrames(
      [...ascii.encode('{25}{50}'), ...line],
      frameRate: 25,
    )!.sublist(ascii.encode('1\n00:00:01,000 --> 00:00:02,000\n').length);

    // Letters whose last byte looks like a blank, at a line's end.
    expect(utf8.decode(written(utf8.encode('их'))), 'их\n\n');
    expect(utf8.decode(written(utf8.encode('à'))), 'à\n\n');
    // Windows-1251, which no rule tells from others.
    expect(written([0xC4, 0xE0, 0x85, 0xA0]), [
      0xC4, 0xE0, 0x85, 0xA0, 0x0A, 0x0A, //
    ]);
  });

  test('a mark of UTF-8 stays, and UTF-16 becomes UTF-8', () {
    const text = '{25}{50}Привет';
    const mark = [0xEF, 0xBB, 0xBF];
    final marked = subRipOfFrames([...mark, ...utf8.encode(text)])!;
    expect(marked.take(3), mark);
    expect(parseSubtitles(decodeSubtitleBytes(marked))!.single.text, 'Привет');
    for (final littleEndian in [true, false]) {
      final wide = [
        for (final unit in '\u{FEFF}$text'.codeUnits)
          ...littleEndian ? [unit & 0xFF, unit >> 8] : [unit >> 8, unit & 0xFF],
      ];
      expect(isTimedInFrames(wide), isTrue);
      expect(
        parseSubtitles(utf8.decode(subRipOfFrames(wide)!))!.single.text,
        'Привет',
      );
    }
  });
}
