@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/sky_player_mpv.dart';

import 'real_mpv.dart';

final _media = p.absolute('../../tool/qoe/media');

Object get _skip => skipWithoutLibmpv != false
    ? skipWithoutLibmpv
    : File('$_media/dash/manifest.mpd').existsSync()
    ? false
    : 'Run tool/qoe/mkmedia.sh, which makes a film of ten minutes over DASH.';

/// The film over DASH, and which of its parts were asked for.
final class _Film {
  _Film._(this._port);

  static Future<_Film> serve() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final film = _Film._(server.port);
    server.listen((request) async {
      film.asked.add(request.uri.path.substring(1));
      final file = File('$_media/dash${request.uri.path}');
      if (file.existsSync()) {
        request.response.add(await file.readAsBytes());
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    return film;
  }

  final int _port;
  final List<String> asked = [];

  String get address => 'http://127.0.0.1:$_port/manifest.mpd';
}

/// The film's last seconds, stopped, once all of it to the end has been read.
Future<MpvClient> _readToItsEnd(
  _Film film, [
  Map<String, String> options = const {},
]) async {
  final mpv = await startMpv({
    'pause': 'yes',
    'keep-open': 'yes',
    'start': '585',
    'cache': 'yes',
    'demuxer-readahead-secs': '60',
    'cache-secs': '60',
    ...options,
  });
  await play(mpv, film.address);
  await waitUntil('it has been read to its end', () async {
    final cache = await mpv.getProperty('demuxer-cache-state');
    return cache is Map && cache['eof-cached'] == true;
  });
  return mpv;
}

Future<double> _time(MpvClient mpv, String property) async {
  try {
    return (await mpv.getProperty(property) as num?)?.toDouble() ?? -1;
  } on MpvException {
    return -1;
  }
}

/// Goes back to 100 s, which isn't in the cache, and waits until the film plays
/// on there by its [clocks].
Future<void> _goesOnAt100(MpvClient mpv, List<String> clocks) async {
  await mpv.command(['seek', '100', 'absolute']);
  await mpv.setProperty('pause', 'no');
  await waitUntil('the film goes on there', () async {
    for (final clock in clocks) {
      final at = await _time(mpv, clock);
      if (at < 103 || at > 135) return false;
    }
    return true;
  });
}

// FFmpeg 9.1 switched a track off for good once its last part was read. A film
// is read ahead, so that is long before it is over.
void main() {
  group('A film over DASH that was read to its end goes on further back', () {
    test('with its picture and its sound', skip: _skip, () async {
      final mpv = await _readToItsEnd(await _Film.serve());
      await _goesOnAt100(mpv, const ['time-pos', 'audio-pts']);
    });

    test('with sound alone', skip: _skip, () async {
      final mpv = await _readToItsEnd(await _Film.serve(), {'vid': 'no'});
      await _goesOnAt100(mpv, const ['audio-pts']);
    });

    test('and without the sound that was switched off', skip: _skip, () async {
      final film = await _Film.serve();
      final mpv = await _readToItsEnd(film, {'aid': 'no'});
      film.asked.clear();
      await _goesOnAt100(mpv, const ['time-pos']);
      expect(film.asked, everyElement(contains('stream0')));
    });
  });
}
