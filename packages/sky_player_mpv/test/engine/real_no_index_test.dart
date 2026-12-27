import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'real_evening.dart';

// Nothing in this film says where in it something is. mpv reads all that lies
// before a place to find it, in a single seek. The app tells such a source from a
// dead one by what stats() says of the line, so that has to go on meanwhile
// (tool/patches/mpv-still-reads.patch).
void main() {
  test(
    'on a real mpv, the line is measured on the way through a film without an '
    'index',
    skip: skipWithoutFilms,
    () async {
      final films = await Directory.systemTemp.createTemp('sky_no_index');
      addTearDown(() => films.delete(recursive: true));
      await makeWithFfmpeg(films.path, const [
        ...['-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=25'],
        ...['-t', '60', '-c:v', 'libx264', '-preset', 'ultrafast'],
        ...['-pix_fmt', 'yuv420p', '-g', '50', '-b:v', '2M', '-minrate', '2M'],
        ...['-maxrate', '2M', '-bufsize', '2M', '-x264-params', 'nal-hrd=cbr'],
        'film.mkv',
      ]);
      final film = File(p.join(films.path, 'film.mkv'));
      expect(_takeOutIndex(film), 2, reason: 'its entry and the index itself');

      final it = await evening(films);
      it.server.rate = 6000000;
      await it.open('/film.mkv');
      await it.until('it plays', () => it.position > 0.5);
      await it.engine.seekTo(const Duration(seconds: 55));

      final seen = <int>[];
      final watch = Stopwatch()..start();
      while (it.position < 54 ||
          it.engine.current.state != PlaybackState.ready) {
        expect(watch.elapsed, lessThan(const Duration(seconds: 80)));
        // As often as the app asks. mpv counts once a second.
        await Future<void>.delayed(const Duration(seconds: 2));
        final told = (await it.engine.stats()).extra['networkBytesPerSecond'];
        seen.add(int.parse(told ?? '-1'));
      }
      expect(it.told.whereType<Failed>(), isEmpty, reason: '$it');
      expect(seen.length, greaterThan(5), reason: 'it had a long way: $seen');
      // The first can be from before the jump.
      final onTheWay = seen.sublist(1, seen.length - 1);
      expect(onTheWay.toSet(), hasLength(onTheWay.length), reason: '$seen');
      expect(onTheWay, everyElement(greaterThan(300000)), reason: '$seen');
    },
  );
}

/// The index of a Matroska file, and its entry in the list at the head, get a
/// name that nobody knows. Tells how often it was there.
int _takeOutIndex(File file) {
  final Uint8List bytes = file.readAsBytesSync();
  var found = 0;
  for (var i = 0; i + 3 < bytes.length; i++) {
    if (bytes[i] == 0x1C &&
        bytes[i + 1] == 0x53 &&
        bytes[i + 2] == 0xBB &&
        bytes[i + 3] == 0x6B) {
      bytes[i + 3] = 0x6C;
      found++;
    }
  }
  file.writeAsBytesSync(bytes);
  return found;
}
