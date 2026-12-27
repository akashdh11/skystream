import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/media_options.dart';

void main() {
  test('a DASH manifest, directly or through the local proxy', () {
    expect(looksLikeDash(Uri.parse('https://cdn.test/a/manifest.mpd')), isTrue);
    expect(
      looksLikeDash(
        Uri.parse(
          'http://127.0.0.1:8080/proxy?url=https%3A%2F%2Fcdn.test%2Fm.mpd',
        ),
      ),
      isTrue,
    );
    expect(looksLikeDash(Uri.parse('https://cdn.test/a.mp4')), isFalse);
  });
}
