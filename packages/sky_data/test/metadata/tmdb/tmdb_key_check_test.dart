// Whether TMDB takes a key (plan 6E, Ruling 6E-R11): what is asked, and what
// each answer means. Over the app's HTTP client, whose network is a scripted
// adapter.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        TmdbBlocked,
        TmdbClient,
        TmdbNoKey,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

const _one = 'fixture-one';
const _other = 'fixture-other';

void main() {
  setUp(holdToLoopback);

  late ScriptedAdapter net;
  late RecordingHttpCacheStore store;
  late RecordingLog log;
  late Dio dio;

  setUp(() {
    net = ScriptedAdapter();
    store = RecordingHttpCacheStore();
    log = RecordingLog();
    dio = metadataDio(cache: store, adapter: net);
  });

  TmdbClient client([String key = _one]) =>
      TmdbClient(dio: () => dio, apiKey: () => key, log: log.call);

  test('asks once, for the one address that is there for it', () async {
    net.enqueue(ScriptedAnswer.json({'success': true, 'status_code': 1}));
    await client(' $_one ').checkKey();
    final asked = net.calls.single.uri;
    expect(asked.path, '/3/authentication');
    expect(asked.queryParameters, {'api_key': _one});
    expect(log.lines, isEmpty);
  });

  test('says what each answer means, and tries no second time', () async {
    for (final (answer, means) in <(ScriptedAnswer, Matcher)>[
      (
        ScriptedAnswer.json({'success': false, 'status_code': 7}, status: 401),
        isA<TmdbRefused>(),
      ),
      (ScriptedAnswer.json({'success': false}), isA<TmdbUnreadable>()),
      (
        ScriptedAnswer.bytes(
          utf8.encode('<html>Sign in to the hotel</html>'),
          headers: {
            'content-type': ['text/html'],
          },
        ),
        isA<TmdbUnreadable>(),
      ),
      (
        ScriptedAnswer.bytes(utf8.encode('Not here'), status: 403),
        isA<TmdbBlocked>(),
      ),
      (ScriptedAnswer.json({}, status: 429), isA<TmdbRateLimited>()),
      (ScriptedAnswer.json({}, status: 503), isA<TmdbOffline>()),
      (
        ScriptedAnswer.error(DioExceptionType.connectionError),
        isA<TmdbOffline>(),
      ),
    ]) {
      final before = net.calls.length;
      net.enqueue(answer);
      await expectLater(client().checkKey(), throwsA(means));
      expect(net.calls, hasLength(before + 1), reason: '$means');
    }
    expect(log.lines, everyElement(startsWith('tmdb: key failed (')));
    expect(log.lines.join(), isNot(contains(_one)));
  });

  test('two keys asked about at once each get their own answer', () async {
    final first = Completer<ScriptedAnswer>();
    net
      ..enqueue(ScriptedAnswer.hold(first))
      ..enqueue(ScriptedAnswer.json({'success': false}, status: 401));
    final one = client().checkKey();
    await pumpEventQueue();
    await expectLater(client(_other).checkKey(), throwsA(isA<TmdbRefused>()));
    first.complete(ScriptedAnswer.json({'success': true}));
    await one;
    expect(
      [for (final call in net.calls) call.uri.queryParameters['api_key']],
      [_one, _other],
    );
  });

  test('a blank key is none, and asks nobody', () async {
    await expectLater(client('  ').checkKey(), throwsA(isA<TmdbNoKey>()));
    expect(net.calls, isEmpty);
  });
}
