import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'harness.dart';
import 'origin.dart';

/// Has the origin send a live feed of this [kind], and gives its address once
/// its window is full. It ends with the test.
Future<Uri> startFeed(String kind, String tag) async {
  await resetOrigin();
  addTearDown(resetOrigin);
  await tellOrigin('live', {'kind': kind, 'secs': '400'});
  final path = switch (kind) {
    'hls-ladder' => 'live/1080/index.m3u8',
    'dash-ladder' => 'live/manifest.mpd',
    _ => 'live/index.m3u8',
  };
  await untilOnAir(mediaUri(tag, path));
  return mediaUri(tag, kind == 'hls-ladder' ? 'live/master.m3u8' : path);
}

/// Until the feed at [uri] has its whole window. From then on an HLS playlist
/// lets go of its first segment each time that it comes again. That shows that it
/// is a channel's: until then it may be that of a film without its last line.
Future<void> untilOnAir(Uri uri) => waitUntil(
  () async => _segments(await fetchText(uri) ?? '') >= 6,
  orSay: () => 'no live feed',
  limit: const Duration(seconds: 90),
);

/// Fails when a snapshot moved Dart's clock back, or far on, while it played.
/// Between two snapshots that clock runs by itself. It looks at what was said
/// from the place [from] on, and before [until].
void expectSteady(Harness player, String what, {int from = 0, int? until}) {
  final said = player.said
      .take(until ?? player.said.length)
      .skip(from)
      .whereType<PlayerSnapshot>()
      .toList();
  var back = Duration.zero;
  var on = Duration.zero;
  for (final (index, it) in said.indexed.skip(1)) {
    final before = said[index - 1];
    if (!before.clock.playing || !it.clock.playing) continue;
    final moved =
        it.clock.anchor - before.clock.positionAt(it.clock.anchorMicros);
    if (moved < -back) back = -moved;
    if (moved > on) on = moved;
    if (moved.abs() > const Duration(milliseconds: 100)) {
      final since = it.clock.anchorMicros - before.clock.anchorMicros;
      debugPrint(
        'CLOCK $what: at ${it.clock.anchor} by ${moved.inMilliseconds} ms, '
        '${since ~/ 1000} ms after the last snapshot',
      );
    }
  }
  debugPrint('CLOCK $what: set back by $back and on by $on at most');
  // Less than a viewer sees in a bar, and nothing that a saved place minds.
  expect(back, lessThan(const Duration(milliseconds: 400)), reason: what);
  expect(on, lessThan(const Duration(milliseconds: 1000)), reason: what);
}

/// How many segments the playlist or manifest [text] names.
int _segments(String text) {
  if (text.startsWith('#EXTM3U')) return '#EXTINF'.allMatches(text).length;
  // DASH says how often each length comes again. The first timeline is enough.
  return RegExp(r'<S [^>]*?(?:r="(\d+)")?\s*/>')
      .allMatches(text.split('</SegmentTimeline>').first)
      .fold<int>(0, (sum, it) => sum + 1 + int.parse(it[1] ?? '0'));
}
