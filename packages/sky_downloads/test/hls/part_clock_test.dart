// What the clock says where a part begins (plan 5D, R5).
import 'dart:typed_data';

import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:sky_downloads/src/hls/part_clock.dart';
import 'package:sky_downloads/src/testing/small_media.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

Uint8List _ts(Map<int, int> times) => smallTs([
  for (final MapEntry(key: pid, value: time) in times.entries)
    SmallTrack(pid, [moment(1, time)]),
]);

void main() {
  const tenSeconds = 900000;

  for (final isMp4 in [false, true]) {
    test('${isMp4 ? 'an mp4' : 'a TS'} says it, also one that is cut in its '
        'middle', () {
      final stream = SmallStream(isMp4: isMp4, clock: 10, breaksAt: {2});
      int? of(Uint8List bytes) =>
          clockOf(StreamPart(bytes, head: isMp4 ? stream.head : null));
      expect(of(stream.picture(0)), tenSeconds);
      expect(of(stream.picture(1)), tenSeconds + 36000);
      expect(of(stream.picture(2)), 2 * tenSeconds);
      final whole = stream.picture(1);
      expect(
        of(Uint8List.sublistView(whole, 0, whole.length - 300)),
        tenSeconds + 36000,
      );
      // Behind a picture's header, as some sites hide it.
      expect(
        of(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, ...whole])),
        tenSeconds + 36000,
      );
    });
  }

  test('the earliest of the tracks counts', () {
    final part = _ts({0x100: 7200, 0x101: 3600});
    expect(clockOf(StreamPart(part)), 3600);
    // The clock goes round between the two.
    final late = _ts({0x100: 1800, 0x101: (1 << 33) - 1800});
    expect(clockOf(StreamPart(late)), (1 << 33) - 1800);
  });

  test('a page, nothing, and a header that is none say nothing', () {
    final page = Uint8List.fromList('<html>nothing here</html>'.codeUnits);
    expect(clockOf(StreamPart(page)), isNull);
    expect(clockOf(StreamPart(Uint8List(0))), isNull);
    expect(
      clockOf(StreamPart(SmallStream(isMp4: true).picture(0), head: page)),
      isNull,
    );
  });
}
