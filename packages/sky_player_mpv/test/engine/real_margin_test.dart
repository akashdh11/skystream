import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// The player's panel stands over one side of the film, and mpv has one margin for
// both. Ours has another one for the right
// (tool/patches/mpv-margin-right.patch).
void main() {
  group('on a real mpv, a long line', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_margin');
      File(p.join(films.path, 'long.srt')).writeAsStringSync(
        '1\n00:00:00,000 --> 00:00:20,000\n${'All of these words. ' * 6}\n',
      );
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'color=black:size=1280x720:rate=25'],
        ...['-i', 'long.srt', '-t', '20', '-c:v', 'libx264'],
        ...['-preset', 'ultrafast', '-pix_fmt', 'yuv420p', '-c:s', 'srt'],
        'film.mkv',
      ]);
    });
    tearDownAll(() => films.delete(recursive: true));

    test(
      'keeps clear of a panel on either side',
      timeout: inRealTime,
      () async {
        final it = await evening(films);
        await it.open('/film.mkv');
        await it.engine.selectTrack(const TrackRef(TrackType.text, 's:1'));
        await it.until('it plays', () => it.position > 1);

        /// Where the line begins and ends, and how high it is.
        Future<(int, int, int)> drawn() async {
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
          return (left, right, bottom - top);
        }

        final (left, right, height) = await drawn();
        expect((left + right) / 2, closeTo(640, 3), reason: '$left to $right');

        // mpv's own margin of 19 is 25 pixels here.
        await it.engine.setSubtitleInsets(rightFraction: 480 / 1280);
        final (from, to, high) = await drawn();
        expect(from, greaterThanOrEqualTo(25));
        expect(to, lessThanOrEqualTo(800 - 25));
        expect((from + to) / 2, closeTo(400, 3), reason: '$from to $to');
        // It has all of what is left.
        expect(to - from, greaterThan(500));
        expect(high, greaterThan(height), reason: 'it goes on below');

        await it.engine.setSubtitleInsets(leftFraction: 480 / 1280);
        final (atLeft, atRight, _) = await drawn();
        expect(atLeft, greaterThanOrEqualTo(480 + 25));
        expect((atLeft + atRight) / 2, closeTo(880, 3));

        await it.engine.setSubtitleInsets();
        expect(await drawn(), (left, right, height));
        expect(it.told, isEmpty, reason: '$it');
      },
    );
  });
}

/// What ffmpeg makes of it, as bare pixels.
Future<List<int>> _decoded(List<String> arguments) async {
  final made = await Process.run('ffmpeg', [
    ...['-nostdin', '-hide_banner', '-loglevel', 'error'],
    ...[...arguments, '-f', 'rawvideo', '-'],
  ], stdoutEncoding: null);
  if (made.exitCode != 0) fail('${made.stderr}');
  return made.stdout as List<int>;
}
