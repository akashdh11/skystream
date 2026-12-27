import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'real_evening.dart';

/// Some HLS films have what a decoder must know before its first picture (the
/// size, the profile) at the front of their first part alone, not in each. Such
/// a film has to play when it goes on in its middle too.
///
/// It has no sound here: sound would go on where the picture doesn't.
void main() {
  group('on a real mpv', skip: skipWithoutFilms, () {
    late Directory films;

    setUpAll(() async {
      films = await Directory.systemTemp.createTemp('sky_setup');
      await makeFilms(films.path);
      await Directory('${films.path}/bare').create();
      await makeWithFfmpeg(films.path, [
        ...['-i', 'film.mp4', '-an', '-c', 'copy'],
        ...['-f', 'hls', '-hls_time', '2', '-hls_playlist_type', 'vod'],
        ...['-hls_segment_filename', 'bare/film%d.ts', 'bare/film.m3u8'],
      ]);
      await for (final part in Directory('${films.path}/bare').list()) {
        if (part is! File || !part.path.endsWith('.ts')) continue;
        if (part.path.endsWith('film0.ts')) continue;
        await part.writeAsBytes(_withoutSetup(await part.readAsBytes()));
      }
    });
    tearDownAll(() => films.delete(recursive: true));

    for (final start in [0, 60]) {
      test(
        'a film with its setup data in the first part alone plays from $start s, '
        'and after a jump',
        timeout: inRealTime,
        () async {
          final it = await evening(films);
          await it.open('/bare/film.m3u8', start: Duration(seconds: start));
          await it.until('it plays', () => it.position > start + 5, atMost: 25);

          await it.engine.seekTo(const Duration(seconds: 90));
          await it.until('it plays there', () => it.position > 95, atMost: 25);

          expect(it.told, isEmpty, reason: '$it');
        },
      );
    }

    test(
      'a later part alone has no setup data, and the first one has',
      () async {
        // Else the two tests above would say nothing.
        Future<String> widthOf(int part) async {
          final asked = await Process.run('ffprobe', [
            ...[
              '-v',
              'error',
              '-show_entries',
              'stream=width',
              '-of',
              'csv=p=0',
            ],
            '${films.path}/bare/film$part.ts',
          ]);
          return '${asked.stdout}'.trim();
        }

        expect(await widthOf(0), startsWith('480'));
        expect(await widthOf(30), anyOf(isEmpty, startsWith('0')));
      },
    );
  });
}

/// FFmpeg writes the setup data (units 7 and 8) into each part, whatever a filter
/// takes out. So they become filler here (12), which a decoder leaves aside.
List<int> _withoutSetup(List<int> part) {
  final bytes = [...part];
  for (var i = 3; i < bytes.length; i++) {
    final isUnit = bytes[i - 1] == 1 && bytes[i - 2] == 0 && bytes[i - 3] == 0;
    if (isUnit && const {7, 8}.contains(bytes[i] & 31)) bytes[i] = 12;
  }
  return bytes;
}
