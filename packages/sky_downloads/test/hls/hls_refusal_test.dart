// Plan 5D, 5D-2: what of a stream can't be saved, by its lists.
import 'package:sky_downloads/src/hls/hls_list.dart';
import 'package:sky_downloads/src/hls/hls_refusal.dart';
import 'package:test/test.dart';

HlsMedia _list(String lines, {bool isWhole = true}) => readHls(
  '#EXTM3U\n$lines${isWhole ? '\n#EXT-X-ENDLIST' : ''}',
  Uri.parse('https://cdn.example/a/list.m3u8'),
) as HlsMedia;

const _part = '#EXTINF:4,\n1.ts';
const _mp4 = '#EXT-X-MAP:URI="i.mp4"\n#EXTINF:4,\n1.m4s';
const _shop =
    '#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://x",KEYFORMAT="com.apple"';

void main() {
  test('an ended stream of one kind is taken', () {
    expect(HlsRefusal.of(_list(_part)), isNull);
    expect(HlsRefusal.of(_list(_mp4), [_list(_mp4), _list(_mp4)]), isNull);
    expect(
      HlsRefusal.of(_list('#EXT-X-KEY:METHOD=AES-128,URI="k"\n$_part')),
      isNull,
    );
  });

  test('one that goes on is refused, also when only its sound does', () {
    final live = _list(_part, isWhole: false);
    expect(HlsRefusal.of(live), HlsRefusal.live);
    expect(HlsRefusal.of(_list(_part), [live]), HlsRefusal.live);
  });

  test('a protected one is refused, wherever the lock is', () {
    final locked = _list('$_part\n$_shop\n$_part');
    expect(HlsRefusal.of(locked), HlsRefusal.protected);
    expect(HlsRefusal.of(_list(_part), [locked]), HlsRefusal.protected);
    // The header is locked, and the parts behind it are open.
    final head = _list(
      '$_shop\n#EXT-X-MAP:URI="i.mp4"\n'
      '#EXT-X-KEY:METHOD=NONE\n#EXTINF:4,\n1.m4s',
    );
    expect(head.parts.single.lock, isNull);
    expect(HlsRefusal.of(head), HlsRefusal.protected);
  });

  test('two kinds of file are refused', () {
    expect(HlsRefusal.of(_list(_mp4), [_list(_part)]), HlsRefusal.mixed);
    expect(HlsRefusal.of(_list('$_part\n$_mp4')), HlsRefusal.mixed);
  });

  test('sound that ends long before the picture is refused, by more than half '
      'a minute and a tenth of the film', () {
    HlsMedia of(int seconds, {String part = _part}) =>
        _list([for (var k = 0; k < seconds; k += 4) part].join('\n'));
    for (final (picture, sound, isRefused) in [
      (160, 40, true),
      (160, 120, true),
      // Half a minute.
      (160, 132, false),
      (160, 160, false),
      (160, 200, false),
      // Five minutes of silence in an hour are a tenth of it, and eight aren't.
      (3600, 3300, false),
      (3600, 3120, true),
      (40, 4, true),
      (32, 4, false),
    ]) {
      final why = '$picture s and $sound s';
      final wanted = isRefused ? HlsRefusal.soundEnds : null;
      expect(HlsRefusal.of(of(picture), [of(sound)]), wanted, reason: why);
      // Whichever of two it is.
      expect(
        HlsRefusal.of(of(picture), [of(picture), of(sound)]),
        wanted,
        reason: why,
      );
    }
    // What the list says is missing counts as time.
    final late = _list('#EXT-X-GAP\n#EXTINF:3000,\n0.ts\n$_part');
    expect(HlsRefusal.of(of(3000), [late]), isNull);
  });

  test('a list for a seek bar is refused', () {
    expect(
      HlsRefusal.of(_list('#EXT-X-I-FRAMES-ONLY\n$_part')),
      HlsRefusal.keyFramesOnly,
    );
  });
}
