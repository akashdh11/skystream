import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/test_server.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'trial.dart';

/// What only our own FFmpeg and mpv do with an HLS playlist: the patches of
/// 26 December (NP-04, "Live"). `test/engine/real_lists_test.dart` has all of it.
/// Here it is seen once with the library that this system gets.
final lists = [
  Check('a mark before the first line, and a first quality that is gone', (
    it,
  ) async {
    final lists = {
      '/film.m3u8': '\uFEFF\n\r\n${_qualities(['none', 'list', 'none'])}',
      '/list.m3u8': '\uFEFF${_film()}',
    };
    final server = await serve((request, response) async {
      final list = lists[request.uri.path];
      if (list == null) response.statusCode = HttpStatus.notFound;
      response.write(list ?? '');
    });
    await it.open('$server/film.m3u8');
    final picture = await it.until('it plays', () => it.now.clock.playing);
    expect(it.now.duration.inSeconds, 600);
    expect(it.now.isLive, isFalse);
    await it.lands(300);
    await it.playsOn(3);
    expect(it.events.where(isAnEnd), isEmpty);
    return {'picture': picture};
  }),
  Check('twelve playlists that take 400 ms each', (it) async {
    var (now, most) = (0, 0);
    final server = await serve((request, response) async {
      final path = request.uri.path;
      if (path == '/film.m3u8') {
        return response.write(
          _qualities([for (var i = 0; i < 12; i++) 'list$i']),
        );
      }
      most = max(most, ++now);
      await waitFor(400);
      now--;
      response.write(_film());
    });
    await it.open('$server/film.m3u8');
    // One after the other they alone take five seconds.
    final picture = await it.until('it plays', () => it.now.clock.playing);
    expect(most, 6);
    expect(picture, lessThan(4.5));
    await it.playsOn(3);
    return {'picture': picture};
  }),
  Check('a channel whose link does not say that it is one', (it) async {
    final since = Stopwatch()..start();
    int first() => 10 + since.elapsed.inSeconds ~/ 6;
    final server = await serve((request, response) async {
      response.write(_film(first: first(), count: 5, isWhole: false));
    });
    // Begun as a film is. Its list doesn't have that part any more, but a film may
    // count from any number on: it shows as the list drops the next one.
    await it.open('$server/film.m3u8', start: 0);
    final picture = await it.until('it plays', () => it.now.clock.playing);
    final known = await it.until('it is live', () => it.now.isLive, atMost: 15);
    expect(it.now.duration, Duration.zero);
    expect(it.now.isSeekable, isTrue);
    expect(it.now.liveOffset!.inSeconds, lessThan(25));
    it.forget();
    await it.playsOn(15);
    expect(it.states.toSet(), {PlaybackState.ready});
    return {'picture': picture, 'known': known};
  }),
  Check('a film whose playlist lacks its last line', (it) async {
    final server = await serve((request, response) async {
      response.write(_film(count: 20, number: 5, isWhole: false));
    });
    await it.open('$server/film.m3u8', start: 0);
    await it.until('it plays', () => it.now.clock.playing);
    expect(it.position, lessThan(2));
    expect(it.now.duration, Duration.zero);
    final known = await it.until(
      'it has a length',
      () => it.now.duration > Duration.zero,
      // Three of its parts, and it is fetched again for each second one at least.
      atMost: 45,
    );
    expect(it.now.duration.inSeconds, 120);
    expect(it.now.isLive, isFalse);
    await it.lands(100);
    await it.until('it ends', () => it.now.state == PlaybackState.ended);
    expect(it.failures, isEmpty);
    return {'known': known};
  }),
];

/// The film of the test server from its [first] part on, six seconds each. They
/// count from [number] on.
String _film({
  int first = 0,
  int count = 100,
  int number = 0,
  bool isWhole = true,
}) => [
  '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6',
  '#EXT-X-MEDIA-SEQUENCE:${number + first}',
  for (var i = first; i < min(first + count, 100); i++)
    '#EXTINF:6.0,\n'
        '${testServer.resolve('hls/v480/seg${'$i'.padLeft(3, '0')}.ts')}',
  if (isWhole) '#EXT-X-ENDLIST',
  '',
].join('\n');

/// A playlist that names those at [names], from the least quality up.
String _qualities(List<String> names) => [
  '#EXTM3U',
  for (final (i, name) in names.indexed)
    '#EXT-X-STREAM-INF:BANDWIDTH=${1700000 + i * 1000},RESOLUTION=854x480\n'
        '$name.m3u8',
  '',
].join('\n');
