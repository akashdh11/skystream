/// What an address says of being an HLS stream.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/hls_video_length.dart';

void main() {
  group('looksLikeHls', () {
    test('knows a playlist by its path, or by the one a proxy carries', () {
      expect(
        looksLikeHls(
          Uri.parse('https://cdn.test/newtv/hls/pv/episode.m3u8?in=token'),
        ),
        isTrue,
      );
      expect(
        looksLikeHls(
          Uri.parse(
            'http://127.0.0.1:4000/proxy?url=https%3A%2F%2Fcdn.test%2Fa.m3u8'
            '&extension=.m3u8',
          ),
        ),
        isTrue,
      );
      expect(looksLikeHls(Uri.parse('https://cdn.test/movie.mp4')), isFalse);
      expect(looksLikeHls(Uri.parse('https://cdn.test/movie.mkv')), isFalse);
    });
  });
}
