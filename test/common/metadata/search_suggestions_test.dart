// Plan 3G, Task 3G-8 (Ruling 3G-10; Ruling 3G-22's suggestion case): the
// field's suggestions as a person types, a member per text, auto-dispose.
// - **None at once,** with nothing sent, under 2 characters trimmed or with
//   no TMDB key.
// - **Else TMDB's titles for the text,** asked 350 ms after the member is
//   made, at most 10, in en-US, once.
// - **The timer** stops at onCancel and at dispose, so a paused member asks
//   nothing, and is made again, a fresh 350 ms, in the onResume callback
//   itself, with no ref use there or at its fire. The member's token goes at
//   its dispose, and with it a request in flight.
// - **A failure** is none, logged by its kind by TMDB's client alone, and no
//   text of it holds the key. Nothing reaches drift's HTTP cache: an answer
//   is kept in TMDB's client's memo alone.
//
// Every case runs under fake time (fakeAsync), its container made inside it,
// so riverpod's own timers are fake too, and in debug, where riverpod asserts
// that a lifecycle callback uses no ref (ref.dart:231-243). TMDB's client is
// 3A's own, on sky_net's HTTP client, the app's kind, whose network is a
// scripted adapter, whose clearance only notes each request and whose cache
// counts each write: drift's HTTP cache in the app. Its key is made up (Ruling
// 3A-30) and read at each call, and no case prints it: each compares it as a
// truth value, or counts the texts that hold it. Every title is made up.
library;

import 'dart:async';

import 'package:dio/dio.dart' show Dio, DioExceptionType;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show TmdbClient;
import 'package:sky_net/sky_net.dart'
    show
        CachedResponse,
        HttpCacheStore,
        MemoryHttpCacheStore,
        SkyHttpConfig,
        SkyNetExtra,
        createSkyDio;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/metadata/search_suggestions.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/recording_clearance_hook.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;

/// A made-up key. No real key reaches a test.
const _key = 'made-up-3g8-key-0350';

/// TMDB's client on sky_net's HTTP client, as the app builds it, over a
/// scripted network ([adapter]), a clearance that only notes each request
/// ([hook]) and a cache that counts each write ([cache], drift's in the app):
/// its key [key], read at each call, and its log's lines ([log]). [override]
/// puts it under `tmdbClientProvider`, counting the listens that provider
/// gains ([listens]).
final class _Tmdb {
  _Tmdb({this.key = _key});

  String key;

  /// How many times the client has read [key]: once a call, `hasKey`'s
  /// included.
  var keyReads = 0;

  final adapter = ScriptedAdapter();
  final hook = RecordingClearanceHook();
  final cache = _CountingCache();

  /// Each line the client logged, in order.
  final log = <String>[];

  /// How many listens `tmdbClientProvider` has gained: a member's watch as it
  /// is made, and each read, which listens for a moment.
  var listens = 0;

  late final Dio _dio = createSkyDio(
    const SkyHttpConfig(),
    cache: cache,
    clearance: hook,
  )..httpClientAdapter = adapter;

  late final TmdbClient client = TmdbClient(
    dio: () => _dio,
    apiKey: () {
      keyReads++;
      return key;
    },
    log: (_, line) => log.add(line),
  );

  /// `tmdbClientProvider` giving [client].
  Override get override => tmdbClientProvider.overrideWith((ref) {
    ref.onAddListener(() => listens++);
    return client;
  });

  /// The query of each request sent, in order.
  List<String?> get asked => [
    for (final call in adapter.calls) call.uri.queryParameters['query'],
  ];

  /// Queues TMDB's answer of films titled [titles], in order.
  void titles(List<String> titles) =>
      adapter.enqueue(ScriptedAnswer.json(_page(titles)));

  /// Queues an answer of [code] with TMDB's error body.
  void status(int code) => adapter.enqueue(
    ScriptedAnswer.json({
      'status_code': 0,
      'status_message': 'A made-up failure.',
      'success': false,
    }, status: code),
  );

  /// Queues a failed connection for a send and both of sky_net's retries.
  void offline() {
    for (var n = 0; n < 3; n++) {
      adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
    }
  }
}

/// sky_net's HTTP cache store, drift's in the app, in memory here: each write
/// counted.
final class _CountingCache implements HttpCacheStore {
  final _store = MemoryHttpCacheStore();

  /// How many responses were written.
  var writes = 0;

  @override
  Future<CachedResponse?> read(String key) => _store.read(key);

  @override
  Future<void> write(String key, CachedResponse value) {
    writes++;
    return _store.write(key, value);
  }

  @override
  Future<void> prune({required int maxEntries}) =>
      _store.prune(maxEntries: maxEntries);
}

/// TMDB's `/search/multi` answer of films titled [titles], in order.
Map<String, Object?> _page(List<String> titles) => {
  'page': 1,
  'results': [
    for (final (n, title) in titles.indexed)
      {'id': n + 1, 'media_type': 'movie', 'title': title},
  ],
  'total_pages': 1,
  'total_results': titles.length,
};

/// A container over [tmdb]'s client, disposed when the case ends.
ProviderContainer _container(_Tmdb tmdb) =>
    ProviderContainer.test(overrides: [tmdb.override]);

/// [text]'s member, listened to, as the controller listens to the field's
/// text's.
ProviderSubscription<AsyncValue<List<String>>> _listen(
  ProviderContainer container,
  String text,
) => container.listen(searchSuggestionsProvider(text), (_, _) {});

/// [member]'s value, which must be data, not loading.
List<String> _dataOf(ProviderSubscription<AsyncValue<List<String>>> member) {
  final state = member.read();
  expect(state, isA<AsyncData<List<String>>>(), reason: 'data, not loading');
  return state.requireValue;
}

/// How many of [async]'s pending timers are a member's wait.
int _waiting(FakeAsync async) => async.pendingTimers
    .where((timer) => timer.duration == kSearchSuggestionDelay)
    .length;

void main() {
  test('under 2 characters, [] at once and nothing sent', () {
    fakeAsync((async) {
      final tmdb = _Tmdb();
      final container = _container(tmdb);
      for (final text in ['', '  ', 'a', ' a ', '\tb\n', 'ಕ']) {
        final member = _listen(container, text);
        expect(_dataOf(member), isEmpty, reason: 'at once: "$text"');
        expect(_waiting(async), 0, reason: 'nothing waits: "$text"');
      }
      async.elapse(const Duration(seconds: 5));
      expect(tmdb.adapter.calls, isEmpty, reason: 'nothing sent');
      expect(tmdb.log, isEmpty, reason: 'and nothing logged');
      expect(tmdb.client.cachedEntries, 0, reason: 'nor kept');
    });
  });

  test('with no key, [] at once and nothing sent', () {
    fakeAsync((async) {
      final tmdb = _Tmdb(key: '');
      final container = _container(tmdb);
      final member = _listen(container, 'Stand-in');
      expect(_dataOf(member), isEmpty, reason: 'at once');
      expect(_waiting(async), 0, reason: 'nothing waits');

      // A key of spaces is none: hasKey trims it.
      tmdb.key = '   ';
      final spaces = _listen(container, 'Stand-in 2');
      expect(_dataOf(spaces), isEmpty, reason: 'at once');
      expect(_waiting(async), 0, reason: 'nothing waits');

      async.elapse(const Duration(seconds: 5));
      expect(tmdb.adapter.calls, isEmpty, reason: 'nothing sent');
      expect(tmdb.log, isEmpty, reason: 'and nothing logged');
      expect(
        tmdb.keyReads,
        2,
        reason: "hasKey's read alone, once a member: the client asked nothing",
      );
    });
  });

  test("350 ms after the member is made, TMDB's suggestions for the text, at "
      'most 10, in en-US', () {
    fakeAsync((async) {
      final tmdb = _Tmdb()
        ..titles([for (var n = 1; n <= 30; n++) 'Stand-in Film $n']);
      final container = _container(tmdb);
      final member = _listen(container, '  Stand-in  ');
      expect(member.read().isLoading, isTrue);
      expect(_waiting(async), 1, reason: "the member's wait, made with it");

      async.elapse(kSearchSuggestionDelay - const Duration(milliseconds: 1));
      expect(tmdb.adapter.calls, isEmpty, reason: 'nothing before 350 ms');
      async.elapse(const Duration(milliseconds: 1));
      expect(tmdb.adapter.calls, hasLength(1), reason: 'asked at 350 ms');
      final call = tmdb.adapter.calls.single;
      expect(call.uri.path, '/3/search/multi');
      expect(call.uri.queryParameters['query'], 'Stand-in');
      expect(call.uri.queryParameters['language'], 'en-US');
      expect(
        tmdb.hook.extras.single,
        containsPair('clearance.enabled', false),
        reason: 'sent off the clearance, so a check page files nothing',
      );
      expect(
        call.uri.queryParameters['api_key'] == _key,
        isTrue,
        reason: 'asked with the key',
      );
      expect(_dataOf(member), [
        for (var n = 1; n <= 10; n++) 'Stand-in Film $n',
      ], reason: "TMDB's first 10, in its order");

      async.elapse(const Duration(seconds: 5));
      expect(tmdb.adapter.calls, hasLength(1), reason: 'once');
    });
  });

  test('a member disposed before 350 ms sends nothing', () {
    fakeAsync((async) {
      final tmdb = _Tmdb()..titles(['Stand-in Film 1']);
      final container = _container(tmdb);

      // Its last listener closed, as the controller closes the last text's.
      final member = _listen(container, 'Stand-in');
      async.elapse(const Duration(milliseconds: 200));
      member.close();
      async.elapse(Duration.zero);
      expect(
        container.read(searchSuggestionsProvider('Stand-in').exists),
        isFalse,
        reason: 'disposed, a zero timer on',
      );
      expect(_waiting(async), 0, reason: 'its wait gone');

      // A dispose with no cancel before it: its container's.
      final other = ProviderContainer(overrides: [tmdb.override]);
      _listen(other, 'Stand-in 2');
      async.elapse(const Duration(milliseconds: 200));
      expect(_waiting(async), 1);
      other.dispose();
      expect(_waiting(async), 0, reason: 'its wait gone with it');

      async.elapse(const Duration(seconds: 5));
      expect(tmdb.adapter.calls, isEmpty, reason: 'nothing sent');
      expect(
        tmdb.keyReads,
        2,
        reason: "hasKey's read alone, once a member: the client asked nothing",
      );
    });
  });

  test('a member paused before 350 ms sends nothing, and asks once, 350 ms '
      'after it is resumed, its timer made again in the onResume callback '
      'with no ref use', () {
    // In debug, where riverpod asserts that a lifecycle callback uses no
    // ref: a use there fails the case through the container's error handler.
    var asserting = false;
    assert(asserting = true);
    expect(asserting, isTrue, reason: "riverpod's lifecycle asserts are on");
    fakeAsync((async) {
      final tmdb = _Tmdb()..titles(['Stand-in Film 1', 'Stand-in Film 2']);
      final container = _container(tmdb);
      final member = _listen(container, 'Stand-in');
      expect(tmdb.listens, 1, reason: "the member's watch of the client");

      // A page covers Search: the member's listener is paused.
      async.elapse(const Duration(milliseconds: 200));
      member.pause();
      expect(_waiting(async), 0, reason: 'its wait stopped at onCancel');
      async.elapse(const Duration(seconds: 2));
      expect(tmdb.adapter.calls, isEmpty, reason: 'nothing sent while paused');

      // The page goes: the wait is made again in the callback itself, before
      // any microtask runs.
      member.resume();
      expect(_waiting(async), 1, reason: 'made in the onResume callback');
      async.elapse(kSearchSuggestionDelay - const Duration(milliseconds: 1));
      expect(tmdb.adapter.calls, isEmpty, reason: 'a fresh 350 ms');
      async.elapse(const Duration(milliseconds: 1));
      expect(tmdb.asked, ['Stand-in']);
      expect(_dataOf(member), ['Stand-in Film 1', 'Stand-in Film 2']);
      expect(
        tmdb.listens,
        1,
        reason: 'the fire read no ref: the client taken as the member was made',
      );

      // Paused and resumed once it has asked: nothing more.
      member
        ..pause()
        ..resume();
      expect(_waiting(async), 0, reason: 'no wait once it has asked');
      async.elapse(const Duration(seconds: 2));
      expect(tmdb.adapter.calls, hasLength(1), reason: 'once');
    });
  });

  test('a member disposed in flight cancels its request', () {
    fakeAsync((async) {
      final tmdb = _Tmdb();
      final gate = Completer<ScriptedAnswer>();
      tmdb.adapter.enqueue(ScriptedAnswer.hold(gate));
      final container = _container(tmdb);
      final member = _listen(container, 'Stand-in');
      async.elapse(kSearchSuggestionDelay);
      expect(
        tmdb.adapter.calls,
        hasLength(1),
        reason: 'asked, its answer held',
      );
      expect(tmdb.adapter.cancels, 0);

      member.close();
      async.elapse(Duration.zero);
      expect(
        container.read(searchSuggestionsProvider('Stand-in').exists),
        isFalse,
      );
      expect(
        tmdb.adapter.cancels,
        1,
        reason: "the member's token, cancelled at its dispose",
      );
      expect(tmdb.log, isEmpty, reason: 'a cancel logs nothing');

      // The held answer, let go now, reaches nobody.
      gate.complete(ScriptedAnswer.json(_page(['Stand-in Film 1'])));
      async.elapse(const Duration(seconds: 1));
      expect(tmdb.adapter.calls, hasLength(1));
      expect(tmdb.client.cachedEntries, 0);
    });
  });

  test('a failure gives [], and no text of it holds the key', () {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    talker.cleanHistory();
    try {
      fakeAsync((async) {
        final tmdb = _Tmdb()
          ..status(401)
          ..offline();
        final container = _container(tmdb);

        // Refused: TMDB answers 401.
        final refused = _listen(container, 'Stand-in');
        async.elapse(kSearchSuggestionDelay);
        expect(_dataOf(refused), isEmpty, reason: 'refused: none');
        expect(tmdb.adapter.calls, hasLength(1));

        // Offline: a send and sky_net's two retries fail to connect.
        final offline = _listen(container, 'Stand-in 2');
        async.elapse(const Duration(seconds: 10));
        expect(_dataOf(offline), isEmpty, reason: 'offline: none');
        expect(tmdb.adapter.calls, hasLength(4));
        expect(
          tmdb.adapter.calls.every(
            (call) => call.uri.queryParameters['api_key'] == _key,
          ),
          isTrue,
          reason: 'each sent with the key',
        );

        // No text holds the key: counted, never printed.
        final texts = [
          refused.read().toString(),
          offline.read().toString(),
          ...tmdb.log,
        ];
        expect(
          texts.where((text) => text.contains(_key)).length,
          0,
          reason: 'no text holds the key',
        );
        expectLogHoldsNone([_key, 'api_key']);
        expect(tmdb.log, [
          'tmdb: suggestions failed (refused)',
          'tmdb: suggestions failed (offline)',
        ], reason: 'each logged by its kind, by the client alone');
      });
    } finally {
      debugPrint = printing;
      talker.cleanHistory();
    }
  });

  test("nothing reaches drift's HTTP cache", () {
    fakeAsync((async) {
      final tmdb = _Tmdb()..titles(['Stand-in Film 1']);
      final container = _container(tmdb);
      final member = _listen(container, 'Stand-in');
      async.elapse(kSearchSuggestionDelay);
      expect(_dataOf(member), ['Stand-in Film 1']);
      async.elapse(const Duration(seconds: 1));
      expect(tmdb.cache.writes, 0, reason: 'nothing written');
      expect(
        tmdb.adapter.calls.single.extra.containsKey(SkyNetExtra.cache),
        isFalse,
        reason: 'the request asked nothing of the cache',
      );

      // Kept in memory alone, in TMDB's client's memo: a member for the text
      // made again answers from it, asking nothing.
      expect(tmdb.client.cachedEntries, 1);
      member.close();
      async.elapse(Duration.zero);
      final again = _listen(container, 'Stand-in');
      async.elapse(kSearchSuggestionDelay);
      expect(_dataOf(again), ['Stand-in Film 1']);
      expect(tmdb.adapter.calls, hasLength(1), reason: 'the memo answered');
      expect(tmdb.cache.writes, 0, reason: 'still nothing written');
    });
  });
}
