/// The session behind the player's screen: what it owns, and the parts of it
/// that need no screen.
library;

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/playback_history.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/application/torrent_watch.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/domain/playback_progress.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';

import '../../support/fake_watch_tracker.dart';
import 'support/neutral_player_harness.dart';
import 'support/player_finders.dart';
import 'support/recording_player_system.dart';
import 'vlc_screen_harness.dart';

const _a = 'https://a.test/film.mp4';
const _b = 'https://b.test/film.mp4';
const _c = 'https://c.test/film.mp4';
const _three = <StreamResult>[
  StreamResult(url: _a, source: 'A', providerName: 'A'),
  StreamResult(url: _b, source: 'B', providerName: 'B'),
  StreamResult(url: _c, source: 'C', providerName: 'C'),
];

/// Writes down what a session asks of its screen.
class _Host implements PlayerSessionHost {
  final List<String> asked = <String>[];

  @override
  void clearLock() => asked.add('clear the lock');
  @override
  void showToast(PlayerNotice notice) => asked.add('${notice.runtimeType}');
  @override
  void leaveQuietly() => asked.add('leave');
  @override
  void showControls() => asked.add('show the controls');
}

/// The torrent server: one torrent, and an answer that [gate] can hold back.
class _Server implements TorrentService {
  int asked = 0;
  int holds = 0;
  int releases = 0;
  Completer<void>? gate;

  @override
  Future<TorrentStatus?> getCurrentStatus() async {
    asked++;
    await gate?.future;
    return TorrentStatus.fromMap(const <dynamic, dynamic>{'title': 'Pack'});
  }

  @override
  Future<TorrentHold> hold(String holder) async {
    holds++;
    return TorrentHold.forTesting(holder);
  }

  @override
  Future<void> release(TorrentHold claim) async => releases++;
  @override
  Future<void> releaseExternal() async {}
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakePlayerEngine engine;
  setUp(() {
    engine = FakePlayerEngine();
    installEngineMocks();
  });
  tearDown(removeEngineMocks);

  testWidgets(
    'the screen owns one session, and leaving disposes of its engine last',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayerOn(tester, engine);
      final session = playerHooks(tester).debugSession;
      expect(session.engine, same(engine));
      expect(session.playback, same(playerHooks(tester).debugPlayback));

      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      expect(engine.calls.last, 'dispose');
    },
  );

  testWidgets(
    'two picks in a row hand the engine only the second',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayerOn(tester, engine, preloadedStreams: _three);
      await firstFrame(tester, engine);
      final session = playerHooks(tester).debugSession;
      engine.calls.clear();
      session
        ..pickSource(1, onTrial: true)
        ..pickSource(2, onTrial: true);
      await settle(tester);
      expect(opens(engine), [
        startsWith('open:$_c'),
      ], reason: 'the first sees that a newer one has begun, and stops');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a failure with no source left reaches the failed stage, and nothing is '
    'told to play again',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayerOn(
        tester,
        engine,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await firstFrame(tester, engine);
      final session = playerHooks(tester).debugSession;
      expect((session.stage, session.pictureUp), (PlayerStage.playing, true));
      engine.calls.clear();
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(session.stage, PlayerStage.failed);
      expect(session.failure, isA<NoSourcesPlayableFailure>());
      expect(opens(engine), isEmpty);
      expect(engine.calls, isNot(contains('play')));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a session needs no screen: it opens, moves on, gives up and '
      'lets go', (tester) async {
    debugMonotonicMicros = 0;
    addTearDown(() => debugMonotonicMicros = null);
    final host = _Host();
    final system = RecordingPlayerSystem();
    final fake = FakePlayerEngine();
    const tv = DeviceProfile(isTv: true);
    final container = ProviderContainer(
      overrides: playerOverrides([
        playerEngineBuilderProvider.overrideWithValue(() => fake),
        sourceCheckProvider.overrideWithValue(goneCheck),
      ], profile: tv),
    );
    addTearDown(container.dispose);
    final session = PlayerSession(
      args: PlayerSessionArgs(
        item: MultimediaItem(
          title: 'Film',
          url: 'https://site.test/film',
          posterUrl: '',
        ),
        videoUrl: 'https://site.test/film',
        moreEpisodes: false,
        preloadedStreams: _three,
      ),
      read: container.read,
      host: host,
      system: system,
    );
    expect(session.stage, PlayerStage.resolving);
    session.start();
    await settle(tester);
    expect(session.stage, PlayerStage.playing);
    expect(opens(fake), ['open:$_a@0']);
    expect((session.pictureUp, session.openingIndex), (false, 0));

    await firstFrame(tester, fake);
    expect(session.pictureUp, isTrue);
    expect(host.asked, contains('show the controls'));

    fake.fail(FailureKind.source);
    await settle(tester);
    expect(opens(fake).last, startsWith('open:$_b'));
    expect(session.failReason?.source, _three.first);

    session
      ..pickSource(1, onTrial: false)
      ..pickSource(2, onTrial: false);
    await settle(tester);
    expect(opens(fake).last, startsWith('open:$_c'));
    fake.fail(FailureKind.source);
    await settle(tester);
    expect(
      opens(fake).last,
      startsWith('open:$_b'),
      reason: 'a pick left it, it never failed',
    );
    fake.fail(FailureKind.source);
    await settle(tester);
    expect(session.stage, PlayerStage.failed);
    expect(session.failure, isA<NoSourcesPlayableFailure>());
    expect(host.asked, isNot(contains('leave')));

    final before = host.asked.length;
    session.dispose();
    await settle(tester);
    expect(fake.calls.last, 'dispose');
    expect(system.log.last, 'keepScreenOn(false)');
    expect(host.asked, hasLength(before));
  });

  group('the torrent watch', () {
    late _Server server;
    late TorrentWatch watch;
    late int told;
    setUp(() {
      server = _Server();
      final container = ProviderContainer(
        overrides: [torrentServiceProvider.overrideWithValue(server)],
      );
      addTearDown(container.dispose);
      told = 0;
      watch = TorrentWatch(read: container.read)..addListener(() => told++);
    });

    test('asks every three seconds until it is stopped, and holds the server '
        'until it goes', () {
      fakeAsync((async) {
        watch
          ..start()
          ..start();
        async.elapse(const Duration(seconds: 3));
        expect((server.asked, told, watch.status?.title), (1, 1, 'Pack'));
        watch.stop();
        async.elapse(const Duration(seconds: 6));
        expect(server.asked, 1);
        expect((server.holds, server.releases), (1, 0));
        watch.dispose();
        async.flushMicrotasks();
        expect((server.holds, server.releases), (1, 1));
      });
    });

    test("drops the answer that comes once the torrent isn't the one that "
        'plays', () {
      fakeAsync((async) {
        final gate = server.gate = Completer<void>();
        watch.start();
        async.elapse(const Duration(seconds: 3));
        expect(server.asked, 1);
        watch.clearForNewEpisode();
        gate.complete();
        async.flushMicrotasks();
        expect((told, watch.status), (0, null));
        watch.dispose();
      });
    });
  });

  group('the history', () {
    final film = MultimediaItem(
      title: 'Film',
      url: 'https://site.test/film',
      posterUrl: '',
      provider: 'Remote',
    );
    late RecordingWatchHistory stored;
    late PlaybackHistory history;
    setUp(() {
      stored = RecordingWatchHistory(const []);
      final container = ProviderContainer(
        overrides: [
          watchHistoryProvider.overrideWith(() => stored),
          episodeWatchRepositoryProvider.overrideWithValue(QuietEpisodeWatch()),
          watchTrackerProvider.overrideWithValue(FakeWatchTracker()),
        ],
      );
      addTearDown(container.dispose);
      history = PlaybackHistory(
        read: container.read,
        item: film,
        moreEpisodes: false,
      )..beginSession(episode: null, videoUrl: film.url);
    });

    ProgressSample at(int seconds) => ProgressSample(
      position: Duration(seconds: seconds),
      duration: const Duration(minutes: 90),
      token: history.token,
    );

    test('writes the place it reached once more at the end, and nothing after '
        'that', () {
      expect(history.recordRunning(at(60), counts: true), isTrue);
      final before = stored.writes.length;
      history.end();
      expect(stored.writes, hasLength(before + 1));
      expect(stored.writes.last.position, 60000);
      history
        ..recordRunning(at(1200), counts: true)
        ..end();
      expect(stored.writes, hasLength(before + 1));
    });

    test('writes the last place when an episode is left, and keeps storing '
        'where the player stays after all', () {
      history.recordRunning(at(1200), counts: true);
      final before = stored.writes.length;
      // Too near to the last write to be one by itself.
      history.recordRunning(at(1260), counts: true);
      expect(stored.writes, hasLength(before));
      history.finish();
      expect(stored.writes.last.position, 1260000);
      history.recordRunning(at(3000), counts: true);
      expect(stored.writes.last.position, 3000000);
    });

    test('goes on from where a film plays, not from where a seek has left', () {
      history.recordRunning(at(60), counts: true);
      expect(history.resumePosition, const Duration(seconds: 60));
      history.recordRunning(at(61), counts: true);
      expect(history.resumePosition, const Duration(seconds: 61));
      expect(history.recordRunning(at(900), counts: false), isFalse);
      expect(history.resumePosition, const Duration(seconds: 61));
      expect(history.sample?.position, const Duration(seconds: 61));
    });

    test('a short file picked in a torrent goes on from its own place, and the '
        "film's stays", () {
      history
        ..resumeFrom(
          const ResumePoint(
            position: Duration(minutes: 40),
            total: Duration(minutes: 90),
          ),
        )
        ..recordRunning(at(2460), counts: true)
        ..flush();
      expect(stored.writes.last.position, 2460000);
      final before = stored.writes.length;

      history
        ..filePicked('http://127.0.0.1/extra.mkv')
        ..opens('http://127.0.0.1/extra.mkv');
      expect(history.placeIn('http://127.0.0.1/extra.mkv'), Duration.zero);
      expect(
        history.recordRunning(
          ProgressSample(
            position: const Duration(seconds: 70),
            duration: const Duration(minutes: 3),
            token: history.token,
          ),
          counts: true,
        ),
        isFalse,
      );
      expect(
        history.placeIn('http://127.0.0.1/extra.mkv'),
        const Duration(seconds: 70),
      );
      expect(history.placeIn('https://b.test/film.mp4'), at(2460).position);
      history.end();
      expect(
        stored.writes.skip(before).map((write) => write.position).toSet(),
        {2460000},
      );
    });

    test('another file of the same torrent is another source', () {
      const torrent = 'magnet:?xt=urn:btih:08ad';
      expect(history.opens(torrent, file: 1), isTrue);
      expect(history.opens(torrent, file: 1), isFalse);
      expect(history.opens(torrent, file: 5), isTrue);
      expect(history.opens('https://a.test/film.mp4'), isTrue);
      expect(history.opens('https://a.test/film.mp4'), isFalse);
    });

    test(
      'a file picked in a torrent is no film of its own, however long it is: '
      'the title is where it was',
      () {
        const file = 'http://127.0.0.1/other.mkv';
        history.recordRunning(at(1200), counts: true);
        history.flush();
        final before = stored.writes.length;

        history
          ..filePicked(file)
          ..opens(file)
          ..sample = null
          // The engine doesn't know its length yet.
          ..goOnFrom(const Duration(minutes: 5), length: Duration.zero);
        expect(history.placeIn(file), const Duration(minutes: 5));
        expect(history.recordRunning(at(2460), counts: true), isFalse);
        expect(history.placeIn(file), at(2460).position);
        expect(history.resumePosition, at(1200).position);
        history
          ..headsFor(at(3000).position, length: at(3000).duration)
          ..end();
        expect(stored.writes, hasLength(before));
      },
    );
  });
}
