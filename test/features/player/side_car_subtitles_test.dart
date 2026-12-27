/// Which of the subtitle files that come beside a film is the viewer's
/// language. The files themselves are side_car_tracks_test.dart's.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';

void main() {
  group('preferredSubtitleIndex', () {
    test('finds the first entry written in the wanted language', () {
      expect(preferredSubtitleIndex(<String?>['es', 'en', 'en'], 'en'), 1);
    });

    test('matches on the primary subtag, so pt-BR satisfies pt', () {
      expect(preferredSubtitleIndex(<String?>['fr', 'pt-BR'], 'pt'), 1);
      expect(preferredSubtitleIndex(<String?>['PT_br'], 'pt'), 0);
    });

    test('treats und, empty and null as "no language", never a match', () {
      expect(preferredSubtitleIndex(<String?>['und', null, ''], 'en'), isNull);
      expect(preferredSubtitleIndex(<String?>['und'], 'und'), isNull);
      expect(preferredSubtitleIndex(<String?>['en'], null), isNull);
    });

    test('reads codes of either length and plain names as one language', () {
      expect(preferredSubtitleIndex(<String?>['fre', 'eng'], 'en'), 1);
      expect(preferredSubtitleIndex(<String?>['Hindi', 'English'], 'en'), 1);
      expect(preferredSubtitleIndex(<String?>['en-GB'], 'eng'), 0);
    });

    test('matches nothing it cannot name', () {
      expect(preferredSubtitleIndex(<String?>['Track 1', 'SDH'], 'en'), isNull);
    });
  });
}
