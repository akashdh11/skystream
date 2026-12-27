// What IntroDB is asked: each episode once, and nothing while it has asked for a
// rest. The service keeps its answers for the whole run, so
// each case here has a series of its own.
import 'dart:async' show Completer;

import 'package:dio/dio.dart' show Dio, DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/features/skip/data/intro_db_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

var _lastId = 1000000;

void main() {
  late ScriptedAdapter network;
  late Dio dio;
  late String series;

  setUp(() {
    network = ScriptedAdapter();
    // The client of the app's own, which gives an answer it doesn't like as an error.
    dio = createSkyDio(SkyHttpConfig.v2Compatible)..httpClientAdapter = network;
    series = 'tt${++_lastId}';
  });
  tearDown(() => dio.close(force: true));

  /// Asked by a service of its own each time, as the player does.
  Future<List<(double, double, SkipType)>> ask({int episode = 4}) async => [
    for (final part in await IntroDbService(
      dio,
    ).getSkipSegments(imdbId: series, season: 2, episode: episode))
      (part.startTime, part.endTime, part.type),
  ];

  Map<String, Object?> part(num start, num end) => {
    'start_ms': start * 1000,
    'end_ms': end * 1000,
    'start_sec': start,
    'end_sec': end,
    'confidence': 0.9,
    'submission_count': 3,
  };

  /// As its documentation shows an answer: a part that nobody has entered is null.
  ScriptedAnswer answer({Object? intro, Object? recap, Object? outro}) =>
      ScriptedAnswer.json({
        'imdb_id': series,
        'media_type': 'tv',
        'season': 2,
        'episode': 4,
        'intro': intro,
        'recap': recap,
        'outro': outro,
        'post_credits': null,
        'no_recap': true,
      });

  test(
    'the series, the season and the episode are sent, and nothing else',
    () async {
      network.enqueue(answer(intro: part(61.5, 90), outro: part(2400, 2460)));
      expect(await ask(), [
        (61.5, 90.0, SkipType.intro),
        (2400.0, 2460.0, SkipType.outro),
      ]);
      final call = network.calls.single;
      expect(call.uri.host, 'api.introdb.app');
      expect(call.uri.queryParameters, {
        'imdb_id': series,
        'season': '2',
        'episode': '4',
      });
      expect(call.data, isNull);
      // Nobody waits for it, so a bot check in its place opens no browser.
      expect(call.extra[ClearanceExtra.enabled], isFalse);
    },
  );

  test('an episode is asked about once, also where nobody knows it or the '
      'server is away', () async {
    network.enqueue(answer());
    expect(await ask(), isEmpty);
    expect(await ask(), isEmpty);
    expect(network.calls, hasLength(1));

    network.enqueue(ScriptedAnswer.error(DioExceptionType.connectionTimeout));
    expect(await ask(episode: 5), isEmpty);
    expect(await ask(episode: 5), isEmpty);
    expect(network.calls, hasLength(2));
  });

  test('one that starts again meanwhile waits for the same answer', () async {
    final gate = Completer<ScriptedAnswer>();
    network.enqueue(ScriptedAnswer.hold(gate));
    final both = Future.wait([ask(), ask()]);
    await pumpEventQueue();
    gate.complete(answer(intro: part(10, 70)));
    expect(await both, [
      for (var i = 0; i < 2; i++) [(10.0, 70.0, SkipType.intro)],
    ]);
    expect(network.calls, hasLength(1));
  });

  // The last one: its rest is every service's.
  test('after a 429 nobody asks until the time it names is over, and then the '
      'episode is asked about again', () async {
    network.enqueue(
      ScriptedAnswer.json(
        const {'error': 'slow down'},
        status: 429,
        headers: {
          'retry-after': ['1'],
        },
      ),
    );
    expect(await ask(), isEmpty);
    expect(await ask(), isEmpty);
    expect(await ask(episode: 5), isEmpty);
    expect(network.calls, hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    network.enqueue(answer(intro: part(10, 70)));
    expect(await ask(), [(10.0, 70.0, SkipType.intro)]);
    expect(network.calls, hasLength(2));
  });
}
