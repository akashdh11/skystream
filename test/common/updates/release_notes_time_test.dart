// How long a release's notes take to become plain text (plan 6F, ruling R15). It
// measures time, so it runs on its own.
@Tags(['alone'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/updates/release_notes.dart';

void main() {
  test('100,000 characters of anything, in time', () {
    for (final piece in [
      '<!--',
      '<!-- -->',
      '[',
      '[a](',
      '![',
      '<',
      '<a',
      '_',
      '_a ',
      '*',
      '**a',
      '- ',
      '-',
      '>',
      '~',
      '`',
      r'\',
      '&amp;',
      '\n',
      '# ',
      ' ',
      '<https://',
    ]) {
      final notes = piece * (100000 ~/ piece.length);
      final used = threadTime(() => plainReleaseNotes(notes));
      // A fifth of it on a slow computer. A step that looks at all that came
      // before it would take many seconds.
      expect(used.inMilliseconds, lessThan(1000), reason: piece);
    }
  });
}
