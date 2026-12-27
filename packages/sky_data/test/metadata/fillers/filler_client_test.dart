// Batch 2, part D: which episodes of an anime are filler or a recap, as the two lists
// on the web say it, and how long an answer is kept. Jikan gave none on the day this
// was written: its answers here are made after its documentation.
import 'dart:async' show Completer;
import 'dart:convert' show jsonEncode, utf8;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/src/metadata/fillers/filler_client.dart';
import 'package:sky_data/src/metadata/fillers/filler_list.dart';
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

/// Episodes [first] to [last] as Jikan sends them, a week apart from 1 January 2004,
/// or so that the last one aired on [until].
Map<String, Object?> _jikan(
  int first,
  int last, {
  Set<int> fillers = const {},
  Set<int> recaps = const {},
  bool hasMore = false,
  DateTime? until,
}) => {
  'pagination': {'last_visible_page': 2, 'has_next_page': hasMore},
  'data': [
    for (var n = first; n <= last; n++)
      {
        'mal_id': n,
        'title': 'Episode $n',
        'aired': (until ?? DateTime.utc(2004, 1, 1 + 7 * (last - 1)))
            .subtract(Duration(days: 7 * (last - n)))
            .toIso8601String()
            .replaceFirst('.000Z', '+00:00'),
        'filler': fillers.contains(n),
        'recap': recaps.contains(n),
      },
  ],
};

/// A row of a show's page at animefillerlist.com.
String _row(int number, String kind, {String day = '2007-02-15'}) =>
    ' <tr class="$kind ${number.isOdd ? 'odd' : 'even'}" id="eps-$number">'
    '<td class="Number">$number</td><td class="Title">'
    '<a href="/shows/made-up/$number" rel="nofollow">A &amp; filler</a></td>'
    '<td class="Type"><span>$kind</span></td>'
    '<td class="Date">$day</td> </tr>\n';

String _page(List<String> rows) =>
    '<html><body><h1>Made Up Filler List</h1><table class="EpisodeList">\n'
    '<thead><tr><th>#</th></tr></thead><tbody>\n${rows.join()}'
    '</tbody></table></body></html>';

final class _Rig {
  _Rig() {
    dio.httpClientAdapter = adapter;
  }

  final adapter = ScriptedAdapter();
  final dio = Dio();
  final store = RecordingHttpCacheStore();
  final log = RecordingLog();

  /// What time it is.
  DateTime now = DateTime.utc(2026, 12, 28, 12);

  late final client = FillerClient(
    dio: () => dio,
    store: () => store,
    log: log.call,
  );

  Future<FillerList?> mal([CancelToken? token]) => withClock(
    Clock(() => now),
    () => client.ofMyAnimeList(20, cancelToken: token),
  );

  Future<FillerList?> show([String slug = 'made-up']) =>
      withClock(Clock(() => now), () => client.ofShow(slug));

  List<String> get asked => [for (final call in adapter.calls) '${call.uri}'];
}

void main() {
  late _Rig rig;

  setUp(() {
    holdToLoopback();
    rig = _Rig();
  });

  void answer(Object body) =>
      rig.adapter.enqueue(ScriptedAnswer.bytes(utf8.encode(jsonEncode(body))));
  void answerPage(String html) =>
      rig.adapter.enqueue(ScriptedAnswer.bytes(utf8.encode(html)));

  test("reads MyAnimeList's episodes page after page", () async {
    answer(_jikan(1, 100, fillers: {26, 97}, hasMore: true));
    answer(_jikan(101, 130, fillers: {101}, recaps: {102}));
    final list = await rig.mal();
    expect(list!.count, 130);
    expect(list.kinds, {
      26: EpisodeKind.filler,
      97: EpisodeKind.filler,
      101: EpisodeKind.filler,
      102: EpisodeKind.recap,
    });
    expect(list.airDays[130], isNotNull);
    expect(rig.asked, [
      'https://api.jikan.moe/v4/anime/20/episodes?page=1',
      'https://api.jikan.moe/v4/anime/20/episodes?page=2',
    ]);
    for (final call in rig.adapter.calls) {
      expect(call.extra[SkyNetExtra.noRetry], isTrue);
      expect(call.extra['clearance.enabled'], isFalse);
    }
  });

  test("reads a show's page, where story in part is story", () async {
    answerPage(
      _page([
        _row(1, 'manga_canon'),
        _row(2, 'mixed_canon/filler', day: '2007-02-22'),
        _row(3, 'filler', day: ''),
        _row(4, 'anime_canon', day: '2007-03-08'),
      ]),
    );
    final list = await rig.show();
    expect(list!.count, 4);
    expect(list.kinds, {3: EpisodeKind.filler});
    expect(list.airDays, {
      1: FillerList.dayOf(DateTime(2007, 2, 15)),
      2: FillerList.dayOf(DateTime(2007, 2, 22, 23)),
      4: FillerList.dayOf(DateTime(2007, 3, 8)),
    });
    expect(rig.asked, ['https://www.animefillerlist.com/shows/made-up']);
  });

  test('is asked once in 30 days, and each week while the show runs', () async {
    for (final (until, isAskedAfterAWeek) in [
      (DateTime.utc(2010), false),
      (rig.now.subtract(const Duration(days: 3)), true),
    ]) {
      rig = _Rig();
      answer(_jikan(1, 30, recaps: {13}, until: until));
      final first = await rig.mal();
      rig.now = rig.now.add(const Duration(days: 6, hours: 23));
      final again = await rig.mal();
      expect(rig.asked, hasLength(1));
      expect(again!.count, first!.count);
      expect(again.kinds, first.kinds);
      expect(again.airDays, first.airDays);
      rig.now = rig.now.add(const Duration(days: 2));
      answer(_jikan(1, 31, until: until));
      await rig.mal();
      expect(rig.asked, hasLength(isAskedAfterAWeek ? 2 : 1));
      rig.now = rig.now.add(const Duration(days: 22));
      answer(_jikan(1, 31, until: until));
      expect((await rig.mal())!.count, 31);
    }
  });

  group('no answer', () {
    test('is null, told by its kind alone, and is not asked for again on that '
        'day', () async {
      for (final (failure, line) in [
        (
          ScriptedAnswer.error(DioExceptionType.receiveTimeout),
          'jikan: episodes failed (offline)',
        ),
        (
          ScriptedAnswer.bytes(const [], status: 404),
          'jikan: episodes failed (notFound)',
        ),
        (
          ScriptedAnswer.bytes(const [], status: 429),
          'jikan: episodes failed (rateLimited)',
        ),
        (
          ScriptedAnswer.bytes(utf8.encode('<html>')),
          'jikan: episodes failed (unreadable: FormatException)',
        ),
        (
          ScriptedAnswer.bytes(utf8.encode(jsonEncode(_jikan(1, 0)))),
          'jikan: episodes failed (unreadable: FormatException)',
        ),
        // Numbered with a gap: nobody can tell which is meant.
        (
          ScriptedAnswer.bytes(utf8.encode(jsonEncode(_jikan(2, 12)))),
          'jikan: episodes failed (unreadable: FormatException)',
        ),
      ]) {
        rig = _Rig()..adapter.enqueue(failure);
        expect(await rig.mal(), isNull);
        expect(rig.log.lines, [line]);
        rig.now = rig.now.add(const Duration(hours: 23));
        expect(await rig.mal(), isNull);
        expect(rig.asked, hasLength(1), reason: line);
        rig.now = rig.now.add(const Duration(hours: 2));
        answer(_jikan(1, 12));
        expect((await rig.mal())!.count, 12);
      }
    });

    test('in six seconds is none', () async {
      final gate = Completer<ScriptedAnswer>();
      rig.adapter.enqueue(ScriptedAnswer.hold(gate));
      final time = Stopwatch()..start();
      expect(await rig.mal(), isNull);
      expect(time.elapsed, greaterThan(const Duration(seconds: 5)));
      expect(time.elapsed, lessThan(const Duration(seconds: 12)));
      expect(rig.adapter.cancels, 1);
      expect(rig.log.lines, ['jikan: episodes failed (offline)']);
    });

    test('while the device is offline, or for a page that has gone, is '
        'forgotten at once', () async {
      rig.adapter.enqueue(
        ScriptedAnswer.error(DioExceptionType.connectionError),
      );
      expect(await rig.mal(), isNull);
      final gate = Completer<ScriptedAnswer>();
      rig.adapter.enqueue(ScriptedAnswer.hold(gate));
      final token = CancelToken();
      final gone = rig.mal(token);
      await pumpEventQueue();
      token.cancel();
      expect(await gone, isNull);
      expect(rig.log.lines, ['jikan: episodes failed (offline)']);
      expect(rig.store.writes, isEmpty);
      answer(_jikan(1, 12));
      expect((await rig.mal())!.count, 12);
    });

    test('leaves the older one in its place', () async {
      answerPage(_page([_row(1, 'filler')]));
      await rig.show();
      rig.now = rig.now.add(const Duration(days: 31));
      rig.adapter.enqueue(ScriptedAnswer.bytes(const [], status: 503));
      expect((await rig.show())!.kinds, {1: EpisodeKind.filler});
      rig.now = rig.now.add(const Duration(hours: 5));
      expect((await rig.show())!.kinds, {1: EpisodeKind.filler});
      expect(rig.asked, hasLength(2));
    });
  });

  test('a page without rows, or with one left out, is no list', () async {
    for (final page in [
      '<html><h1>Not found</h1></html>',
      _page([_row(1, 'filler'), _row(3, 'filler')]),
    ]) {
      rig = _Rig();
      answerPage(page);
      expect(await rig.show(), isNull);
      expect(rig.log.lines, [
        'fillerlist: episodes failed (unreadable: FormatException)',
      ]);
    }
  });
}
