import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('a declared CloudStream type wins over the address', () {
    expect(
      inferMediaType(declaredType: 'M3U8', uri: Uri.parse('https://a/x')),
      MediaType.hls,
    );
    expect(
      inferMediaType(declaredType: 'DASH', uri: Uri.parse('https://a/x.m3u8')),
      MediaType.dash,
    );
    expect(
      inferMediaType(declaredType: 'VIDEO', uri: Uri.parse('https://a/x.mpd')),
      MediaType.progressive,
    );
    expect(
      inferMediaType(declaredType: 'hls', uri: Uri.parse('https://a/x')),
      MediaType.hls,
    );
  });

  test('with no declared type, the path decides, then the content type', () {
    expect(
      inferMediaType(uri: Uri.parse('https://a/live/index.m3u8?t=1')),
      MediaType.hls,
    );
    expect(
      inferMediaType(uri: Uri.parse('https://a/manifest.MPD')),
      MediaType.dash,
    );
    expect(
      inferMediaType(
        uri: Uri.parse('https://a/play'),
        contentType: 'application/dash+xml',
      ),
      MediaType.dash,
    );
    expect(
      inferMediaType(
        uri: Uri.parse('https://a/play'),
        contentType: 'application/vnd.apple.mpegurl',
      ),
      MediaType.hls,
    );
    expect(
      inferMediaType(uri: Uri.parse('https://a/movie.mkv')),
      MediaType.progressive,
    );
  });

  test('an unknown declared type falls through to the address', () {
    expect(
      inferMediaType(
        declaredType: 'TORRENT',
        uri: Uri.parse('https://a/x.m3u8'),
      ),
      MediaType.hls,
    );
  });
}
