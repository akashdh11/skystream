import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Many small sites send the playlist of a film from a script, as a web page:
// neither its address nor its type says what it is. FFmpeg takes it for none
// then, and mpv takes its parts for films, one behind the other.
void main() {
  group(
    'on a real mpv, from a script that says "web page"',
    skip: skipWithoutFilms,
    () {
      late Directory films;

      setUpAll(() async {
        films = await Directory.systemTemp.createTemp('sky_unnamed');
        await makeFilms(films.path);
      });
      tearDownAll(() => films.delete(recursive: true));

      /// The playlist of the film in [folder], as a script beside it sends it.
      String playlist(String folder) =>
          File('${films.path}/$folder/film.m3u8').readAsStringSync();

      for (final (words, type) in [
        ('nobody says what it is', null),
        ('the app says that it is HLS', MediaType.hls),
      ]) {
        test('a playlist is a whole film: $words', () async {
          final it = await evening(films);
          it.server.writes['/hls/play.php'] = () => playlist('hls');
          await it.open('/hls/play.php?id=5', type: type);
          await it.until('it plays', () => it.position > 1);
          expect(it.engine.current.duration.inSeconds, 120, reason: '$it');
          await it.engine.seekTo(const Duration(seconds: 60));
          await it.until('it plays there', () => it.position > 61);
          expect(it.told, isEmpty, reason: '$it');
          expect(it.states, isNot(contains(PlaybackState.ended)));
          // Some of these links work once, and mpv asks no second time.
          expect(
            it.server.asked.where((path) => path.endsWith('.php')),
            hasLength(1),
          );
        });
      }

      test('it begins where it was to, and has its qualities', () async {
        final it = await evening(films);
        it.server.writes.addAll({
          '/master.php': () =>
              '#EXTM3U\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=500000,RESOLUTION=160x90\n'
              'hls/play.php\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=320x180\n'
              'later/play.php\n',
          '/hls/play.php': () => playlist('hls'),
          '/later/play.php': () => playlist('later'),
        });
        await it.open('/master.php', start: const Duration(seconds: 40));
        await it.until('it plays', () => it.position > 41);
        expect(it.position, lessThan(50));
        expect(
          it.engine.tracks.where((it) => it.ref.type == TrackType.video).length,
          2,
          reason: '$it',
        );
        expect(it.told, isEmpty, reason: '$it');
      });

      test('a subtitle from outside goes with it', () async {
        final it = await evening(films);
        File('${films.path}/lines.srt')
            .writeAsStringSync('1\n00:00:01,000 --> 00:01:50,000\nA line\n');
        it.server.writes['/hls/play.php'] = () => playlist('hls');
        await it.open('/hls/play.php');
        await it.until('it plays', () => it.position > 1);
        final isThere = await it.engine.addSubtitle(
          ExternalSubtitle(uri: it.server.address.resolve('/lines.srt')),
        );
        expect(isThere, isTrue, reason: '$it');
        expect(
          it.engine.tracks.where((it) => it.ref.type == TrackType.text),
          hasLength(1),
          reason: '$it',
        );
      });

      test('a list of such playlists plays its first one', () async {
        final it = await evening(
          films,
          delay: const Duration(milliseconds: 60),
        );
        it.server.writes.addAll({
          '/hls/play.php': () => playlist('hls'),
          '/channels.php': () =>
              '#EXTM3U\n#EXTINF:-1,One\nhls/play.php?id=1\n'
              '#EXTINF:-1,Two\nchannel.ts\n',
        });
        await it.open('/channels.php');
        await it.until('it plays', () => it.position > 0.5);
        expect(it.server.asked, isNot(contains('/channel.ts')));
        expect(
          it.server.asked.where((path) => path == '/channels.php'),
          hasLength(1),
          reason: '$it',
        );
        expect(it.told, isEmpty, reason: '$it');
      });

      test('a list of channels stays one, and its first one plays', () async {
        for (final type in [null, MediaType.hls]) {
          final it = await evening(films);
          it.server.writes['/channels.php'] = () =>
              '#EXTM3U\n#EXTINF:-1,One\nfilm.mp4\n#EXTINF:-1,Two\nchannel.ts\n';
          await it.open('/channels.php', type: type);
          await it.until('it plays', () => it.position > 1);
          expect(it.engine.current.duration.inSeconds, 120, reason: '$it');
          expect(it.server.asked, isNot(contains('/channel.ts')));
          expect(it.told, isEmpty, reason: '$it');
          await it.end();
        }
      });
    },
  );
}
