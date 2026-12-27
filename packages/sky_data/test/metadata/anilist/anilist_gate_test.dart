// AniList's client's two queues (plan 3A, Rulings 3A-10 and 3A-19; Review
// Focus 3): one request at a time on each; AniList's sends at least
// kAniListMinGap after the last one ended, and ani.zip's 250 ms, on a queue of
// its own; a 429 that sky_net could not cure holding its queue for its
// Retry-After, while sky_net's retries inside a turn keep their own back-off;
// a hold past 10 s failing what waits; a queued twin of an answered request
// spending no gap; and a cancel leaving the queue.
//
// Every case runs under fakeAsync, over the app's HTTP client with the
// client's own gaps and a scripted network that answers each request by the
// call it makes, whichever queue's request comes first, and notes when each
// came. The cases read kAniListMinGap, never its value, so that Ruling
// 3A-19's rate rule changes one line.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListFailure,
        AniListPage,
        AniListRateLimited,
        AniListSection,
        AniZipMapping,
        MetadataCancelled,
        kAniListMinGap;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

Duration _ms(int milliseconds) => Duration(milliseconds: milliseconds);

/// AniList's gap, in milliseconds.
final int _gap = kAniListMinGap.inMilliseconds;

/// ani.zip's gap, the client's default.
const int _aniZipGap = 250;

/// AniList and ani.zip as one case scripts them: each request takes the next
/// answer queued for the call it makes, and the network notes when each came,
/// in milliseconds since the case began.
final class _Network implements HttpClientAdapter {
  _Network() : _start = clock.now();

  final DateTime _start;
  final Map<String, ScriptedAdapter> _byCall = {};
  final List<String> _sends = [];

  /// Each request as it came: `'section 2 at 2000'`.
  List<String> get sends => List.unmodifiable(_sends);

  /// How many held requests were cancelled before they were let go.
  int get cancels =>
      _byCall.values.fold(0, (sum, adapter) => sum + adapter.cancels);

  /// Queues [answer] for the next request for [call]: `'section 2'` for page
  /// 2 of a section, `'search 1'`, `'details 42'`, `'mapping 7'`.
  void enqueue(String call, ScriptedAnswer answer) =>
      _byCall.putIfAbsent(call, ScriptedAdapter.new).enqueue(answer);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final call = _callOf(options);
    _sends.add('$call at ${clock.now().difference(_start).inMilliseconds}');
    return _byCall
        .putIfAbsent(call, ScriptedAdapter.new)
        .fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

/// The call [options] makes, as [_Network.enqueue] names it.
String _callOf(RequestOptions options) {
  if (options.method == 'GET') {
    return 'mapping ${options.uri.queryParameters['anilist_id']}';
  }
  final body = options.data! as Map<String, Object?>;
  final variables = body['variables']! as Map<String, Object?>;
  final operation = RegExp(r'query (\w+)')
      .firstMatch(body['query']! as String)!
      .group(1)!
      .toLowerCase();
  return operation == 'details'
      ? 'details ${variables['id']}'
      : '$operation ${variables['page']}';
}

/// A client over [_Network], and what each call came to. The client keeps its
/// own gaps, unless [zeroGaps].
final class _Rig {
  _Rig({this._zeroGaps = false}) : _start = clock.now();

  final bool _zeroGaps;
  final DateTime _start;
  final _Network network = _Network();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(adapter: network, hook: hook);
  late final AniListClient client = _zeroGaps
      ? AniListClient(
          dio: () => dio,
          log: log.call,
          minGap: Duration.zero,
          aniZipGap: Duration.zero,
        )
      : AniListClient(dio: () => dio, log: log.call);
  final List<String> _ends = [];

  /// How each call ended, in order: `'a answered page 1 of 1 at 300'`.
  List<String> get ends => List.unmodifiable(_ends);

  int get _now => clock.now().difference(_start).inMilliseconds;

  /// Notes how [call], named [name], ends.
  void watch(String name, Future<Object?> call) {
    call.then<void>(
      (answer) => _ends.add('$name ${_describe(answer)} at $_now'),
      onError: (Object error) =>
          _ends.add('$name ${_describe(error)} at $_now'),
    );
  }
}

String _describe(Object? outcome) => switch (outcome) {
  AniListPage(:final page, :final items) =>
    'answered page $page of ${items.map((item) => item.id).join(', ')}',
  AniZipMapping(:final anilistId) => 'answered mapping $anilistId',
  AniListRateLimited(:final retryAfter) =>
    'threw rateLimited(${retryAfter?.inMilliseconds ?? 'no wait'})',
  AniListFailure(:final kind) => 'threw $kind',
  MetadataCancelled() => 'threw MetadataCancelled',
  _ => 'came to something else: $outcome',
};

/// A page of one title, [id], as AniList answers one.
ScriptedAnswer _page(int id) => ScriptedAnswer.json({
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': false},
      'media': [
        {
          'id': id,
          'title': {'romaji': 'Made-up $id'},
        },
      ],
    },
  },
});

/// ani.zip's mapping of [id].
ScriptedAnswer _mapping(int id) => ScriptedAnswer.json({
  'mappings': {'anilist_id': id, 'themoviedb_id': 90000 + id},
});

/// A 429, asking for [seconds] when they are given.
ScriptedAnswer _tooMany({int? seconds}) => ScriptedAnswer.json(
  {
    'errors': [
      {'message': 'Too Many Requests.', 'status': 429},
    ],
    'data': null,
  },
  status: 429,
  headers: {
    if (seconds != null) 'retry-after': ['$seconds'],
  },
);

/// An answer of [status] in AniList's error shape.
ScriptedAnswer _failed(int status) => ScriptedAnswer.json({
  'errors': [
    {'message': 'A made-up failure.', 'status': status},
  ],
  'data': null,
}, status: status);

/// The time [send], `'<call> at <ms>'`, came at.
int _timeOf(String send) => int.parse(send.split(' at ').last);

void main() {
  setUp(holdToLoopback);

  test('three sections asked at once go one at a time, each send at least '
      'kAniListMinGap after the last one ended', () {
    fakeAsync((async) {
      final rig = _Rig();
      final first = Completer<ScriptedAnswer>();
      final second = Completer<ScriptedAnswer>();
      rig.network
        ..enqueue('section 1', ScriptedAnswer.hold(first))
        ..enqueue('section 2', ScriptedAnswer.hold(second))
        ..enqueue('section 3', _page(3));
      rig
        ..watch('trending', rig.client.section(AniListSection.trending))
        ..watch('movies', rig.client.section(AniListSection.movies, page: 2))
        ..watch(
          'coming soon',
          rig.client.section(AniListSection.comingSoon, page: 3),
        );

      async.elapse(_ms(300));
      expect(rig.network.sends, ['section 1 at 0'], reason: 'one at a time');
      // The first send ends at 300.
      first.complete(_page(1));
      async.elapse(_ms(_gap - 1));
      expect(rig.network.sends, hasLength(1), reason: 'not inside the gap');
      async.elapse(_ms(1));
      expect(rig.network.sends, hasLength(2));
      // The second ends 500 ms after it was sent.
      async.elapse(_ms(500));
      second.complete(_page(2));
      async.elapse(_ms(_gap * 2));

      final secondEnded = 300 + _gap + 500;
      expect(rig.network.sends, [
        'section 1 at 0',
        'section 2 at ${300 + _gap}',
        'section 3 at ${secondEnded + _gap}',
      ]);
      expect(rig.ends, [
        'trending answered page 1 of 1 at 300',
        'movies answered page 2 of 2 at $secondEnded',
        'coming soon answered page 3 of 3 at ${secondEnded + _gap}',
      ]);
    });
  });

  test('a queued twin of an answered request sends nothing and spends no gap: '
      'the request behind it goes kAniListMinGap after the first send', () {
    fakeAsync((async) {
      final rig = _Rig();
      final first = Completer<ScriptedAnswer>();
      rig.network
        ..enqueue('section 1', ScriptedAnswer.hold(first))
        ..enqueue('section 2', _page(2));
      // The twin, Explore's Anime hero, asks what the first row asks.
      rig
        ..watch('row', rig.client.section(AniListSection.trending))
        ..watch('twin', rig.client.section(AniListSection.trending))
        ..watch('behind', rig.client.section(AniListSection.trending, page: 2));

      async.elapse(_ms(300));
      first.complete(_page(1));
      async.elapse(_ms(_gap * 3));
      expect(rig.network.sends, [
        'section 1 at 0',
        'section 2 at ${300 + _gap}',
      ]);
      expect(rig.ends, [
        'row answered page 1 of 1 at 300',
        'twin answered page 1 of 1 at 300',
        'behind answered page 2 of 2 at ${300 + _gap}',
      ]);
    });
  });

  test('a call the memo answers comes at once, not behind a request in '
      'flight', () {
    fakeAsync((async) {
      final rig = _Rig();
      final slowPage = Completer<ScriptedAnswer>();
      final slowMapping = Completer<ScriptedAnswer>();
      rig.network
        ..enqueue('section 1', _page(1))
        ..enqueue('mapping 7', _mapping(7))
        ..enqueue('section 2', ScriptedAnswer.hold(slowPage))
        ..enqueue('mapping 8', ScriptedAnswer.hold(slowMapping));
      rig
        ..watch('row', rig.client.section(AniListSection.trending))
        ..watch('hero', rig.client.mapping(7));
      // Past both gaps, a page and a mapping not yet kept go at once, and take
      // their time.
      final slow = _gap + 300;
      async.elapse(_ms(slow));
      rig
        ..watch(
          'slow row',
          rig.client.section(AniListSection.trending, page: 2),
        )
        ..watch('slow hero', rig.client.mapping(8));
      async.elapse(_ms(500));
      // 500 ms on, while those are in flight, the kept ones are asked again.
      rig
        ..watch('row again', rig.client.section(AniListSection.trending))
        ..watch('hero again', rig.client.mapping(7));
      async.elapse(_ms(500));
      slowPage.complete(_page(2));
      slowMapping.complete(_mapping(8));
      async.elapse(_ms(100));

      expect(
        rig.network.sends,
        unorderedEquals([
          'section 1 at 0',
          'mapping 7 at 0',
          'section 2 at $slow',
          'mapping 8 at $slow',
        ]),
      );
      expect(
        rig.ends,
        unorderedEquals([
          'row answered page 1 of 1 at 0',
          'hero answered mapping 7 at 0',
          'row again answered page 1 of 1 at ${slow + 500}',
          'hero again answered mapping 7 at ${slow + 500}',
          'slow row answered page 2 of 2 at ${slow + 1000}',
          'slow hero answered mapping 8 at ${slow + 1000}',
        ]),
      );
    });
  });

  test("a 429 that sky_net could not cure holds the gate for its Retry-After, "
      'and the next request waits it out', () {
    fakeAsync((async) {
      final rig = _Rig();
      // sky_net waits the 3 s twice, inside the turn; the third 429 is the
      // client's, which holds the gate 3 s from then.
      for (var n = 0; n < 3; n++) {
        rig.network.enqueue('section 1', _tooMany(seconds: 3));
      }
      rig.network.enqueue('section 2', _page(2));
      rig
        ..watch('held', rig.client.section(AniListSection.trending))
        ..watch('behind', rig.client.section(AniListSection.movies, page: 2));
      async.elapse(const Duration(seconds: 20));

      // At the hold's end, 9000, not kAniListMinGap after the last 429; or at
      // the gap's end, should the rate rule set a gap longer than the hold.
      final behind = math.max(9000, 6000 + _gap);
      expect(rig.network.sends, [
        'section 1 at 0',
        'section 1 at 3000',
        'section 1 at 6000',
        'section 2 at $behind',
      ]);
      expect(rig.ends, [
        'held threw rateLimited(3000) at 6000',
        'behind answered page 2 of 2 at $behind',
      ]);
      expect(rig.log.lines, ['anilist: section failed (rateLimited)']);
    });

    // A 429 that names no wait holds the gate 2 s. sky_net's own back-off,
    // with its jitter, decides when the last 429 comes.
    fakeAsync((async) {
      final rig = _Rig();
      for (var n = 0; n < 3; n++) {
        rig.network.enqueue('section 1', _tooMany());
      }
      rig.network.enqueue('section 2', _page(2));
      rig
        ..watch('held', rig.client.section(AniListSection.trending))
        ..watch('behind', rig.client.section(AniListSection.movies, page: 2));
      async.elapse(const Duration(seconds: 20));

      final sends = rig.network.sends;
      expect(sends, hasLength(4));
      final lastTry = _timeOf(sends[2]);
      final behind = lastTry + math.max(2000, _gap);
      expect(sends.last, 'section 2 at $behind');
      expect(rig.ends, [
        'held threw rateLimited(no wait) at $lastTry',
        'behind answered page 2 of 2 at $behind',
      ]);
    });
  });

  test("a 429's hold binds a queue with no gap too: the request behind it "
      'waits the hold out', () {
    fakeAsync((async) {
      // A client with no gaps, as the device suite's memo filler asks (N5):
      // no gap spaces its turns, so the hold alone keeps the next send back.
      final rig = _Rig(zeroGaps: true);
      for (var n = 0; n < 3; n++) {
        rig.network.enqueue('section 1', _tooMany(seconds: 3));
      }
      rig.network.enqueue('section 2', _page(2));
      rig
        ..watch('held', rig.client.section(AniListSection.trending))
        ..watch('behind', rig.client.section(AniListSection.movies, page: 2));
      async.elapse(const Duration(seconds: 20));

      expect(rig.network.sends, [
        'section 1 at 0',
        'section 1 at 3000',
        'section 1 at 6000',
        'section 2 at 9000',
      ]);
      expect(rig.ends, [
        'held threw rateLimited(3000) at 6000',
        'behind answered page 2 of 2 at 9000',
      ]);
    });
  });

  test('a failure that is no 429 holds nothing: the turn behind it goes '
      'kAniListMinGap after it ended', () {
    fakeAsync((async) {
      final rig = _Rig();
      // A 404, a 401 and an answer of the wrong shape, each at once; then a
      // 500 that sky_net sends twice more, after its own back-off.
      rig.network
        ..enqueue('section 1', _failed(404))
        ..enqueue('section 2', _failed(401))
        ..enqueue('section 3', ScriptedAnswer.json({'data': null}))
        ..enqueue('section 4', _failed(500))
        ..enqueue('section 4', _failed(500))
        ..enqueue('section 4', _failed(500))
        ..enqueue('section 5', _page(5));
      for (var page = 1; page <= 5; page++) {
        rig.watch(
          'section $page',
          rig.client.section(AniListSection.trending, page: page),
        );
      }
      // Four gaps, and sky_net's two back-offs, under 2 s.
      async.elapse(_ms(4 * _gap + 5000));

      final sends = rig.network.sends;
      expect(sends, hasLength(7));
      expect(sends.take(4), [
        'section 1 at 0',
        'section 2 at $_gap',
        'section 3 at ${2 * _gap}',
        'section 4 at ${3 * _gap}',
      ]);
      final lastTry = _timeOf(sends[5]);
      expect(sends.last, 'section 5 at ${lastTry + _gap}');
      expect(rig.ends, [
        'section 1 threw notFound at 0',
        'section 2 threw refused at $_gap',
        'section 3 threw unreadable at ${2 * _gap}',
        'section 4 threw offline at $lastTry',
        'section 5 answered page 5 of 5 at ${lastTry + _gap}',
      ]);
    });
  });

  test("sky_net's retries inside a turn keep their own back-off, and the next "
      "turn goes kAniListMinGap after the turn's end", () {
    fakeAsync((async) {
      final rig = _Rig();
      // A 500, which sky_net sends again after its own back-off, 400 to 600
      // ms: inside AniList's gap, which spaces turns, not a turn's retries.
      rig.network
        ..enqueue('section 1', _failed(500))
        ..enqueue('section 1', _page(1))
        ..enqueue('section 2', _page(2));
      rig
        ..watch('retried', rig.client.section(AniListSection.trending))
        ..watch('behind', rig.client.section(AniListSection.movies, page: 2));
      async.elapse(_ms(_gap + 2000));

      final sends = rig.network.sends;
      expect(sends, hasLength(3));
      expect(sends.first, 'section 1 at 0');
      expect(sends[1], startsWith('section 1 at '));
      final retry = _timeOf(sends[1]);
      expect(retry, inInclusiveRange(400, 600));
      expect(retry, lessThan(_gap));
      expect(sends.last, 'section 2 at ${retry + _gap}');
      expect(rig.ends, [
        'retried answered page 1 of 1 at $retry',
        'behind answered page 2 of 2 at ${retry + _gap}',
      ]);
    });
  });

  test('a hold past 10 s fails the queued requests at once as rateLimited, '
      'sending nothing', () {
    fakeAsync((async) {
      final rig = _Rig();
      rig.network
        ..enqueue('section 1', _tooMany(seconds: 30))
        ..enqueue('section 5', _page(5));
      rig
        ..watch('a', rig.client.section(AniListSection.trending))
        ..watch('b', rig.client.section(AniListSection.movies, page: 2))
        ..watch('c', rig.client.search('Sutandoin', page: 3));
      async.elapse(const Duration(seconds: 15));
      rig.watch('d', rig.client.details(4));
      async.elapse(const Duration(seconds: 5));
      // At 20 s, 10 s are left: the gate's limit itself, which e waits out.
      rig.watch('e', rig.client.section(AniListSection.trending, page: 5));
      async.elapse(const Duration(seconds: 15));

      expect(rig.network.sends, ['section 1 at 0', 'section 5 at 30000']);
      expect(rig.ends, [
        'a threw rateLimited(30000) at 0',
        'b threw rateLimited(30000) at 0',
        'c threw rateLimited(30000) at 0',
        'd threw rateLimited(15000) at 15000',
        'e answered page 5 of 5 at 30000',
      ]);
      expect(rig.log.lines, [
        'anilist: section failed (rateLimited)',
        'anilist: section failed (rateLimited)',
        'anilist: search failed (rateLimited)',
        'anilist: details failed (rateLimited)',
      ]);
    });
  });

  // Plan 3A's final fix wave (the final review's M3): a CDN or a proxy in
  // front of AniList can answer 429 with an hour's or a day's Retry-After,
  // which would hold Anime mode for the session. AniList's own ask 60 s.
  test("a 429's hold lasts 5 minutes at most: a day's Retry-After holds the "
      'gate for 5 minutes, and then a request is sent', () {
    fakeAsync((async) {
      final rig = _Rig();
      rig.network
        ..enqueue('section 1', _tooMany(seconds: 86400))
        ..enqueue('section 3', _page(3));
      rig.watch('a', rig.client.section(AniListSection.trending));
      async.elapse(const Duration(minutes: 4));
      // A minute of the hold is left: past the gate's limit, so b fails at
      // once, sending nothing.
      rig.watch('b', rig.client.section(AniListSection.movies, page: 2));
      async.elapse(const Duration(seconds: 50));
      // 10 s are left: the gate's limit itself, which c waits out.
      rig.watch('c', rig.client.section(AniListSection.trending, page: 3));
      async.elapse(const Duration(seconds: 15));

      expect(rig.network.sends, ['section 1 at 0', 'section 3 at 300000']);
      expect(rig.ends, [
        // The failure gives the wait the 429 asked for; the gate holds 5
        // minutes of it.
        'a threw rateLimited(86400000) at 0',
        'b threw rateLimited(60000) at 240000',
        'c answered page 3 of 3 at 300000',
      ]);
    });
  });

  test('a cancel while queued sends nothing, and the next request goes', () {
    fakeAsync((async) {
      final rig = _Rig();
      final first = Completer<ScriptedAnswer>();
      rig.network
        ..enqueue('section 1', ScriptedAnswer.hold(first))
        ..enqueue('section 4', _page(4));
      final inLine = CancelToken();
      final inGap = CancelToken();
      rig
        ..watch('a', rig.client.section(AniListSection.trending))
        ..watch(
          'b',
          rig.client.section(
            AniListSection.trending,
            page: 2,
            cancelToken: inLine,
          ),
        )
        ..watch(
          'c',
          rig.client.section(
            AniListSection.trending,
            page: 3,
            cancelToken: inGap,
          ),
        )
        ..watch('d', rig.client.section(AniListSection.trending, page: 4));

      // At 200, b waits in line behind a.
      async.elapse(_ms(200));
      inLine.cancel();
      // a's send ends at 500.
      async.elapse(_ms(300));
      first.complete(_page(1));
      // At 600, c's turn has come, and it waits for its gap.
      async.elapse(_ms(100));
      inGap.cancel();
      async.elapse(_ms(_gap * 2));

      // d goes the gap after a's send ended: c's wait spent nothing.
      expect(rig.network.sends, [
        'section 1 at 0',
        'section 4 at ${500 + _gap}',
      ]);
      expect(rig.ends, [
        'b threw MetadataCancelled at 200',
        'a answered page 1 of 1 at 500',
        'c threw MetadataCancelled at 600',
        'd answered page 4 of 4 at ${500 + _gap}',
      ]);
      expect(rig.log.entries, isEmpty);
      expect(rig.client.debugGates.aniList.debugWakeListeners, 0);
    });
  });

  test("ani.zip's mappings go one at a time, 250 ms apart, on a queue of "
      'their own', () {
    fakeAsync((async) {
      final rig = _Rig();
      final firstMapping = Completer<ScriptedAnswer>();
      rig.network
        ..enqueue('mapping 1', ScriptedAnswer.hold(firstMapping))
        ..enqueue('mapping 2', _mapping(2))
        ..enqueue('mapping 3', _mapping(3))
        ..enqueue('section 1', _page(1))
        ..enqueue('section 2', _page(2));
      // A hero's mappings and two rows, asked at once.
      rig
        ..watch('mapping 1', rig.client.mapping(1))
        ..watch('row 1', rig.client.section(AniListSection.trending))
        ..watch('mapping 2', rig.client.mapping(2))
        ..watch('row 2', rig.client.section(AniListSection.movies, page: 2))
        ..watch('mapping 3', rig.client.mapping(3));

      // The first mapping's send ends at 100.
      async.elapse(_ms(100));
      firstMapping.complete(_mapping(1));
      async.elapse(_ms(_gap + 1000));

      List<String> sendsOf(String call) => [
        for (final send in rig.network.sends)
          if (send.startsWith(call)) send,
      ];
      // ani.zip's queue goes at its own pace, and AniList's, beside it, at
      // its own: neither waits for the other.
      expect(sendsOf('mapping'), [
        'mapping 1 at 0',
        'mapping 2 at ${100 + _aniZipGap}',
        'mapping 3 at ${100 + 2 * _aniZipGap}',
      ]);
      expect(sendsOf('section'), ['section 1 at 0', 'section 2 at $_gap']);
      expect(rig.ends, [
        'row 1 answered page 1 of 1 at 0',
        'mapping 1 answered mapping 1 at 100',
        'mapping 2 answered mapping 2 at ${100 + _aniZipGap}',
        'mapping 3 answered mapping 3 at ${100 + 2 * _aniZipGap}',
        'row 2 answered page 2 of 2 at $_gap',
      ]);
    });
  });
}
