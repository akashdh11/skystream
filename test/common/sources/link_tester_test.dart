// Phase 4 (4A-5; 4A-R11): the tests of a list's links: whose are tested, six
// at a time; what of a test lasts, and what ends one.
import 'dart:async';
import 'dart:typed_data' show Uint8List;

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, NuvioScraper, NuvioStream, StremioStream;
import 'package:skystream/common/sources/link_tester.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/common/sources/source_row.dart' show SourceReach;
import 'package:skystream/core/network/link_probe_service.dart';

/// A test that was asked for, answered by hand.
final class _Asked {
  _Asked(this.url, this.headers, this.scope);

  final String url;
  final Map<String, String>? headers;
  final CallScope scope;
  final _answer = Completer<LinkTestResult>();

  Future<void> answer(LinkTestResult result) async {
    if (!_answer.isCompleted) _answer.complete(result);
    await pumpEventQueue();
  }
}

/// The app's service, with every test answered by hand.
final class _Probe extends LinkProbeService {
  _Probe() : super(Dio());

  final asked = <_Asked>[];

  /// The addresses asked for so far, by their last part.
  List<String> get names => [for (final one in asked) one.url.split('/').last];

  _Asked operator [](String name) =>
      asked.lastWhere((one) => one.url.endsWith('/$name'));

  @override
  Future<LinkTestResult> test(
    String url, {
    Map<String, String>? headers,
    required CallScope scope,
  }) {
    final one = _Asked(url, headers, scope);
    asked.add(one);
    unawaited(scope.whenCancelled.then((_) => one.answer(_untested)));
    return one._answer.future;
  }
}

/// A tester over [probe], its scope, and how often it told of a change.
final class _Tests {
  _Tests({LinkProbeService? probe}) {
    tester = LinkTester(
      probe: probe ?? this.probe,
      scope: scope,
      onChange: () => told++,
    );
  }

  final probe = _Probe();
  final scope = CallScope();
  late final LinkTester tester;
  int told = 0;

  /// How each link that has a test shows it, by its number.
  Map<int, SourceReach> get reaches => {
    for (final MapEntry(:key, :value) in tester.tests.entries) key: value.reach,
  };
}

const _works = LinkTestResult(LinkTestOutcome.works, height: 1080);
const _gone = LinkTestResult(LinkTestOutcome.refused, status: 404);
const _untested = LinkTestResult(LinkTestOutcome.untested);

final _scraper = NuvioScraper(
  repositoryUrl: 'https://repo.test/manifest.json',
  scraperId: 'one',
  name: 'One',
  version: '1.0.0',
  filename: 'one.js',
);

/// A stream as a scraper answers it, at `https://cdn.test/<name>`.
NuvioStream _stream(
  String name, {
  String quality = '1080p',
  Map<String, String>? headers,
  String? infoHash,
}) => NuvioStream.fromJson({
  'url': name.contains(':') ? name : 'https://cdn.test/$name',
  'quality': quality,
  'headers': ?headers,
  'infoHash': ?infoHash,
})!.foundBy(_scraper);

/// The link numbered [id] of a scraper's stream, called [name] or as [id].
SourceLink _link(int id, [String? name]) =>
    SourceLink.nuvio(id, _stream(name ?? '$id'));

void main() {
  test('six are tested at a time, in the order of the list, and the next one '
      'as one ends', () async {
    final t = _Tests();
    final links = [
      for (final id in [3, 1, 2, 8, 7, 6, 5, 4]) _link(id),
    ];
    t.tester.test(links);
    expect(t.probe.names, ['3', '1', '2', '8', '7', '6']);
    expect(t.reaches, {
      for (final id in [3, 1, 2, 8, 7, 6]) id: SourceReach.checking,
    });

    await t.probe['2'].answer(_works);
    expect(t.probe.names.skip(6), ['5']);
    expect(t.reaches[2], SourceReach.reachable);
    expect(t.reaches[5], SourceReach.checking);
    await t.probe['3'].answer(_gone);
    await t.probe['1'].answer(_works);
    expect(t.probe.names.skip(7), ['4'], reason: 'the last one');
  });

  test('only a scraper\'s link at a web address is tested, one that names a '
      'torrent too among them, with the headers its scraper gave', () {
    final t = _Tests();
    t.tester.test([
      SourceLink.stremio(
        1,
        StremioStream(
          addon: const ExtensionId(
            ExtensionSystem.stremio,
            'https://a.test/manifest.json',
          ),
          addonName: 'Addon',
          url: 'https://cdn.test/addon',
        ),
      ),
      _link(2, 'magnet:?xt=urn:btih:${'a' * 40}'),
      _link(3, 'rtmp://cdn.test/live'),
      SourceLink.nuvio(
        4,
        _stream('film', headers: {'Referer': 'https://site.test/'}),
      ),
      SourceLink.nuvio(5, _stream('cached', infoHash: 'b' * 40)),
    ]);
    expect(t.probe.names, ['film', 'cached']);
    expect(t.probe['film'].headers, {'Referer': 'https://site.test/'});
    expect(t.reaches.keys, [4, 5]);
  });

  test('what each test found is on the row as it reads there', () async {
    final t = _Tests();
    for (final (outcome, reach) in [
      (LinkTestOutcome.works, SourceReach.reachable),
      (LinkTestOutcome.unseekable, SourceReach.unseekable),
      (LinkTestOutcome.notVideo, SourceReach.notVideo),
      (LinkTestOutcome.refused, SourceReach.unreachable),
      (LinkTestOutcome.unreachable, SourceReach.unreachable),
      (LinkTestOutcome.timedOut, SourceReach.unreachable),
      // Behind a site's check: it stays as one nobody asked.
      (LinkTestOutcome.untested, SourceReach.notChecked),
    ]) {
      t.tester.test([_link(outcome.index)]);
      await t.probe['${outcome.index}'].answer(LinkTestResult(outcome));
      expect(t.reaches, {outcome.index: reach});
    }
  });

  test('a test that finds 1920x800 keeps the link\'s place: that is a 1080p '
      'film', () async {
    final service = LinkProbeService(
      Dio()
        ..httpClientAdapter = _Says(
          '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1,RESOLUTION=1920x800\n'
          'a.m3u8\n',
        ),
    );
    final done = Completer<void>();
    late final LinkTester tester;
    tester = LinkTester(
      probe: service,
      scope: CallScope(),
      onChange: () {
        if (tester.tests[2]?.result != null) done.complete();
      },
    );
    final links = [
      SourceLink.nuvio(1, _stream('a', quality: '720p')),
      SourceLink.nuvio(2, _stream('b.m3u8', quality: '1080p')),
    ];
    List<int> order(List<SourceLink> links) => [
      for (final link in rankLinks(links)) link.id,
    ];
    expect(order(links), [2, 1]);
    final points = links[1].score;

    tester.test([links[1]]);
    await done.future;
    final result = tester.tests[2]!.result!;
    expect(result.height, 1080);
    links[1] = links[1].tested(height: result.height, bytes: result.bytes);
    expect(order(links), [2, 1]);
    expect(links[1].score, points);

    // By its lines alone it would have lost it.
    links[1] = links[1].tested(height: 800);
    expect(order(links), [1, 2]);
  });

  group('what a test found', () {
    test('is kept while its link stands: one that works for its address, any '
        'other for the very answer it was in', () async {
      final t = _Tests();
      final answer = [_link(1), _link(2), _link(3)];
      t.tester.test(answer);
      await t.probe['1'].answer(_works);
      await t.probe['2'].answer(_gone);
      await t.probe['3'].answer(_untested);

      // A list that is looked at again tests nothing again: not even with the
      // links in another order, or with a test's height in them.
      t.tester.test([answer[2], answer[1], answer[0].tested(height: 1080)]);
      expect(t.probe.names, ['1', '2', '3']);

      // Their scraper was asked again, and gave the same: a failure is not
      // remembered.
      t.tester.test([
        for (final link in [_link(11, '1'), _link(12, '2'), _link(13, '3')])
          link.numbered(link.id - 10),
      ]);
      expect(t.probe.names.skip(3), ['2', '3']);
      expect(t.reaches, {
        1: SourceReach.reachable,
        2: SourceReach.checking,
        3: SourceReach.checking,
      });
    });

    test(
      'is over when its address changed, though it has its number',
      () async {
        final t = _Tests();
        t.tester.test([_link(1, 'film?sign=1')]);
        await t.probe['film?sign=1'].answer(_works);
        expect(t.reaches, {1: SourceReach.reachable});

        t.tester.test([_link(1, 'film?sign=2')]);
        expect(t.probe.names, ['film?sign=1', 'film?sign=2']);
        expect(t.reaches, {1: SourceReach.checking});
      },
    );

    test('goes with its link', () async {
      final t = _Tests();
      t.tester.test([_link(1), _link(2)]);
      await t.probe['1'].answer(_works);
      await t.probe['2'].answer(_works);
      t.tester.test([_link(2)]);
      expect(t.reaches.keys, [2]);
    });
  });

  group('a test that runs', () {
    test('ends when its link has gone, or has another address, and gives its '
        'place on', () async {
      final t = _Tests();
      final links = [for (var id = 1; id <= 8; id++) _link(id)];
      t.tester.test(links);
      expect(t.probe.asked, hasLength(6));

      t.tester.test([_link(1, 'other'), ...links.skip(2)]);
      expect(t.probe['1'].scope.isCancelled, isTrue);
      expect(t.probe['2'].scope.isCancelled, isTrue);
      expect(t.probe.names.skip(6), ['other', '7']);
      expect(t.reaches.keys, unorderedEquals([1, 3, 4, 5, 6, 7]));

      await pumpEventQueue();
      expect(t.told, 0, reason: 'what was cancelled has nothing to say');
      expect(t.probe.asked, hasLength(8));
    });

    test('goes on when its link comes again at its address; if it fails then, '
        'the link is tested as it came last', () async {
      final t = _Tests();
      t.tester.test([
        SourceLink.nuvio(1, _stream('a', headers: {'Cookie': 'old'})),
        _link(2),
      ]);
      final again = [
        SourceLink.nuvio(1, _stream('a', headers: {'Cookie': 'new'})),
        _link(2),
      ];
      t.tester.test(again);
      expect(t.probe.names, ['a', '2']);
      expect(t.probe['a'].scope.isCancelled, isFalse);

      await t.probe['2'].answer(_works);
      await t.probe['a'].answer(_gone);
      expect(t.probe.names, ['a', '2', 'a']);
      expect(t.probe['a'].headers, {'Cookie': 'new'});
      expect(t.reaches, {1: SourceReach.checking, 2: SourceReach.reachable});

      await t.probe['a'].answer(_gone);
      expect(t.probe.asked, hasLength(3));
      expect(t.reaches[1], SourceReach.unreachable);
    });

    test('is told of once it ends, and not again until somebody looks; what '
        'the list starts itself is not', () async {
      final t = _Tests();
      t.tester.test([for (var id = 1; id <= 5; id++) _link(id)]);
      expect(t.told, 0);
      await t.probe['1'].answer(_works);
      expect(t.told, 1);
      await t.probe['2'].answer(_works);
      await t.probe['3'].answer(_works);
      expect(t.told, 1);
      expect(t.reaches[3], SourceReach.reachable);
      await t.probe['4'].answer(_works);
      expect(t.told, 2);
    });

    test('ends as the panel closes: nothing is told after, and nothing '
        'tested', () async {
      final t = _Tests();
      final links = [for (var id = 1; id <= 8; id++) _link(id)];
      t.tester.test(links);
      await t.probe['1'].answer(_works);
      expect(t.told, 1);
      expect(t.tester.tests, hasLength(7));
      expect(t.scope.debugChildCount, 6, reason: 'the ended one is let go');

      t.scope.cancel();
      expect(
        t.probe.asked.skip(1).map((one) => one.scope.isCancelled),
        everyElement(isTrue),
      );
      await pumpEventQueue();
      t.tester.test([...links, _link(9)]);
      await pumpEventQueue();
      expect(t.told, 1);
      expect(t.probe.asked, hasLength(7));

      final closed = _Tests()..scope.cancel();
      closed.tester.test(links);
      expect(closed.probe.asked, isEmpty);
      expect(closed.tester.tests, isEmpty);
    });
  });

  test('no address is in what it says of itself', () async {
    final t = _Tests();
    t.tester.test([_link(1, 'made-up-key')]);
    await t.probe['made-up-key'].answer(_gone);
    expect('${t.tester.tests}', allOf(contains('404'), isNot(contains('key'))));
  });
}

/// A server that answers everything with [text].
class _Says implements HttpClientAdapter {
  _Says(this.text);

  final String text;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(text, 200);

  @override
  void close({bool force = false}) {}
}
