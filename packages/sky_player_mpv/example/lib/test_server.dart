import 'dart:convert';
import 'dart:io';

/// The test server, `tool/qoe/server.py` of this repository. Its README tells
/// how to make the films, and how to start it.
final testServer = Uri(
  scheme: 'http',
  host: const String.fromEnvironment('QOE_HOST', defaultValue: '127.0.0.1'),
  port: const int.fromEnvironment('QOE_PORT', defaultValue: 18981),
);

/// A film of the test server.
final class TestFilm {
  const TestFilm(
    this.path,
    this.what, {
    this.isLive = false,
    this.channel,
    this.keys,
  });

  /// Where it is on the server.
  final String path;
  final String what;
  final bool isLive;

  /// The kind of channel the server has to start for it.
  final String? channel;

  /// The name of its keys in the server's `accept/keys.json`.
  final String? keys;

  Uri get address => testServer.resolve('/$path');
}

const testFilms = [
  TestFilm('prog.mp4', '10 min, H.264, 5 Mbit/s'),
  TestFilm('prog.mkv', 'the same, subtitles inside'),
  TestFilm('big4k.mp4', '3 min of 4K, 25 Mbit/s'),
  TestFilm('hls/master.m3u8', '1080, 720 and 480, sounds, subtitles'),
  TestFilm('dash/manifest.mpd', '1080, 720 and 480'),
  TestFilm('live.ts', 'a channel, MPEG-TS', isLive: true),
  TestFilm(
    'live/index.m3u8',
    'a channel, the last 24 s',
    isLive: true,
    channel: 'hls',
  ),
  TestFilm(
    'live/index.m3u8',
    'a channel, the last 2 min',
    isLive: true,
    channel: 'hls-long',
  ),
  TestFilm(
    'live/master.m3u8',
    'a channel, three qualities',
    isLive: true,
    channel: 'hls-ladder',
  ),
  TestFilm(
    'live/manifest.mpd',
    'a channel, three qualities',
    isLive: true,
    channel: 'dash-ladder',
  ),
];

/// What `tool/qoe/mkaccept.sh` makes.
const acceptanceFilms = [
  TestFilm('accept/hevc_ac3.mkv', 'HEVC, AC-3 5.1'),
  TestFilm('accept/hevc_eac3.mkv', 'HEVC, E-AC-3 5.1'),
  TestFilm('accept/seekhead.mkv', 'its index is behind two jumps'),
  TestFilm('accept/hls_aes/index.m3u8', 'AES-128'),
  TestFilm('accept/dash_ck1/manifest.mpd', 'one key', keys: 'dash_ck1'),
  TestFilm('accept/dash_ck2/manifest.mpd', 'two keys', keys: 'dash_ck2'),
  TestFilm('accept/prog_20m.mp4', '20 Mbit/s'),
  TestFilm('accept/dash_20m/manifest.mpd', '20 Mbit/s'),
  TestFilm('accept/cut.mp4', 'promises 60 s, has 36'),
  TestFilm('accept/ass.mkv', 'styled subtitles'),
  TestFilm('accept/pgs.mkv', 'subtitles as pictures'),
  TestFilm('accept/sounds.mkv', 'eight codecs'),
  TestFilm('accept/hi10p.mkv', 'H.264, 10 bit, FLAC'),
  TestFilm('accept/flags.mkv', 'commentary, forced, default'),
  TestFilm('accept/sound.m4a', 'sound alone'),
  TestFilm('accept/hlg.mp4', 'HLG'),
  TestFilm('accept/tv_1080i.ts', 'interlaced, MP2'),
  TestFilm('accept/samples/Test-Jellyfin-1080p-HEVC-HDR10-5M.mp4', 'HDR10'),
  TestFilm('accept/samples/Test-Jellyfin-1080p-AV1-HDR10-5M.mp4', 'HDR10, AV1'),
  TestFilm('accept/samples/Test-Jellyfin-1080p-DV-P5.mp4', 'Dolby Vision 5'),
  TestFilm(
    'accept/samples/Test-Jellyfin-1080p-DV-P8.1.mp4',
    'Dolby Vision 8.1',
  ),
  TestFilm(
    'accept/samples/Test-Jellyfin-1080p-DV-P8.4.mp4',
    'Dolby Vision 8.4',
  ),
  TestFilm('accept/samples/vobsub.mkv', 'VobSub'),
  TestFilm('accept/samples/dvbsubtest_filter.ts', 'DVB subtitles'),
];

/// Subtitle files to add, with their language.
const testSubtitles = {
  'subs_eng.srt': 'en',
  'subs_spa.srt': 'es',
  'accept/subs_cp1251.srt': 'ru',
  'accept/styled.ass': '',
  'accept/pgs.sup': '',
};

/// What the test server answers for [path]. Throws an [HttpException] that says
/// why when it gives nothing.
Future<String> askTestServer(String path) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.getUrl(testServer.resolve(path));
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    if (response.statusCode == HttpStatus.ok) return body;
    throw HttpException('HTTP ${response.statusCode} for $path');
  } on SocketException catch (error) {
    // Its own text names a port of this side, which misleads.
    throw HttpException(error.message);
  } finally {
    client.close(force: true);
  }
}

/// Starts [film]'s channel, for ten minutes, and waits until it is on the air.
Future<void> startChannel(TestFilm film) async {
  await askTestServer('/_control/live?kind=${film.channel}&secs=600');
  for (var tries = 1; ; tries++) {
    try {
      await askTestServer('/${film.path}');
      return;
    } on HttpException {
      if (tries == 60) rethrow;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

/// The ClearKey keys of [film], each as `id:key`.
Future<String> keysOf(TestFilm film) async {
  final Object? all;
  try {
    all = jsonDecode(await askTestServer('/accept/keys.json'));
  } on FormatException {
    // Its text would hold what was read.
    throw const HttpException('keys.json is not JSON');
  }
  final keys = all is Map ? all[film.keys] : null;
  if (keys is Map) {
    return [for (final key in keys.entries) '${key.key}:${key.value}']
        .join(' ');
  }
  throw HttpException('keys.json has no ${film.keys}');
}
