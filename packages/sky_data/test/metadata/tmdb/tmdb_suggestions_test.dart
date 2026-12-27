// TMDB's suggestions as a person types (plan 3A, Rulings 3A-11, 3A-14,
// 3A-16): titles of films and series from /search/multi, asked from 2
// characters, kept in a bounded memo for a day, emptied at critical memory
// pressure, and never stored in drift. Over the app's HTTP client
// (`metadataDio`) with a scripted adapter.
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel;
import 'package:sky_data/sky_data.dart'
    show MetadataCancelled, TmdbClient, TmdbNoKey, tmdbCacheKey;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

/// A made-up key. No real key reaches a test.
const String _key = 'made-up-3a4-key-0229';

/// Every rig the running case made, checked after it.
final List<_Rig> _rigs = [];

/// A client over the app's HTTP client, whose network is a scripted adapter,
/// whose cache is a recording store and whose log keeps its lines. [key] is
/// read at each call, and [keyReads] counts the reads.
final class _Rig {
  _Rig({this.key = _key}) {
    _rigs.add(this);
  }

  String key;

  /// How many times the client has read [key].
  int keyReads = 0;
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: adapter, hook: hook);
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () {
      keyReads++;
      return key;
    },
    log: log.call,
  );

  /// Queues an answer whose results are films titled [titles], in order.
  void films(List<String> titles) => adapter.enqueue(
    ScriptedAnswer.json({
      'page': 1,
      'results': [
        for (final (n, title) in titles.indexed)
          {'id': n + 1, 'media_type': 'movie', 'title': title},
      ],
      'total_pages': 1,
      'total_results': titles.length,
    }),
  );
}

/// Every request [rig] sent asked /search/multi, skipped the clearance, and
/// carried the client's own cache key, a non-empty String with no `api_key`,
/// and no cache policy: nothing of a suggestion reaches drift.
void _expectEveryRequestKeyedAndUnstored(_Rig rig) {
  for (final call in rig.adapter.calls) {
    final what = call.uri.queryParameters['query'];
    expect(call.uri.path, '/3/search/multi', reason: what);
    expect(call.extra, containsPair('clearance.enabled', false), reason: what);
    expect(call.extra, isNot(contains(SkyNetExtra.cache)), reason: what);
    final sent = call.uri.queryParameters['api_key'];
    expect(sent, isNotNull, reason: what);
    expect(sent, isNotEmpty, reason: what);
    final own = call.extra[SkyNetExtra.cacheKey];
    expect(own, isA<String>(), reason: what);
    own as String;
    expect(own, isNotEmpty, reason: what);
    expect(own, isNot(contains('api_key')), reason: what);
    expect(own, isNot(contains(sent!)), reason: what);
    expect(own, tmdbCacheKey(call.uri), reason: what);
  }
  expect(rig.store.writes, isEmpty);
}

/// Query [n] of a run of them: `q00`, `q01` and on.
String _query(int n) => 'q${'$n'.padLeft(2, '0')}';

void main() {
  setUp(() {
    holdToLoopback();
    _rigs.clear();
  });
  tearDown(() async {
    // A send nothing awaited reaches the adapter only after the case's last
    // await: let it, so the checks below see it.
    await pumpEventQueue();
    for (final rig in _rigs) {
      _expectEveryRequestKeyedAndUnstored(rig);
    }
  });

  test('under 2 characters, none and no request', () async {
    final rig = _Rig();
    final noKey = _Rig(key: '');
    for (final query in ['', '  ', 'a', ' a ', '\tb\n', 'ಕ']) {
      expect(await rig.client.suggestions(query), isEmpty, reason: query);
      // The key is read first, so with none a short query is noKey too.
      Object? failure;
      try {
        await noKey.client.suggestions(query);
      } catch (error) {
        failure = error;
      }
      expect(failure, isA<TmdbNoKey>(), reason: query);
    }
    expect(rig.keyReads, 6, reason: 'one read a call');
    expect(noKey.keyReads, 6, reason: 'one read a call');
    await pumpEventQueue();
    expect(rig.adapter.calls, isEmpty);
    expect(noKey.adapter.calls, isEmpty);
    expect(noKey.log.entries, isEmpty);
    expect(rig.client.cachedEntries, 0);
  });

  test("titles of films and series, trimmed, deduped, at most 10, in TMDB's "
      'order', () async {
    final rig = _Rig();
    rig.adapter.enqueue(
      ScriptedAnswer.json({
        'page': 1,
        'results': [
          {'id': 1, 'media_type': 'movie', 'title': 'Title 1'},
          {'id': 2, 'media_type': 'tv', 'name': 'Title 2'},
          {
            'id': 3,
            'media_type': 'person',
            'name': 'Person 3',
            'known_for': [
              {'id': 4, 'media_type': 'movie', 'title': 'Known 4'},
            ],
          },
          {'id': 5, 'media_type': 'movie', 'title': '  Title 3  '},
          {'id': 6, 'media_type': 'movie', 'title': 'Title 1'},
          {'id': 7, 'media_type': 'tv', 'name': 'title 1'},
          {'id': 8, 'media_type': 'movie', 'title': ''},
          {'id': 9, 'media_type': 'movie', 'title': '   '},
          {'id': 10, 'media_type': 'movie', 'title': 10},
          {'id': 11, 'media_type': 'collection', 'name': 'Collection 11'},
          {'id': 12, 'title': 'Kindless 12'},
          'Title 0',
          {'id': 13, 'media_type': 'movie', 'title': 'Title 4'},
          {'id': 14, 'media_type': 'tv', 'name': 'Title 5'},
          {'id': 15, 'media_type': 'movie', 'title': 'Title 6'},
          {'id': 16, 'media_type': 'movie', 'title': 'Title 7'},
          {'id': 17, 'media_type': 'tv', 'name': 'Title 8'},
          {'id': 18, 'media_type': 'movie', 'title': 'Title 9'},
          {'id': 19, 'media_type': 'movie', 'title': 'Title 10'},
          {'id': 20, 'media_type': 'tv', 'name': 'Title 11'},
        ],
        'total_pages': 1,
        'total_results': 20,
      }),
    );

    expect(await rig.client.suggestions('  tit '), [
      'Title 1',
      'Title 2',
      'Title 3',
      'title 1',
      'Title 4',
      'Title 5',
      'Title 6',
      'Title 7',
      'Title 8',
      'Title 9',
    ]);
    final sent = rig.adapter.calls.single;
    expect(sent.uri.queryParameters, {
      'query': 'tit',
      'language': 'en-US',
      'include_adult': 'false',
      'api_key': _key,
    });
    expect(rig.log.entries, isEmpty);
  });

  test(
    'a second ask of the same query, in any case, is answered from memory',
    () async {
      final rig = _Rig()
        ..films(['Star One', 'Star Two'])
        ..films(['Star Hindi']);
      expect(await rig.client.suggestions('star'), ['Star One', 'Star Two']);
      expect(await rig.client.suggestions('Star'), ['Star One', 'Star Two']);
      expect(await rig.client.suggestions(' STAR '), ['Star One', 'Star Two']);
      expect(rig.adapter.calls, hasLength(1));
      expect(rig.client.cachedEntries, 1);

      // Another language is another answer.
      expect(await rig.client.suggestions('star', language: 'hi-IN'), [
        'Star Hindi',
      ]);
      expect(await rig.client.suggestions('STAR', language: 'hi-IN'), [
        'Star Hindi',
      ]);
      expect(rig.adapter.calls, hasLength(2));
      expect(rig.adapter.calls.last.uri.queryParameters['language'], 'hi-IN');
    },
  );

  test(
    'two different Kannada queries each send a request, and each is answered '
    'from memory the second time',
    () async {
      const kannada = 'ಕನ್ನಡ';
      const malayalam = 'ಮಲಯಾಳಂ';
      final rig = _Rig()
        ..films(['Kannada Title'])
        ..films(['Malayalam Title']);
      expect(await rig.client.suggestions(kannada), ['Kannada Title']);
      expect(await rig.client.suggestions(malayalam), ['Malayalam Title']);
      expect(await rig.client.suggestions(kannada), ['Kannada Title']);
      expect(await rig.client.suggestions(malayalam), ['Malayalam Title']);

      expect(
        rig.adapter.calls.map((call) => call.uri.queryParameters['query']),
        [kannada, malayalam],
      );
      expect(rig.client.cachedEntries, 2);
    },
  );

  test('nothing of a suggestion is stored in drift', () async {
    final rig = _Rig()
      ..films(['Star One'])
      ..films(['Moon One']);
    await rig.client.suggestions('star');
    await rig.client.suggestions('moon');
    expect(rig.adapter.calls, hasLength(2));
    expect(rig.store.writes, isEmpty);
    for (final call in rig.adapter.calls) {
      expect(call.extra, isNot(contains(SkyNetExtra.cache)));
    }
  });

  test("the memo's entry bound binds", () async {
    final rig = _Rig();
    for (var n = 0; n < 70; n++) {
      rig.films(['abc']);
      await rig.client.suggestions(_query(n));
    }
    expect(rig.client.cachedEntries, 64);
    expect(rig.client.cachedBytes, inInclusiveRange(1, 65536));
    expect(rig.adapter.calls, hasLength(70));

    // The newest are kept, and the oldest went.
    await rig.client.suggestions(_query(69));
    expect(rig.adapter.calls, hasLength(70));
    rig.films(['abc']);
    await rig.client.suggestions(_query(0));
    expect(rig.adapter.calls, hasLength(71));
  });

  test("the memo's byte bound binds", () async {
    final rig = _Rig();
    for (var n = 0; n < 70; n++) {
      rig.films([
        for (var title = 0; title < 10; title++)
          'Suggestion ${_query(n)} $title '.padRight(60, '.'),
      ]);
      expect(await rig.client.suggestions(_query(n)), hasLength(10));
    }
    expect(rig.client.cachedBytes, lessThanOrEqualTo(65536));
    expect(rig.client.cachedEntries, lessThan(64));
    expect(rig.client.cachedEntries, greaterThan(0));

    // The newest is kept.
    await rig.client.suggestions(_query(69));
    expect(rig.adapter.calls, hasLength(70));
  });

  test(
    'critical memory pressure empties the memo; background keeps it',
    () async {
      final rig = _Rig()
        ..films(['Star One'])
        ..films(['Moon One']);
      await rig.client.suggestions('star');
      await rig.client.suggestions('moon');
      final bytes = rig.client.cachedBytes;
      expect(rig.client.cachedEntries, 2);

      rig.client.onMemoryPressure(MemoryPressureLevel.background);
      expect(rig.client.cachedEntries, 2);
      expect(rig.client.cachedBytes, bytes);
      expect(await rig.client.suggestions('star'), ['Star One']);
      expect(rig.adapter.calls, hasLength(2));

      rig.client.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.client.cachedEntries, 0);
      expect(rig.client.cachedBytes, 0);
      rig.films(['Star Again']);
      expect(await rig.client.suggestions('star'), ['Star Again']);
      expect(rig.adapter.calls, hasLength(3));
    },
  );

  test('a suggestion older than a day is asked again', () {
    fakeAsync((async) {
      final rig = _Rig()
        ..films(['Star One'])
        ..films(['Star Two']);
      expect(settle(async, () => rig.client.suggestions('star')), ['Star One']);

      async.elapse(const Duration(hours: 23, minutes: 59));
      expect(settle(async, () => rig.client.suggestions('star')), ['Star One']);
      expect(rig.adapter.calls, hasLength(1));

      async.elapse(const Duration(minutes: 1));
      expect(settle(async, () => rig.client.suggestions('star')), ['Star Two']);
      expect(rig.adapter.calls, hasLength(2));
    });
  });

  // Plan 3A's final fix wave (item 19): as AniList's calls do (Ruling 3A-49),
  // so that a call's outcome never turns on what the memo holds.
  test('a cancelled token is MetadataCancelled before the memo is read, a '
      'remembered query too: nothing is sent or logged, and the memo keeps '
      'its answer', () async {
    final rig = _Rig()..films(['Star One']);
    expect(await rig.client.suggestions('star'), ['Star One']);
    final cancelled = CancelToken()..cancel();
    for (final query in ['star', ' STAR ', 'moon']) {
      expect(
        await failureOf(rig.client.suggestions(query, cancelToken: cancelled)),
        isA<MetadataCancelled>(),
        reason: query,
      );
    }
    // The key is still read first, and a query under 2 characters still
    // asks nobody.
    expect(await rig.client.suggestions('s', cancelToken: cancelled), isEmpty);
    expect(rig.keyReads, 5, reason: 'one read a call');
    rig.key = '';
    expect(
      await failureOf(rig.client.suggestions('star', cancelToken: cancelled)),
      isA<TmdbNoKey>(),
    );
    await pumpEventQueue();
    expect(rig.adapter.calls, hasLength(1));
    expect(rig.log.entries, isEmpty);
    expect(rig.client.cachedEntries, 1);
  });

  test('no key is noKey', () async {
    final rig = _Rig(key: '');
    Object? failure;
    try {
      await rig.client.suggestions('star');
    } catch (error) {
      failure = error;
    }
    expect(failure, isA<TmdbNoKey>());
    expect(rig.keyReads, 1);
    // A send nothing awaited would reach the adapter only now (M2).
    await pumpEventQueue();
    expect(rig.adapter.calls, isEmpty);
    expect(rig.log.entries, isEmpty);
    expect(rig.client.cachedEntries, 0);
  });

  test('a remembered suggestion with the key since emptied is noKey', () async {
    final rig = _Rig()..films(['Star One']);
    expect(await rig.client.suggestions('star'), ['Star One']);
    expect(rig.client.cachedEntries, 1);
    final bytes = rig.client.cachedBytes;

    rig.key = '';
    Object? failure;
    try {
      await rig.client.suggestions('STAR');
    } catch (error) {
      failure = error;
    }
    expect(failure, isA<TmdbNoKey>());
    expect(
      rig.keyReads,
      2,
      reason: 'one read a call, the memo notwithstanding',
    );
    await pumpEventQueue();
    expect(rig.adapter.calls, hasLength(1));
    expect(rig.log.entries, isEmpty);
    expect(rig.client.cachedEntries, 1);
    expect(rig.client.cachedBytes, bytes);
  });
}
