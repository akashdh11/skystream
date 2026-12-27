// BoundedMemo, every in-memory cache of the metadata clients (Rulings 3A-9,
// 3A-11): bounded by entries, by bytes and by age, the least recently used
// going first; and the rule that weighs what it keeps.
import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show BoundedMemo;
// The package's inside names: the weight rule.
import 'package:sky_data/src/metadata/bounded_memo.dart'
    show listWeight, objectWeight, stringWeight;

const _maxAge = Duration(minutes: 15);

/// A memo of numbers, each weighing itself, so that an entry under a
/// one-letter key weighs its number and 18 bytes more for the key.
BoundedMemo<int> _memo({
  int maxEntries = 100,
  int maxBytes = 1 << 20,
  int? maxEntryBytes,
  Duration maxAge = _maxAge,
}) => BoundedMemo<int>(
  maxEntries: maxEntries,
  maxBytes: maxBytes,
  maxEntryBytes: maxEntryBytes,
  maxAge: maxAge,
  weigh: (value) => value,
);

void main() {
  test('a value is kept and given back, and a hit makes it the newest', () {
    final memo = _memo(maxEntries: 2);
    memo['a'] = 1;
    memo['b'] = 2;
    expect(memo['a'], 1);
    expect(memo['nothing'], isNull);
    // 'a' was used last, so past the bound the oldest is 'b'.
    memo['c'] = 3;
    expect(memo['b'], isNull);
    expect(memo['a'], 1);
    expect(memo['c'], 3);
    // A store replaces the value under its key, and its weight.
    memo['a'] = 4;
    expect(memo['a'], 4);
    expect(memo.length, 2);
    expect(memo.bytes, (18 + 4) + (18 + 3));
  });

  test('past maxEntries the oldest goes first', () {
    final memo = _memo(maxEntries: 3);
    for (final key in ['a', 'b', 'c', 'd', 'e']) {
      memo[key] = 1;
    }
    expect(memo.length, 3);
    expect(memo.bytes, 3 * (18 + 1));
    expect(
      [
        for (final key in ['a', 'b', 'c', 'd', 'e']) memo[key],
      ],
      [null, null, 1, 1, 1],
    );
  });

  test('past maxBytes the oldest go until the rest fit', () {
    final memo = _memo(maxBytes: 100);
    memo['a'] = 10;
    memo['b'] = 10;
    memo['c'] = 10;
    expect(memo.bytes, 84);
    // 38 bytes more make 122: 'a' alone goes, and 94 fit.
    memo['d'] = 20;
    expect(memo.length, 3);
    expect(memo.bytes, 94);
    expect(memo['a'], isNull);
    // 'b', 'c' and 'd' were read in that order. 62 bytes more make 156:
    // 'b' and 'c' go, and 'd' and 'e' fit in 100.
    expect([memo['b'], memo['c'], memo['d']], [10, 10, 20]);
    memo['e'] = 44;
    expect(memo.length, 2);
    expect(memo.bytes, 38 + 62);
    expect([memo['b'], memo['c'], memo['d'], memo['e']], [null, null, 20, 44]);
  });

  test(
    'a value that alone weighs more than maxBytes is not kept, and the older '
    'value under its key goes',
    () {
      final memo = _memo(maxBytes: 100);
      memo['a'] = 10;
      memo['b'] = 10;
      // 83 and its key weigh 101.
      memo['a'] = 83;
      expect(memo['a'], isNull);
      expect(memo['b'], 10, reason: 'nothing else went for it');
      expect(memo.length, 1);
      expect(memo.bytes, 28);
      // 82 and its key weigh 100, which fits.
      memo['a'] = 82;
      expect(memo['a'], 82);
      expect(memo.bytes, 100);
    },
  );

  test('a value that alone weighs more than one may pushes out none', () {
    final memo = _memo(maxBytes: 100, maxEntryBytes: 40);
    memo['a'] = 10;
    memo['b'] = 10;
    // 23 and its key weigh 41.
    memo['c'] = 23;
    expect([memo['a'], memo['b'], memo['c']], [10, 10, null]);
    memo['c'] = 22;
    expect([memo['a'], memo['b'], memo['c']], [10, 10, 22]);
    memo['b'] = 23;
    expect(memo['b'], isNull, reason: 'the older value is out of date');
    expect(memo.bytes, 28 + 40);
  });

  test('age counts from the store, and a hit keeps it', () {
    fakeAsync((async) {
      final memo = _memo();
      memo['a'] = 1;
      async.elapse(_maxAge - const Duration(seconds: 1));
      expect(memo['a'], 1);
      async.elapse(const Duration(seconds: 1));
      expect(memo['a'], isNull);
      expect(memo.length, 0);
      // A store again starts the age again.
      memo['a'] = 2;
      async.elapse(_maxAge - const Duration(seconds: 1));
      expect(memo['a'], 2);
    });
  });

  // Plan 3A (Ruling 3A-58; the final review's M4, its memo half): a clock
  // that ran ahead and was set back would keep an entry stored meanwhile for
  // as long as the clock was ahead.
  test('an entry stored while the clock ran ahead is past its age once the '
      'clock is set back; one read at the instant it was stored is fresh', () {
    final setRight = DateTime.utc(2026, 11, 26, 12);
    var now = setRight.add(const Duration(days: 182));
    withClock(Clock(() => now), () {
      final memo = _memo();
      memo['ahead'] = 1;
      expect(memo['ahead'], 1, reason: 'read at the instant it was stored');

      now = setRight;
      expect(memo['ahead'], isNull, reason: 'stored after the clock reads');
      expect((memo.length, memo.bytes), (0, 0));

      memo['now'] = 2;
      expect(memo['now'], 2, reason: 'read at the instant it was stored');
      now = now.subtract(const Duration(milliseconds: 1));
      expect(memo.length, 0, reason: 'a moment before it was stored');
    });
  });

  test('length and bytes leave out an entry past its age, read or not', () {
    // Each is read alone, so that neither leans on the other's sweep.
    for (final (what, read, at14, at15, at20) in [
      ('length', (BoundedMemo<int> memo) => memo.length, 2, 1, 0),
      ('bytes', (BoundedMemo<int> memo) => memo.bytes, 39, 20, 0),
    ]) {
      fakeAsync((async) {
        final memo = _memo();
        memo['a'] = 1; // 19 bytes, stored at 0.
        async.elapse(const Duration(minutes: 5));
        memo['b'] = 2; // 20 bytes, stored at 5 min.
        async.elapse(const Duration(minutes: 9));
        expect(memo['a'], 1, reason: 'read at 14 min');
        expect(read(memo), at14, reason: what);
        async.elapse(const Duration(minutes: 1));
        expect(read(memo), at15, reason: "$what: 'a', read, at 15 min");
        async.elapse(const Duration(minutes: 5));
        expect(read(memo), at20, reason: "$what: 'b', never read, at 20 min");
      });
    }

    // A bound counts as they do: an entry past its age goes before a live
    // one, though it was used last.
    fakeAsync((async) {
      final memo = _memo(maxEntries: 2);
      memo['a'] = 1;
      async.elapse(const Duration(minutes: 5));
      memo['b'] = 2;
      async.elapse(const Duration(minutes: 9));
      expect(memo['a'], 1);
      async.elapse(const Duration(minutes: 1));
      memo['c'] = 3;
      expect([memo['a'], memo['b'], memo['c']], [null, 2, 3]);
    });
  });

  test('clear empties it: length and bytes read 0', () {
    final memo = _memo();
    memo['a'] = 1;
    memo['b'] = 2;
    memo.clear();
    expect((memo.length, memo.bytes), (0, 0));
    expect([memo['a'], memo['b']], [null, null]);
    memo['c'] = 3;
    expect((memo.length, memo.bytes), (1, 21));
  });

  test('the weight rule', () {
    expect(stringWeight('ab'), 20);
    expect(
      stringWeight('ಕನ್ನಡ'),
      26,
      reason: 'two bytes a character, any script',
    );
    expect(stringWeight(''), 16);
    expect(stringWeight(null), 0);
    expect(listWeight(3), 56);
    expect(listWeight(0), 32);
    expect(objectWeight, 64);

    // An entry's bytes count its key.
    final memo = BoundedMemo<String>(
      maxEntries: 8,
      maxBytes: 1024,
      maxAge: _maxAge,
      weigh: stringWeight,
    );
    memo['ab'] = 'abc';
    expect(memo.bytes, 20 + 22);
  });
}
