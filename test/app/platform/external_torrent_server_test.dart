// Plan 4E, Task 4E-12 (4E-R13): the player's torrent server, for a player that is
// no part of the app. It is held before the address is asked for, and let go by
// whatever ends the wait. No server is started and no torrent is fetched.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, StreamResult;
import 'package:skystream/app/platform/external_torrent_server.dart';
import 'package:skystream/common/playback/external_torrent.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/models/torrent_status.dart' show TorrentEntry;
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';

const _hash = '0123456789abcdef0123456789abcdef01234567';
const _magnet = StreamResult(url: 'magnet:?xt=urn:btih:$_hash', source: 'Auto');

/// A torrent service that notes what it hears, in order, and answers when the
/// test says so.
final class _Service extends Fake implements TorrentService {
  final heard = <String>[];
  final asks = <Completer<String?>>[];

  /// How the last that asked says which of several videos is to play.
  late ChooseTorrentVideo choose;

  /// What letting go of it ends in.
  Object? refusal;

  /// Whether a hold stands, once it is asked for.
  bool holds = true;

  @override
  bool get holdsExternal => holds;

  @override
  Future<bool> holdExternal() async {
    heard.add('hold');
    return holds;
  }

  @override
  Future<void> releaseExternal() async {
    heard.add('release');
    if (refusal case final refusal?) throw refusal;
  }

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) {
    heard.add('address');
    if (choose != null) this.choose = choose;
    asks.add(Completer());
    return asks.last.future;
  }
}

/// That it is served at [address].
Matcher _servedAt(String address) => isA<TorrentServed>().having(
  (it) => it.address,
  'address',
  Uri.parse(address),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Service service;
  late ExternalTorrent torrents;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    service = _Service();
    torrents = ProviderContainer.test(
      overrides: [
        torrentServiceProvider.overrideWithValue(service),
        externalTorrentProvider.overrideWith(ExternalTorrentServer.new),
      ],
    ).read(externalTorrentProvider);
  });

  test('it is held before the address is asked for, and stays held', () async {
    final served = torrents.serve(_magnet);
    await pumpEventQueue();
    expect(service.heard, ['hold', 'address']);
    service.asks.single.complete('http://127.0.0.1:1/stream?link=$_hash');
    expect(await served, _servedAt('http://127.0.0.1:1/stream?link=$_hash'));
    expect(service.heard, ['hold', 'address']);
    await torrents.release();
    expect(service.heard.last, 'release');
  });

  test('no address, and a failure, let it go by themselves and log no '
      'torrent', () async {
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    final none = torrents.serve(_magnet);
    await pumpEventQueue();
    service.asks.last.complete(null);
    expect(await none, TorrentNotServed.failed);
    final failed = torrents.serve(_magnet);
    await pumpEventQueue();
    service.asks.last.completeError(StateError('about $_hash'));
    expect(await failed, TorrentNotServed.failed);
    expect(service.heard, [
      for (var i = 0; i < 2; i++) ...['hold', 'address', 'release'],
    ]);
    final log = [for (final line in talker.history) '${line.message}'];
    expect(log, hasLength(2));
    expect(log.join(), isNot(contains(_hash)));
  });

  test('one whose hold has ended over the wait plays nowhere else', () async {
    final served = torrents.serve(_magnet);
    await pumpEventQueue();
    service.holds = false; // the notification's button
    service.asks.single.complete('http://127.0.0.1:1/stream?link=$_hash');
    expect(await served, TorrentNotServed.failed);
    expect(service.heard, ['hold', 'address', 'release']);
  });

  group('on Android, after the app was left over the wait', () {
    void go(List<AppLifecycleState> states) => states.forEach(
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged,
    );
    late Future<TorrentAnswer> served;

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      go([AppLifecycleState.resumed]);
      served = torrents.serve(_magnet);
      await pumpEventQueue();
      go([
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      service.asks.single.complete('http://127.0.0.1:1/stream?link=$_hash');
      await pumpEventQueue();
    });

    const back = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];

    test('the address waits for the return', () async {
      TorrentAnswer? answer;
      unawaited(served.then((it) => answer = it));
      await pumpEventQueue();
      expect(answer, isNull);
      go(back);
      await pumpEventQueue();
      expect(answer, _servedAt('http://127.0.0.1:1/stream?link=$_hash'));
      expect(service.heard, ['hold', 'address']);
    });

    test('there is none once the hold has ended', () async {
      service.holds = false;
      go(back);
      expect(await served, TorrentNotServed.failed);
      expect(service.heard, ['hold', 'address', 'release']);
    });

    test('there is none for whoever has given up', () async {
      await torrents.release();
      go(back);
      expect(await served, TorrentNotServed.failed);
      expect(service.heard, ['hold', 'address', 'release']);
    });
  });

  test('where the system refuses the hold, that is said and no torrent is '
      'asked for', () async {
    service.holds = false;
    expect(await torrents.serve(_magnet), TorrentNotServed.refused);
    expect(service.heard, ['hold', 'release']);
  });

  test('one that can not be let go says so in the log alone', () async {
    service.refusal = StateError('made-up');
    final address = torrents.serve(_magnet);
    await pumpEventQueue();
    service.asks.single.complete(null);
    expect(await address, TorrentNotServed.failed);
    await torrents.release();
    expect(service.heard.where((it) => it == 'release'), hasLength(2));
  });

  test('an answer after it was let go is nobody\'s, and lets go of nothing '
      'more', () async {
    final served = torrents.serve(_magnet);
    await pumpEventQueue();
    await torrents.release();
    service.asks.single.complete('http://127.0.0.1:1/late');
    expect(await served, TorrentNotServed.failed);
    expect(service.heard, ['hold', 'address', 'release']);
  });

  test('a second one takes the place of the first', () async {
    final first = torrents.serve(_magnet);
    await pumpEventQueue();
    final second = torrents.serve(_magnet);
    await pumpEventQueue();
    service.asks.last.complete('http://127.0.0.1:1/second');
    service.asks.first.complete('http://127.0.0.1:1/first');
    expect(await first, TorrentNotServed.failed);
    expect(await second, _servedAt('http://127.0.0.1:1/second'));
    expect(service.heard, isNot(contains('release')));
  });

  test("a season's torrent plays the episode that was asked for, and a film's "
      'the film', () async {
    unawaited(
      torrents.serve(
        _magnet,
        episode: Episode(name: 'Two', url: '', season: 1, episode: 2),
      ),
    );
    await pumpEventQueue();
    expect(
      await service.choose(const [
        TorrentEntry(index: 3, path: 'Pack/Show.S01E01.mkv', sizeBytes: 900),
        TorrentEntry(index: 7, path: 'Pack/Show.S01E02.mkv', sizeBytes: 700),
      ]),
      7,
    );
    unawaited(torrents.serve(_magnet));
    await pumpEventQueue();
    expect(
      await service.choose(const [
        TorrentEntry(index: 1, path: 'Film/A trailer.mkv', sizeBytes: 20),
        TorrentEntry(index: 2, path: 'Film/The film.mkv', sizeBytes: 9000),
      ]),
      2,
    );
  });

  test("no video goes out where their names don't tell which it is: ours asks "
      'the person, and it is said why', () async {
    final served = torrents.serve(
      _magnet,
      episode: Episode(name: 'Two', url: '', season: 1, episode: 2),
    );
    await pumpEventQueue();
    expect(
      await service.choose(const [
        TorrentEntry(index: 1, path: 'Pack/Morning.mkv', sizeBytes: 900),
        TorrentEntry(index: 2, path: 'Pack/Evening.mkv', sizeBytes: 700),
      ]),
      isNull,
    );
    service.asks.single.complete(null);
    expect(await served, TorrentNotServed.unclear);
    expect(service.heard.last, 'release');
  });

  test('it serves nothing on an iPhone, and no link that is no '
      'torrent', () async {
    expect(torrents.canServe, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(torrents.canServe, isTrue);
    expect(
      await torrents.serve(
        const StreamResult(url: 'https://cdn.test/1.mp4', source: 'Auto'),
      ),
      TorrentNotServed.failed,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(torrents.canServe, isFalse);
    expect(await torrents.serve(_magnet), TorrentNotServed.failed);
    expect(service.heard, isEmpty);
  });
}
