// The words where a JS worker publishes the entry it runs (Ruling 2D-32), on
// their own. Needs LIBQUICKJSC_TEST_PATH for the deadline clock, which
// tool/check.sh sets.
library;

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show jsMonotonicNow;
import 'package:sky_extensions/src/js/entry_words.dart';

const _msInNs = 1000 * 1000;

/// A word of milliseconds: about 24.86 days.
const _wordMs = 1 << 31;

/// A fresh pair of words, with deadlines counted from [baseNs].
JsEntryWords _words({required int baseNs}) {
  final first = QuickJsRuntime2.allocateWords(2);
  return JsEntryWords.at(
    slotAddress: first,
    deadlineAddress: first + 4,
    baseNs: baseNs,
  );
}

void main() {
  test('an entry reads back as written, and its end as no entry', () {
    final words = _words(baseNs: jsMonotonicNow());
    expect(words.read(), isNull);
    final deadline = jsMonotonicNow() + 5000 * _msInNs;
    final previous = words.enter(7, deadline);
    final running = words.read();
    expect(running?.slotId, 7);
    expect(running?.deadlineNs, closeTo(deadline, _msInNs));
    words.restore(previous);
    expect(words.read(), isNull);
  });

  test("a deadline reads exactly however long the worker has been up, past a "
      "word of milliseconds too", () {
    final now = jsMonotonicNow();
    for (final upMs in [_wordMs - 1000, _wordMs + 1000, 3 * _wordMs]) {
      final words = _words(baseNs: now - upMs * _msInNs);
      for (final aheadMs in [5000, 3600 * 1000, -3000]) {
        final deadline = now + aheadMs * _msInNs;
        words.enter(3, deadline);
        expect(
          words.read()?.deadlineNs,
          closeTo(deadline, 2 * _msInNs),
          reason: 'up $upMs ms, a deadline $aheadMs ms from now',
        );
      }
    }
  });
}
