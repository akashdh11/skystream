@Timeout(Duration(minutes: 1))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/sky_player_mpv.dart';

import 'real_mpv.dart';

final _parts = p.absolute('../../tool/qoe/media/hls/v480');

Object get _skip => skipWithoutLibmpv != false
    ? skipWithoutLibmpv
    : File('$_parts/seg000.ts').existsSync()
    ? false
    : 'Run tool/qoe/mkmedia.sh, which makes a stream in parts.';

const _clock = 1 << 33;

/// Where the film's own clock stands at its beginning: at 1.4 s.
const _begins = 126000;

/// The film of the QoE suite in 480p, ten minutes in parts of 6 s, with a
/// subtitle in parts of 6 s whose lines this makes: one every 4 s, up for 3 s.
class _Film {
  _Film._(this._server, this._map, this._from, this._ahead, this._order);

  /// [map] is the line behind `X-TIMESTAMP-MAP=`. The first line comes at
  /// [from], and the times written beside the lines are [ahead] seconds more
  /// than the film's. [order] is the parts one after the other, with null for a
  /// break after which the clock is another.
  static Future<_Film> serve({
    String? map = 'MPEGTS:$_begins,LOCAL:00:00:00.000',
    int from = 0,
    int ahead = 0,
    List<int?>? order,
  }) async =>
      _Film._(await _listen(), map, from, ahead, order ?? _whole).._go();

  static final _whole = List<int?>.generate(100, (part) => part);

  static Future<HttpServer> _listen() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    return server;
  }

  void _go() => _server.listen(_answer);

  final HttpServer _server;
  final String? _map;
  final int _from;
  final int _ahead;
  final List<int?> _order;

  /// The parts of the subtitle that were asked for.
  final asked = <int>[];

  String get url => 'http://127.0.0.1:${_server.port}/master.m3u8';

  Future<void> _answer(HttpRequest request) async {
    final name = request.uri.pathSegments.last;
    final response = request.response;
    if (name.endsWith('.ts')) {
      await response.addStream(File('$_parts/$name').openRead());
    } else if (name.endsWith('.aac')) {
      response.add(_sound(int.parse(name.substring(3, 6))));
    } else if (name.endsWith('.vtt')) {
      final part = int.parse(name.substring(3, 6));
      asked.add(part);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      response.write(_part(part));
    } else {
      final list = switch (request.uri.path) {
        '/master.m3u8' =>
          '#EXTM3U\n#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="English",'
              'LANGUAGE="en",URI="s/index.m3u8"\n#EXT-X-STREAM-INF:'
              'BANDWIDTH=1700000,SUBTITLES="s"\nv/index.m3u8\n',
        '/s/index.m3u8' => subtitleList(),
        _ => filmList(),
      };
      if (list == null) response.statusCode = HttpStatus.notFound;
      response.write(list ?? '');
    }
    await response.close();
  }

  String? subtitleList() => listOf('vtt');

  String filmList() => listOf('ts');

  String listOf(String kind) => [
    '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6',
    for (final part in _order)
      part == null ? '#EXT-X-DISCONTINUITY' : _entry(part, kind),
    '#EXT-X-ENDLIST\n',
  ].join('\n');

  static String _entry(int part, String kind) =>
      '#EXTINF:6.0,\nseg${'$part'.padLeft(3, '0')}.$kind';

  String _part(int part) => [
    'WEBVTT\n${_map == null ? '' : 'X-TIMESTAMP-MAP=$_map\n'}',
    for (var at = 0; at < 600; at += 4)
      if (at >= _from && at < part * 6 + 6 && at + 3 > part * 6)
        '${_time(at + _ahead)} --> ${_time(at + _ahead + 3)}\nline at $at\n',
  ].join('\n');

  static String _time(int seconds) {
    final time = '${Duration(seconds: seconds)}'.padLeft(15, '0');
    return time.substring(0, time.length - 3);
  }
}

/// The same as a radio station sends it: no picture, and silence in AAC whose
/// parts name their time in a tag (RFC 8216, 3.4).
final class _Radio extends _Film {
  _Radio._(HttpServer server)
    : super._(server, 'MPEGTS:$_begins,LOCAL:00:00:00.000', 0, 0, _Film._whole);

  static Future<_Radio> serve() async => _Radio._(await _Film._listen()).._go();

  @override
  String filmList() => listOf('aac');
}

/// The list of its subtitle says that each part is twice as long as it is.
final class _Stretched extends _Film {
  _Stretched._(HttpServer server)
    : super._(server, 'MPEGTS:$_begins,LOCAL:00:00:00.000', 0, 0, _Film._whole);

  static Future<_Stretched> serve() async =>
      _Stretched._(await _Film._listen()).._go();

  @override
  String subtitleList() => super
      .listOf('vtt')
      .replaceAll('#EXTINF:6.0,', '#EXTINF:12.0,')
      .replaceAll('DURATION:6', 'DURATION:12');
}

/// It goes on while it is watched. Its subtitle's list is there once, for
/// whoever opens it, and has one part.
final class _Live extends _Film {
  _Live._(HttpServer server)
    : super._(server, 'MPEGTS:$_begins,LOCAL:00:00:00.000', 0, 0, _Film._whole);

  static Future<_Live> serve() async => _Live._(await _Film._listen()).._go();

  final _clock = Stopwatch()..start();
  int askedForList = 0;

  @override
  String filmList() => _window('ts', parts: 5);

  @override
  String? subtitleList() =>
      askedForList++ == 0 ? _window('vtt', parts: 1) : null;

  String _window(String kind, {required int parts}) {
    final first = _clock.elapsed.inSeconds ~/ 6;
    return [
      '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6',
      '#EXT-X-MEDIA-SEQUENCE:$first',
      for (var part = first; part < first + parts; part++)
        _Film._entry(part, kind),
      '',
    ].join('\n');
  }
}

/// Six seconds of silence, whose tag says where they are on the film's clock.
List<int> _sound(int part) {
  const owner = 'com.apple.streaming.transportStreamTimestamp\x00';
  const inFrame = owner.length + 8;
  final time = ByteData(8)..setUint64(0, _begins + part * 6 * 90000);
  // AAC-LC, 48 kHz, two channels, 1024 samples in 16 bytes.
  const frame = [
    ...[0xff, 0xf1, 0x4c, 0x80, 0x02, 0x1f, 0xfc],
    ...[0x21, 0x00, 0x49, 0x90, 0x02, 0x19, 0x00, 0x23, 0x80],
  ];
  return [
    ...ascii.encode('ID3'),
    ...[4, 0, 0, 0, 0, 0, inFrame + 10],
    ...ascii.encode('PRIV'),
    ...[0, 0, 0, inFrame, 0, 0],
    ...ascii.encode(owner),
    ...time.buffer.asUint8List(),
    for (var i = 0; i < 6 * 48000 ~/ 1024; i++) ...frame,
  ];
}

/// What [mpv] says of [name], or null while it says nothing.
Future<String?> _tell(MpvClient mpv, String name) async {
  try {
    return (await mpv.getProperty(name))?.toString();
  } on MpvException {
    return null;
  }
}

/// Where [mpv] stands.
Future<double?> _place(MpvClient mpv) async =>
    double.tryParse(await _tell(mpv, 'time-pos') ?? '');

/// A real mpv with the subtitle of [film] on, standing at [start].
Future<MpvClient> _open(_Film film, {String start = '0'}) async {
  final mpv = await startMpv({
    'vo': 'null',
    'ao': 'null',
    'pause': 'yes',
    'start': start,
    'sid': '1',
    // So that a jump asks the server again.
    'cache-secs': '6',
    'demuxer-readahead-secs': '6',
    'demuxer-seekable-cache': 'no',
  });
  await mpv.command(['loadfile', film.url]);
  return mpv;
}

/// Waits until a line is up where [mpv] stands: [text], from [from] on.
Future<void> _shows(MpvClient mpv, String text, double from) async {
  await waitUntil('a line is up', () async {
    return (await _tell(mpv, 'sub-text') ?? '') != '';
  });
  expect(await mpv.getProperty('sub-text'), text);
  final start = double.parse('${await mpv.getProperty('sub-start')}');
  expect(start, closeTo(from, 0.01));
}

// Our patch ffmpeg-hls-subtitles.patch, on a real mpv.
void main() {
  group('A line of a stream comes when it is due', skip: _skip, () {
    test('by the clock that its part names', () async {
      final film = await _Film.serve();
      final mpv = await _open(film, start: '41');
      await _shows(mpv, 'line at 40', 40);
    });

    test('also where the clock and the lines begin elsewhere', () async {
      final film = await _Film.serve(
        map: 'LOCAL:00:00:20.000,MPEGTS:${_begins + 5 * 90000}',
        ahead: 15,
      );
      final mpv = await _open(film, start: '41');
      await _shows(mpv, 'line at 40', 40);
    });

    test('also where that clock has begun anew, after 26 hours', () async {
      final film = await _Film.serve(
        map: 'MPEGTS:${_clock + _begins - 2 * 90000},LOCAL:00:00:00.000',
        ahead: 2,
      );
      final mpv = await _open(film, start: '41');
      await _shows(mpv, 'line at 40', 40);
    });

    test(
      'also where its own times count in days, as in live streams',
      () async {
        const days = 100 * 3600;
        final film = await _Film.serve(
          map: 'LOCAL:00:00:00.000,MPEGTS:${(_begins - days * 90000) % _clock}',
          ahead: days,
        );
        final mpv = await _open(film);
        await _shows(mpv, 'line at 0', 0);
      },
    );

    test("and by the film's clock from zero where a part names none", () async {
      final mpv = await _open(await _Film.serve(map: null), start: '41');
      await _shows(mpv, 'line at 40', 38.6);
    });
  });

  test('after a jump, lines come however late the first one was', skip: _skip, () async {
    final film = await _Film.serve(from: 44);
    // The first part that was read had no line, so the first one is 44 s late.
    final mpv = await _open(film);
    await waitUntil('the film is there', () async => await _place(mpv) != null);
    await mpv.setProperty('pause', 'no');
    await waitUntil('the film has read the first line', () async {
      return film.asked.contains(7);
    });
    await mpv.setProperty('pause', 'yes');
    await mpv.command(['seek', '302', 'absolute']);
    await _shows(mpv, 'line at 300', 300);
  });

  test(
    "a passage without a line doesn't hold the film up",
    skip: _skip,
    () async {
      final film = await _Film.serve(from: 500);
      final mpv = await _open(film);
      await mpv.setProperty('pause', 'no');
      await waitUntil(
        'the film plays',
        () async => (await _place(mpv) ?? 0) > 2,
      );
      // Not all of the eighty that have no line.
      expect(film.asked.length, lessThan(8));
    },
  );

  test('also behind breaks, each with a clock of its own', skip: _skip, () async {
    // Four breaks of 36 s, one every minute. The film's own clock doesn't count
    // them, so behind the fourth it is 144 s behind the playlist.
    final film = await _Film.serve(
      order: [
        for (var part = 0; part < 100; part++) ...[
          if (part case 10 || 20 || 30 || 40) ...[
            null,
            90,
            91,
            92,
            93,
            94,
            95,
            null,
          ],
          part,
        ],
      ],
    );
    final mpv = await _open(film);
    await waitUntil('the film is there', () async => await _place(mpv) != null);
    await mpv.command(['seek', '402', 'absolute']);
    await waitUntil('the film stands there', () async {
      return (await _place(mpv) ?? 0) > 401 &&
          await _tell(mpv, 'seeking') == 'false';
    });
    await _shows(mpv, 'line at 400', 400);
  });

  test(
    'also where their list says that its parts are longer',
    skip: _skip,
    () async {
      final mpv = await _open(await _Stretched.serve());
      await mpv.setProperty('speed', '6');
      await mpv.setProperty('pause', 'no');
      await waitUntil("the tenth part's line is up", () async {
        return await _tell(mpv, 'sub-text') == 'line at 56';
      });
    },
  );

  test(
    'also with sound alone, whose parts name their time',
    skip: _skip,
    () async {
      final mpv = await _open(await _Radio.serve());
      await mpv.setProperty('speed', '4');
      await mpv.setProperty('pause', 'no');
      await waitUntil('its fourth part has its line', () async {
        return await _tell(mpv, 'sub-text') == 'line at 20';
      });
    },
  );

  test(
    'a live film goes on without a subtitle that fails',
    skip: _skip,
    () async {
      final film = await _Live.serve();
      final mpv = await _open(film);
      await mpv.setProperty('pause', 'no');
      double? from;
      await waitUntil('the film plays for eight seconds', () async {
        final at = await _place(mpv);
        if (at != null) from ??= at;
        return at != null && at > from! + 8;
      });
      // At most twice for each part, as every live list.
      expect(film.askedForList, inInclusiveRange(2, 6));
    },
  );
}
