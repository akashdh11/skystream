// Which title of the history a listing means, kept as marks: one row beside the
// web's answers. Every mark is made up.
import 'dart:convert' show jsonEncode, utf8;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_net/sky_net.dart' show CachedResponse;

final _at = DateTime.utc(2026, 12, 28, 9);

void main() {
  late AppDatabase db;
  late ListedTitlesStore store;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    store = ListedTitlesStore(db);
  });

  Future<void> keep(String body) => DriftHttpCacheStore(db).write(
    kListedTitlesRow,
    CachedResponse(
      statusCode: 200,
      headers: const {},
      body: utf8.encode(body),
      storedAt: _at,
      expiresAt: _at.add(kListedTitlesKept),
    ),
  );

  test('there are none at first, and then those that were played', () async {
    expect(await store.read(now: _at), isEmpty);
    await store.note('a', 'b', now: _at);
    await store.note('d', 'e', now: _at);
    final all = await store.note('a', 'c', now: _at);
    expect(all, {
      listedMarkOf('d'): listedMarkOf('e'),
      listedMarkOf('a'): listedMarkOf('c'),
    });
    expect(await store.read(now: _at), all);
    expect(all.keys.last, listedMarkOf('a'));
  });

  test('only the last ones are kept, in their order, and another play of one '
      'puts it last', () async {
    await keep(
      jsonEncode({for (var i = 0; i < kListedTitlesMax; i++) 'listed $i': 'x'}),
    );
    await store.note('a', 'b', now: _at);
    await store.note('c', 'd', now: _at);
    await store.note('a', 'b', now: _at);
    final marks = (await store.read(now: _at)).keys;
    expect(marks, hasLength(kListedTitlesMax));
    expect(marks.first, 'listed 2');
    expect(marks.skip(kListedTitlesMax - 2), [
      listedMarkOf('c'),
      listedMarkOf('a'),
    ]);
  });

  test('a year after the last play they are worth nothing', () async {
    await store.note('a', 'b', now: _at);
    final end = _at.add(kListedTitlesKept);
    expect(await store.read(now: end), isNotEmpty);
    expect(await store.read(now: end.add(const Duration(seconds: 1))), isEmpty);
  });

  test(
    'what the history has no more goes, and with the last one the row',
    () async {
      await store.titlesGone(['b']);
      await store.note('a', 'b', now: _at);
      await store.note('c', 'd', now: _at);
      await store.titlesGone(['a', 'b']);
      expect((await store.read(now: _at)).keys, [listedMarkOf('c')]);
      await store.titlesGone(['d']);
      expect(await DriftHttpCacheStore(db).read(kListedTitlesRow), isNull);
      await store.note('a', 'b', now: _at);
      await store.titlesGone(null);
      expect(await DriftHttpCacheStore(db).read(kListedTitlesRow), isNull);
    },
  );

  test('what can not be read is none, and a wrong one is left out', () async {
    for (final body in ['{"aa": "b', '[1, 2]', '7']) {
      await keep(body);
      expect(await store.read(now: _at), isEmpty, reason: body);
    }
    await keep('{"aa": 5, "cc": "dd"}');
    expect(await store.read(now: _at), {'cc': 'dd'});
  });

  test('"Clear cache" takes them', () async {
    await store.note('a', 'b', now: _at);
    await DriftHttpCacheStore(db).clear();
    expect(await store.read(now: _at), isEmpty);
  });
}
