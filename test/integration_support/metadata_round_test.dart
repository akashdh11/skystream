// The metadata round's helper on the host (plan 3A, Task 3A-10; Rulings
// 3A-30 (3), 3A-32): metadataRoundLine, the device suite's one line of
// figures. The suite's other helpers, filesHolding and the loopback guard,
// are sky_test's, with their tests there (the final fix wave, item 23).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/metadata/metadata_round.dart';

void main() {
  test('metadataRoundLine is METADATA-ROUND and its figures as JSON', () {
    final figures = <String, Object?>{
      'stored': 4,
      'fresh': 1,
      'anilist_gaps_ms': [712, 705],
      'memo_bytes': {'tmdb': 40000, 'anilist': 400000, 'all': 440000},
      'rss_before_mb': 212.5,
      'clearance_skipped': 'all',
      'note': 'two\nlines',
      'unreached': null,
    };

    final line = metadataRoundLine(figures);

    // The tag, one space, then the figures as JSON in their order, on one
    // line: a newline inside a figure is escaped.
    expect(
      line,
      'METADATA-ROUND {"stored":4,"fresh":1,"anilist_gaps_ms":[712,705],'
      '"memo_bytes":{"tmdb":40000,"anilist":400000,"all":440000},'
      r'"rss_before_mb":212.5,"clearance_skipped":"all","note":"two\nlines",'
      '"unreached":null}',
    );
    expect(line.split('\n'), hasLength(1));
    expect(jsonDecode(line.substring('METADATA-ROUND '.length)), figures);
  });
}
