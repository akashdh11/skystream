import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// The player's panel stands over one side of the film. Pictures, and the lines of
// a file with styles of its own, are laid into the room beside it
// (tool/patches/mpv-sub-room.patch). The film is 1280 wide, and the panel 480.
void main() {
  group('on a real mpv, beside a panel', skip: skipWithoutFilms, () {
    late Directory films;
    late Evening it;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_room');
      File(p.join(films.path, 'line.ass'))
          .writeAsStringSync(_script('{\\an2}Low words', '{\\an8}High words'));
      File(p.join(films.path, 'long.ass'))
          .writeAsStringSync(_script('All of these words. ' * 5));
      File(p.join(films.path, 'sign.ass')).writeAsStringSync(
        _script('{\\an5\\pos(960,540)\\p1}m 0 0 l 180 0 180 90 0 90{\\p0}'),
      );
      final made = await Process.run('python3', [
        ...['-B', p.absolute('../../tool/qoe/accept.py'), 'pgs'],
        p.join(films.path, 'pgs.sup'),
      ]);
      if (made.exitCode != 0) fail('${made.stderr}');
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'color=black:size=1280x720:rate=25'],
        ...['-i', 'line.ass', '-i', 'long.ass', '-i', 'sign.ass'],
        ...['-i', 'pgs.sup', '-t', '20', '-map', '0', '-map', '1'],
        ...['-map', '2', '-map', '3', '-map', '4', '-c:v', 'libx264'],
        ...['-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:s', 'copy'],
        // Or every line but the first stands in the file ten seconds late.
        ...['-max_interleave_delta', '0', 'film.mkv'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    setUp(() async {
      it = await evening(films);
      await it.open('/film.mkv');
      await it.until('it plays', () => it.position > 2.5);
      await it.engine.pause();
    });

    /// What is drawn between two heights of the film, or null where nothing is.
    Future<Rect?> look({int from = 0, int to = 720}) async {
      final path = p.join(films.path, 'seen.png');
      await it.client.command(['screenshot-to-file', path, 'subtitles']);
      final gray = Uint8List.fromList(
        await _decoded(['-i', path, '-pix_fmt', 'gray']),
      );
      expect(gray, hasLength(1280 * 720));
      var (left, right, top, bottom) = (1280, -1, 720, -1);
      for (var i = from * 1280; i < to * 1280; i++) {
        if (gray[i] < 120) continue;
        final (x, y) = (i % 1280, i ~/ 1280);
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
      if (right < 0) return null;
      return .fromLTRB(left + 0, top + 0, right + 1, bottom + 1);
    }

    Future<Rect> drawn({int from = 0, int to = 720}) async {
      final seen = await look(from: from, to: to);
      if (seen == null) fail('Nothing is drawn from $from to $to. $it');
      return seen;
    }

    /// Its lines are there once they have been read from the film.
    Future<void> select(int number) async {
      await it.engine.selectTrack(TrackRef(TrackType.text, 's:$number'));
      for (var i = 0; i < 40 && await look() == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    Future<void> beside({double left = 0, double right = 0}) =>
        it.engine.setSubtitleInsets(
          leftFraction: left / 1280,
          rightFraction: right / 1280,
        );

    /// [now] is [before] at 5/8 of its size, in the middle of the room that is
    /// [from] there.
    void isFitted(Rect now, Rect before, {double from = 0, bool isLow = true}) {
      const scale = 800 / 1280;
      expect(now.center.dx, closeTo(from + before.center.dx * scale, 3));
      expect(now.width, closeTo(before.width * scale, 4));
      expect(now.height, closeTo(before.height * scale, 4));
      isLow
          ? expect(720 - now.bottom, closeTo((720 - before.bottom) * scale, 3))
          : expect(now.top, closeTo(before.top * scale, 3));
    }

    test('a picture', timeout: inRealTime, () async {
      await select(4);
      final before = await drawn();
      await beside(right: 480);
      isFitted(await drawn(), before);
      await beside(left: 480);
      isFitted(await drawn(), before, from: 480);
      await beside();
      expect(await drawn(), before);
      expect(it.told, isEmpty, reason: '$it');
    });

    test(
      'goes up with the bars by as much as without a panel',
      timeout: inRealTime,
      () async {
        await select(4);
        await beside(right: 480);
        final low = await drawn();
        await it.engine.setSubtitleInsets(
          bottomFraction: 0.2,
          rightFraction: 480 / 1280,
        );
        final risen = await drawn();
        expect(risen.left, low.left);
        expect(low.top - risen.top, closeTo(0.2 * 720, 2));
      },
    );

    test('lines with a style, low and high', timeout: inRealTime, () async {
      await select(1);
      final low = await drawn(from: 360);
      final high = await drawn(to: 360);
      await beside(right: 480);
      isFitted(await drawn(from: 360), low);
      isFitted(await drawn(to: 360), high, isLow: false);
      await beside(left: 480);
      isFitted(await drawn(from: 360), low, from: 480);
      await beside();
      expect(await drawn(from: 360), low);
    });

    test('a long one goes on below', timeout: inRealTime, () async {
      await select(2);
      await beside(right: 480);
      final now = await drawn();
      expect(now.left, greaterThan(0));
      expect(now.right, lessThan(800));
      expect(now.center.dx, closeTo(400, 4));
    });

    test('a sign stays on the film', timeout: inRealTime, () async {
      await select(3);
      final before = await drawn();
      expect(before.center.dx, closeTo(640, 2));
      await beside(right: 480);
      expect(await drawn(), before);
      await beside(left: 480);
      expect(await drawn(), before);
    });
  });
}

/// A file with styles, in which each of the lines shows all the time.
String _script(String line, [String? second]) =>
    '''
[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080
WrapStyle: 0

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Own,Arial,80,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,1,0,0,0,100,100,0,0,1,0,0,2,40,40,40,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
${[line, ?second].map((words) => 'Dialogue: 0,0:00:00.00,0:00:20.00,Own,,0,0,0,,$words').join('\n')}
''';

/// What ffmpeg makes of it, as bare pixels.
Future<List<int>> _decoded(List<String> arguments) async {
  final made = await Process.run('ffmpeg', [
    ...['-nostdin', '-hide_banner', '-loglevel', 'error'],
    ...[...arguments, '-f', 'rawvideo', '-'],
  ], stdoutEncoding: null);
  if (made.exitCode != 0) fail('${made.stderr}');
  return made.stdout as List<int>;
}
