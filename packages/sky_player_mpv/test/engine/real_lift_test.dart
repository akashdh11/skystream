import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/osd.dart' show lineLift;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// The app says how high the bars or a card are, and leaves the lines a gap over
// them. libass lifts a line by a part of what is above its margin, and so it would
// end lower than that.
void main() {
  group('on a real mpv, a lifted line', skip: skipWithoutFilms, () {
    late Directory films;
    late Evening it;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_lift');
      File(p.join(films.path, 'line.srt'))
          .writeAsStringSync('1\n00:00:00,000 --> 00:00:20,000\nHHH\n');
      File(p.join(films.path, 'line.ass')).writeAsStringSync(_styled);
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'color=black:size=1280x720:rate=25'],
        ...['-i', 'line.srt', '-i', 'line.ass', '-t', '20', '-map', '0'],
        ...['-map', '1', '-map', '2', '-c:v', 'libx264', '-preset'],
        ...['ultrafast', '-pix_fmt', 'yuv420p', '-c:s', 'copy', 'film.mkv'],
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    setUp(() async {
      it = await evening(films);
      await it.open('/film.mkv');
      await it.until('it plays', () => it.position > 1);
      await it.engine.pause();
    });

    Future<Rect> drawn() async {
      final path = p.join(films.path, 'seen.png');
      await it.client.command(['screenshot-to-file', path, 'subtitles']);
      final gray = Uint8List.fromList(
        await _decoded(['-i', path, '-pix_fmt', 'gray']),
      );
      expect(gray, hasLength(1280 * 720));
      var (left, right, top, bottom) = (1280, -1, 720, -1);
      for (var i = 0; i < gray.length; i++) {
        if (gray[i] < 120) continue;
        final (x, y) = (i % 1280, i ~/ 1280);
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
      if (right < 0) fail('Nothing is drawn. $it');
      return .fromLTRB(left + 0, top + 0, right + 1, bottom + 1);
    }

    Future<void> select(int number) async {
      await it.engine.selectTrack(TrackRef(TrackType.text, 's:$number'));
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }

    test(
      'goes up by as much as it is asked for, wherever it is',
      timeout: inRealTime,
      () async {
        await select(1);
        for (final (offset, size) in const [(.08, 1.0), (.08, 1.8), (.3, .6)]) {
          await it.engine.setSubtitleStyle(
            SubtitleStyle(bottomOffsetFraction: offset, fontScale: size),
          );
          final low = await drawn();
          for (final part in const [.1, .24]) {
            await it.engine.setSubtitleInsets(bottomFraction: part);
            expect(
              low.bottom - (await drawn()).bottom,
              closeTo(part * 720, 2),
              reason: '$part, from $offset, $size as large',
            );
          }
          await it.engine.setSubtitleInsets();
          expect(await drawn(), low, reason: 'where nobody lifts it');
        }
      },
    );

    test(
      'has room for two under the title at its highest',
      timeout: inRealTime,
      () async {
        await select(1);
        const highest = SubtitleStyle(bottomOffsetFraction: .58);
        await it.engine.setSubtitleStyle(highest);
        final low = await drawn();
        expect(720 - low.bottom, closeTo(.58 * 720, 10));
        await it.engine.setSubtitleInsets(bottomFraction: .17);
        final up = low.bottom - (await drawn()).bottom;
        expect(up, closeTo(lineLift(.17, highest) * 720, 2));
        expect(up, greaterThan(.42 * .17 * 720), reason: 'as mpv alone has it');
      },
    );

    // A picture's is in real_room_test.dart.
    test(
      'of a file with styles goes as mpv has it',
      timeout: inRealTime,
      () async {
        await select(2);
        await it.engine.setSubtitleStyle(const SubtitleStyle());
        final low = await drawn();
        await it.engine.setSubtitleInsets(bottomFraction: .24);
        // The file's own margin is 60 of 1080.
        expect(
          low.bottom - (await drawn()).bottom,
          closeTo(.24 * (1 - 60 / 1080) * 720, 2),
        );
        // The other one, chosen meanwhile, is where it belongs.
        await select(1);
        final risen = await drawn();
        await it.engine.setSubtitleInsets();
        expect((await drawn()).bottom - risen.bottom, closeTo(.24 * 720, 2));
      },
    );

    test(
      'of a file beside the film goes by what kind it is',
      timeout: inRealTime,
      () async {
        await it.engine.setSubtitleStyle(const SubtitleStyle());
        for (final (name, part) in const [
          ('line.srt', .24),
          ('line.ass', .24 * (1 - 60 / 1080)),
        ]) {
          final file = Uri.file(p.join(films.path, name));
          final isThere = await it.engine.addSubtitle(
            ExternalSubtitle(uri: file, label: name),
          );
          expect(isThere, isTrue);
          await Future<void>.delayed(const Duration(milliseconds: 700));
          final low = await drawn();
          await it.engine.setSubtitleInsets(bottomFraction: .24);
          expect(
            low.bottom - (await drawn()).bottom,
            closeTo(part * 720, 2),
            reason: name,
          );
          await it.engine.setSubtitleInsets();
        }
      },
    );
  });
}

const _styled = '''
[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Low,Arial,60,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,2,40,40,60,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:20.00,Low,,0,0,0,,HHH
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
