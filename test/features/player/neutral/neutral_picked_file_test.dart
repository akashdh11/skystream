/// A file that the viewer picks out of a torrent, and what is left of it when
/// another source plays.
library;

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart'
    show EndedKind;
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/ready_torrents.dart';
import '../vlc_screen_harness.dart';

const _torrent = StreamResult(
  url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
  source: 'Torrent 1080p',
  providerName: 'T',
);
const _plain = StreamResult(url: 'https://b.test/film.mp4', source: 'B');
const _withCookie = StreamResult(
  url: 'https://b.test/film.mp4',
  source: 'B',
  headers: {'Cookie': 'sid=1'},
);
final _withKey = StreamResult(
  url: 'https://b.test/film.mpd',
  source: 'B',
  drmKid: '1' * 32,
  drmKey: '2' * 32,
);

const _extra = TorrentFile(index: 1, name: 'Extra.mkv');

const _openExtra = 'open:http://127.0.0.1:9/pack/1';
const _openPlain = 'open:https://b.test/film.mp4';

void main() {
  late FakePlayerEngine engine;
  late RecordingWatchHistory stored;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    stored = RecordingWatchHistory(engine.calls);
  });
  tearDown(removeEngineMocks);

  Future<void> plays(
    WidgetTester tester,
    List<int> seconds, {
    required Duration length,
  }) async {
    for (final at in seconds) {
      await report(
        tester,
        engine,
        position: Duration(seconds: at),
        duration: length,
      );
    }
  }

  /// The torrent plays, and then its short extra, up to 1:10. The film was at
  /// 40:00 before that.
  Future<PlayerSession> playExtra(
    WidgetTester tester, {
    List<StreamResult> others = const [_plain],
    Future<CheckResult> Function(StreamResult) check = answeringCheck,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: [_torrent, ...others],
      overrides: [
        torrentServiceProvider.overrideWithValue(ReadyTorrents()),
        watchHistoryProvider.overrideWith(() => stored),
        sourceCheckProvider.overrideWithValue(check),
      ],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    await plays(tester, [2398, 2399, 2400], length: filmLength);
    final session = playerHooks(tester).debugSession;
    await session.pickTorrentFile(_extra);
    await settle(tester);
    expect(opens(engine).last, '$_openExtra@default');
    expect(engine.lastSource, isA<TorrentSource>());
    await plays(tester, [1, 68, 69, 70], length: const Duration(minutes: 3));
    expect(session.viewState.value.torrentFileLabel, 'Extra.mkv');
    return session;
  }

  /// The viewer picks row [index] over what plays, and its server answers the
  /// check that runs beside the open: a source that can't be reached is given
  /// up for the one it interrupted.
  Future<void> pick(
    WidgetTester tester,
    PlayerSession session,
    int index,
  ) async {
    http.runWithClient(
      () => session.pickSource(index, onTrial: true),
      () => MockClient(
        (request) async => http.Response(
          '',
          206,
          headers: const {'content-range': 'bytes 0-1023/4096'},
          request: request,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  group('after a file of the torrent, a source the viewer picks', () {
    testWidgets(
      'goes out with its own cookie and its own key',
      variant: texturePlatform,
      (tester) async {
        final session = await playExtra(
          tester,
          others: [_withCookie, _withKey],
        );
        await pick(tester, session, 1);
        final cookie = engine.lastSource! as RemoteSource;
        expect(cookie.headers['Cookie'], 'sid=1');
        await pick(tester, session, 2);
        final locked = engine.lastSource! as RemoteSource;
        expect(locked.clearKeys, hasLength(1));
        await leave(tester);
      },
    );

    testWidgets(
      "goes on where the film was, under the film's name",
      variant: texturePlatform,
      (tester) async {
        final session = await playExtra(tester);
        await pick(tester, session, 1);
        expect(opens(engine).last, '$_openPlain@2400000');
        expect(session.viewState.value.torrentFileLabel, isNull);
        expect(session.attemptIsTorrent, isFalse);
        await leave(tester);
        // Nothing of the extra was stored as the film's place.
        expect({
          for (final write in stored.writes) write.position ~/ 1000,
        }, everyElement(anyOf(lessThan(2), inInclusiveRange(2398, 2400))));
        expect(stored.writes.last.position, 2400000);
      },
    );
  });

  testWidgets(
    'a source that fails on trial gives back the file, where it was',
    variant: texturePlatform,
    (tester) async {
      final session = await playExtra(tester);
      await pick(tester, session, 1);
      expect(opens(engine).last, '$_openPlain@2400000');
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, '$_openExtra@70000');
      expect(engine.lastSource, isA<TorrentSource>());
      expect(session.viewState.value.torrentFileLabel, 'Extra.mkv');
      await leave(tester);
    },
  );

  testWidgets(
    'a file that fails hands over to the next source, with its cookie and '
    'where the film was',
    variant: texturePlatform,
    (tester) async {
      await playExtra(tester, others: const [_withCookie], check: goneCheck);
      for (
        var i = 0;
        i < 3 && !opens(engine).last.startsWith(_openPlain);
        i++
      ) {
        engine.fail(FailureKind.source);
        await settle(tester);
      }
      expect(opens(engine).last, '$_openPlain@2400000');
      final source = engine.lastSource! as RemoteSource;
      expect(source.headers['Cookie'], 'sid=1');
      await leave(tester);
    },
  );

  testWidgets(
    'a file goes on where it was, also in a torrent whose film broke off at its '
    'own place',
    variant: texturePlatform,
    (tester) async {
      stored.writes.add((
        position: const Duration(minutes: 40).inMilliseconds,
        duration: filmLength.inMilliseconds,
        engineCalls: 0,
      ));
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: const [_torrent],
        overrides: [
          torrentServiceProvider.overrideWithValue(ReadyTorrents()),
          watchHistoryProvider.overrideWith(() => stored),
          historyRepositoryProvider.overrideWithValue(WrittenHistory(stored)),
          sourceCheckProvider.overrideWithValue(answeringCheck),
        ],
      );
      await settle(tester);
      expect(opens(engine).last, endsWith('/pack/0@2400000'));
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, endsWith('/pack/0@default'));

      await playerHooks(tester).debugSession.pickTorrentFile(_extra);
      await settle(tester);
      expect(opens(engine).last, '$_openExtra@default');
      await plays(tester, [2999, 3000], length: filmLength);
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(opens(engine).last, '$_openExtra@3000000');
      await leave(tester);
    },
  );

  testWidgets(
    'a short file that has ended shows the card, and no other source',
    variant: texturePlatform,
    (tester) async {
      await playExtra(tester);
      final opened = opens(engine).length;
      await plays(tester, [179], length: const Duration(minutes: 3));
      engine.end();
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(opened));
      await leave(tester);
    },
  );

  testWidgets(
    'a file that starts over is that file again, and as short as before',
    variant: texturePlatform,
    (tester) async {
      final session = await playExtra(tester);
      const length = Duration(minutes: 3);
      for (var time = 0; time < 2; time++) {
        await plays(tester, [179], length: length);
        engine.end();
        await settle(tester);
        expect(session.ended, EndedKind.finished);
        final opened = opens(engine).length;

        session.startOver();
        await settle(tester);
        expect(session.ended, isNull);
        expect(opens(engine), hasLength(opened + 1));
        expect(opens(engine).last, '$_openExtra@default');
        expect(session.viewState.value.torrentFileLabel, 'Extra.mkv');
        await plays(tester, [1, 2, 3], length: length);
      }
      expect(stored.removed, isEmpty, reason: 'the film goes on');
      await leave(tester);
    },
  );

  testWidgets(
    'a long file that starts over is that file again',
    variant: texturePlatform,
    (tester) async {
      final session = await playExtra(tester);
      // Its length was still an estimate: it is another cut of the film.
      await plays(tester, [5300, 5399], length: filmLength);
      engine.end();
      await settle(tester);
      expect(session.ended, EndedKind.finished);
      session.startOver();
      await settle(tester);
      expect(opens(engine).last, '$_openExtra@default');
      expect(session.viewState.value.torrentFileLabel, 'Extra.mkv');
      await leave(tester);
    },
  );
}
