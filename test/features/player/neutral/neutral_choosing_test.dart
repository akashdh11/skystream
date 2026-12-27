/// Somebody chooses, and the player waits for them: a link before there is a
/// picture, a video of a torrent, and a file out of the panel.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/core/models/torrent_status.dart'
    show TorrentEntry, TorrentStatus;
import 'package:skystream/core/services/torrent_service.dart'
    show ChooseTorrentVideo;
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/data/proxy/proxy_providers.dart'
    show proxyGatewayProvider;
import 'package:skystream/features/player/domain/clear_key.dart'
    show DrmObstacle;
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/ready_torrents.dart';
import '../support/recording_gateways.dart';
import '../vlc_screen_harness.dart';

const _a = 'open:https://site.test/a.mp4';
const _b = 'open:https://site.test/b.mp4';

const _torrent = StreamResult(
  url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
  source: 'Torrent 1080p',
);
const _plain = StreamResult(url: 'https://site.test/b.mp4', source: 'Two');

String _file(int index) =>
    'open:http://127.0.0.1:9/stream?link=08ad&index=$index&play';

/// Two films in one torrent: nothing says which of them is meant.
const _twoFilms = [
  TorrentEntry(index: 1, path: 'Pack/Harbour Lights.mkv', sizeBytes: 900),
  TorrentEntry(index: 2, path: 'Pack/Northern Harbour.mkv', sizeBytes: 800),
];

/// A pack without the first episode by its name.
const _pack = [
  TorrentEntry(
    index: 1,
    path: 'Pack/Hollow Peak - Opening.mkv',
    sizeBytes: 900,
  ),
  TorrentEntry(index: 2, path: 'Pack/Hollow Peak S01E02.mkv', sizeBytes: 800),
];

/// A torrent server with [videos] in every torrent. It asks as the real one
/// does.
class _Server extends ReadyTorrents {
  _Server(this.videos);

  final List<TorrentEntry> videos;

  /// What there was to choose from, each time the player was asked.
  int asked = 0;

  /// Whether it has lost the torrent.
  bool gone = false;

  /// What each open has to wait for before its videos are known.
  final Map<String, Completer<void>> waits = {};

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async {
    asked++;
    await waits[magnetLink]?.future;
    final file = await choose!(videos);
    return file == null ? null : getStreamUrlForFileIndex(file);
  }

  @override
  Future<String?> getStreamUrlForFileIndex(int index) async =>
      gone ? null : _file(index).substring('open:'.length);

  @override
  Future<TorrentStatus?> getCurrentStatus() async => TorrentStatus(
    title: 'Pack',
    status: 'Torrent working',
    downloadSpeed: 0,
    uploadSpeed: 0,
    seeds: 1,
    peers: 1,
    totalSize: 0,
    bytesRead: 0,
    data: {
      'file_stats': [
        for (final TorrentEntry(:index, :path, :sizeBytes) in videos)
          {'id': index, 'path': path, 'length': sizeBytes},
      ],
    },
  );
}

/// Marks of what was watched, kept.
class _Marks extends QuietEpisodeWatch {
  final marked = <Episode>[];

  @override
  Future<void> setWatched(String mainUrl, Episode episode, bool watched) async {
    if (watched) marked.add(episode);
  }
}

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  /// A session that has started, on a TV.
  Future<FilmSession> begin(
    WidgetTester tester, {
    List<StreamResult>? links,
    _Server? server,
    bool series = false,
    List<SkipSegment> segments = const [],
    List<Override> overrides = const [],
  }) async {
    final film = links == null
        ? FilmSession(
            PlayerFormFactor.tv,
            episode: series ? firstEpisode : null,
            segments: segments,
            torrents: server,
            overrides: overrides,
          )
        : FilmSession(
            PlayerFormFactor.tv,
            episode: series ? firstEpisode : null,
            segments: segments,
            links: links,
            torrents: server,
            overrides: overrides,
          );
    film.make();
    film.session.start();
    await settle(tester);
    return film;
  }

  PlayerStartupModel startupOf(FilmSession film) =>
      film.session.viewState.value.startup;

  /// The engine gives the source up: it can't play its kind.
  Future<void> refuse(WidgetTester tester, FilmSession film) async {
    film.engine.fail(FailureKind.unsupported);
    await settle(tester);
  }

  group('while somebody chooses a link', () {
    testWidgets('none is opened by itself, and theirs is', (tester) async {
      // The links are still being checked.
      final checked = Completer<void>();
      await http.runWithClient(
        () async {
          final film = await begin(tester);
          expect(opens(film.engine), isEmpty);
          film.session.holdStartup();
          checked.complete();
          await tester.pump(const Duration(seconds: 30));
          expect(opens(film.engine), isEmpty);
          expect(startupOf(film).awaitingFirstOpen, isTrue);
          expect(film.session.viewState.value.stage, isNot(PlayerStage.failed));
          // Nothing opens: a TV may go to sleep over it.
          expect(film.system.log.last, 'keepScreenOn(false)');

          film.session.pickFromStartup(1);
          await settle(tester);
          expect(opens(film.engine), ['$_b@0']);
          await film.dispose(tester);
        },
        () => MockClient((_) async {
          await checked.future;
          return http.Response('', 206, headers: {'content-type': 'video/mp4'});
        }),
      );
    });

    testWidgets('what is opening goes on, and plays', (tester) async {
      final film = await begin(tester);
      expect(opens(film.engine), ['$_a@0']);
      film.session.holdStartup();
      await firstFrame(tester, film.engine);
      expect(film.session.pictureUp, isTrue);

      // The choice is over: the next one that fails is followed by another.
      await refuse(tester, film);
      expect(opens(film.engine).last, startsWith(_b));
      await film.dispose(tester);
    });

    testWidgets('one that fails is followed by none, and says why', (
      tester,
    ) async {
      final film = await begin(tester);
      film.session.holdStartup();
      film.system.log.clear();
      await refuse(tester, film);
      await tester.pump(const Duration(minutes: 2));
      expect(opens(film.engine), hasLength(1));
      expect(film.engine.calls, contains('stop'));

      final view = film.session.viewState.value;
      expect(view.stage, isNot(PlayerStage.failed));
      expect(view.notice, isNull);
      expect(view.failReason, isNull);
      expect(view.startup.currentIndex, isNull);
      expect(view.startup.failedRows, {0});
      expect(view.startup.failures[0], isA<UnsupportedSourceFailure>());
      expect(film.session.panelData.value.currentSourceIndex, -1);
      // Nothing plays: a TV may go to sleep over it.
      expect(film.system.log, contains('keepScreenOn(false)'));

      // Play means nothing here, whichever key sends it.
      film.session.play();
      await settle(tester);
      expect(opens(film.engine), hasLength(1));

      film.session.pickFromStartup(1);
      await settle(tester);
      expect(opens(film.engine).last, '$_b@0');
      expect(startupOf(film).currentIndex, 1);
      expect(startupOf(film).failures.keys, [0]);
      await film.dispose(tester);
    });

    for (final (kind, status, reason) in const [
      (FailureKind.expired, 410, LinkGoneFailure('HTTP 410')),
      (FailureKind.network, 404, LinkGoneFailure('HTTP 404')),
      (FailureKind.network, 503, EngineErrorFailure.ofThePort('HTTP 503')),
      (FailureKind.network, null, EngineErrorFailure.ofThePort('network')),
      (FailureKind.decoder, 404, UndecodableFailure('HTTP 404')),
      // Nobody was there to ask for a key, whatever the server answered.
      (
        FailureKind.drm,
        403,
        DrmBlockedFailure(DrmObstacle.unknown, 'HTTP 403'),
      ),
    ]) {
      testWidgets('its row says why: ${kind.name}, answered with $status', (
        tester,
      ) async {
        final film = await begin(
          tester,
          overrides: [
            proxyGatewayProvider.overrideWithValue(RecordingGateway()),
          ],
        );
        film.session.holdStartup();
        // One that may pass is opened again some times first, and one that says
        // nothing once through the proxy.
        for (var i = 0; i < 8 && startupOf(film).failures.isEmpty; i++) {
          film.engine.fail(kind, httpStatus: status);
          await settle(tester);
          await tester.pump(const Duration(seconds: 10));
        }
        expect(startupOf(film).failures[0], reason);
        await film.dispose(tester);
      });
    }

    testWidgets('a link that is tried again is not called gone', (
      tester,
    ) async {
      final film = await begin(tester);
      await firstFrame(tester, film.engine);
      // The server answers, says the check, and it is opened again.
      film.engine.fail(FailureKind.network, httpStatus: 404);
      await settle(tester);
      await tester.pump(const Duration(seconds: 10));
      expect(opens(film.engine), hasLength(2));
      expect(opens(film.engine).last, startsWith(_a));
      expect(
        film.session.viewState.value.failReason?.failure,
        const EngineErrorFailure.ofThePort('HTTP 404'),
      );
      await film.dispose(tester);
    });

    testWidgets('the one that failed can be tried again', (tester) async {
      final film = await begin(tester);
      film.session.holdStartup();
      await refuse(tester, film);
      film.session.pickFromStartup(0);
      await settle(tester);
      expect(opens(film.engine), ['$_a@0', '$_a@0']);
      expect(startupOf(film).currentIndex, 0);
      expect(startupOf(film).failures, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('a picked one that fails is followed by the next again', (
      tester,
    ) async {
      final film = await begin(tester);
      film.session.holdStartup();
      await refuse(tester, film);
      film.session.pickFromStartup(0);
      await settle(tester);
      await refuse(tester, film);
      expect(opens(film.engine).last, startsWith(_b));
      await film.dispose(tester);
    });

    testWidgets('Retry asks for all of them anew, and waits for nobody', (
      tester,
    ) async {
      final film = await begin(tester);
      film.session.holdStartup();
      await refuse(tester, film);
      film.session.retry();
      await settle(tester);
      expect(opens(film.engine), ['$_a@0', '$_a@0']);
      expect(startupOf(film).failures, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('nobody chooses once nothing plays', (tester) async {
      final film = await begin(tester);
      await refuse(tester, film);
      await refuse(tester, film);
      final view = film.session.viewState.value;
      expect(view.stage, PlayerStage.failed);
      // In the order in which they came: the last one is the best to go on with.
      expect(view.startup.failures.keys, [0, 1]);
      film.session.holdStartup();
      film.session.retry();
      await settle(tester);
      expect(opens(film.engine), hasLength(3));
      await film.dispose(tester);
    });
  });

  group('a torrent with several videos', () {
    testWidgets('asks which, and is never late meanwhile', (tester) async {
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: _Server(_twoFilms),
      );
      expect(startupOf(film).files.map((file) => file.name), [
        'Harbour Lights.mkv',
        'Northern Harbour.mkv',
      ]);
      await tester.pump(const Duration(minutes: 20));
      expect(film.session.viewState.value.stage, isNot(PlayerStage.failed));
      expect(opens(film.engine), isEmpty);
      // Nobody may be there: the display can sleep until somebody answers.
      String display() =>
          film.system.log.lastWhere((call) => call.startsWith('keepScreenOn'));
      expect(display(), 'keepScreenOn(false)');

      film.session.question.answer(2);
      await settle(tester);
      expect(display(), 'keepScreenOn(true)');
      expect(opens(film.engine), ['${_file(2)}@default']);
      expect(startupOf(film).files, isEmpty);
      expect(film.session.panelData.value.currentFileIndex, 2);

      // From here on it can be late.
      await tester.pump(const Duration(minutes: 20));
      await settle(tester);
      expect(opens(film.engine).last, startsWith(_b));
      await film.dispose(tester);
    });

    testWidgets('opened again it plays the same one, without a question', (
      tester,
    ) async {
      final server = _Server(_twoFilms);
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: server,
      );
      film.session.question.answer(2);
      await settle(tester);
      await firstFrame(tester, film.engine);
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      film.session.pickSource(0, onTrial: false);
      await settle(tester);
      expect(server.asked, 2);
      expect(startupOf(film).files, isEmpty);
      expect(opens(film.engine).last, startsWith(_file(2)));
      await film.dispose(tester);
    });

    testWidgets(
      'that fails after the answer is followed by the next link, also '
      'where the remote had moved before',
      (tester) async {
        final film = await begin(
          tester,
          links: const [_torrent, _plain],
          server: _Server(_twoFilms),
        );
        film.session.holdStartup();
        film.session.question.answer(2);
        await settle(tester);
        expect(opens(film.engine), ['${_file(2)}@default']);
        await refuse(tester, film);
        expect(opens(film.engine).last, startsWith(_b));
        await film.dispose(tester);
      },
    );

    testWidgets('asks in front of what played before, and stops that', (
      tester,
    ) async {
      final film = FilmSession(
        PlayerFormFactor.desktop,
        links: const [_plain, _torrent],
        torrents: _Server(_twoFilms),
        capabilities: FakePlayerEngine.everything.copyWith(
          ownsWindow: true,
          controlsDrawnByEngine: true,
        ),
      )..make();
      // Which link comes first in the list is for the quality to say.
      int rowOf(StreamResult link) =>
          startupOf(film).sources
              .indexWhere((source) => source.url == link.url);
      film.session.start();
      await settle(tester);
      film.session.pickSource(rowOf(_plain), onTrial: false);
      await settle(tester);
      expect(opens(film.engine).lastOrNull, startsWith(_b));
      await firstFrame(tester, film.engine);
      final window = film.engine.window!..calls.clear();
      film.engine.calls.clear();

      film.session.pickSource(rowOf(_torrent), onTrial: false);
      await settle(tester);
      expect(startupOf(film).files, hasLength(2));
      expect(window.calls, contains('hide'));
      expect(film.engine.calls, contains('stop'));

      film.session.question.answer(1);
      await settle(tester);
      // The same film: it goes on where the other link was.
      expect(opens(film.engine), ['${_file(1)}@1500']);
      await film.dispose(tester);
    });

    testWidgets('a link that is picked instead takes the question away', (
      tester,
    ) async {
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: _Server(_twoFilms),
      );
      film.session.pickFromStartup(1);
      await settle(tester);
      expect(startupOf(film).files, isEmpty);
      expect(opens(film.engine), ['$_b@0']);
      film.session.question.answer(2);
      await settle(tester);
      expect(opens(film.engine), hasLength(1));
      // The one that was left didn't fail.
      expect(startupOf(film).failures, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('that was left before it was ready asks nothing any more', (
      tester,
    ) async {
      const second = StreamResult(
        url: 'magnet:?xt=urn:btih:18ada5a7a6183aae1e09d831df6748d566095a10',
        source: 'Torrent 720p',
      );
      final late = Completer<void>();
      final server = _Server(_twoFilms)..waits[_torrent.url] = late;
      final film = await begin(
        tester,
        links: const [_torrent, second],
        server: server,
      );
      expect(startupOf(film).files, isEmpty);
      film.session.pickFromStartup(1);
      await settle(tester);
      expect(startupOf(film).files, hasLength(2));
      late.complete();
      await settle(tester);
      expect(startupOf(film).files, hasLength(2), reason: 'still the second');
      film.session.question.answer(1);
      await settle(tester);
      expect(opens(film.engine), ['${_file(1)}@default']);
      expect(startupOf(film).currentIndex, 1);
      await film.dispose(tester);
    });

    testWidgets('who leaves over the question leaves it all', (tester) async {
      final film = await begin(
        tester,
        links: const [_torrent],
        server: _Server(_twoFilms),
      );
      expect(startupOf(film).files, hasLength(2));
      await film.dispose(tester);
      expect(opens(film.engine), isEmpty);
    });

    testWidgets('an answer that is another episode plays as that one', (
      tester,
    ) async {
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: _Server(_pack),
        series: true,
      );
      expect(film.session.currentEpisode, firstEpisode);
      film.session.question.answer(2);
      await settle(tester);
      expect(film.session.currentEpisode, secondEpisode);
      expect(opens(film.engine), ['${_file(2)}@default']);
      expect(film.session.viewState.value.episode, secondEpisode);
      // The other link was the first episode's.
      expect(startupOf(film).sources, [_torrent]);
      expect(film.session.panelData.value.currentFileIndex, 2);

      // It says nothing of the first one: whoever goes back to that is asked.
      final question = film.session.question;
      unawaited(
        question.ask(
          [for (final file in _pack) TorrentFile.of(file)],
          link: _torrent.url,
          episode: firstEpisode,
        ),
      );
      expect(question.value, hasLength(2));
      await film.dispose(tester);
    });

    testWidgets('one that is no episode plays as the one that was asked for', (
      tester,
    ) async {
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: _Server(_pack),
        series: true,
      );
      film.session.question.answer(1);
      await settle(tester);
      expect(film.session.currentEpisode, firstEpisode);
      expect(opens(film.engine), ['${_file(1)}@default']);
      expect(startupOf(film).sources, hasLength(2));
      await film.dispose(tester);
    });
  });

  group('a file out of the panel', () {
    const first = TorrentEntry(
      index: 1,
      path: 'Pack/Hollow Peak S01E01 1080p.mkv',
      sizeBytes: 900,
    );
    const small = TorrentFile(index: 5, name: 'Hollow Peak S01E01 480p.mkv');
    const second = TorrentFile(index: 2, name: 'Hollow Peak S01E02.mkv');
    const extra = TorrentFile(index: 3, name: 'Making of.mkv');

    /// The first episode plays out of the torrent, from the file [own], ten
    /// minutes in. Or the film, if it isn't a [series].
    Future<(FilmSession, _Server, RecordingWatchHistory)> tenMinutesIn(
      WidgetTester tester, {
      TorrentEntry own = first,
      bool series = true,
      List<SkipSegment> segments = const [],
      List<Override> overrides = const [],
    }) async {
      final server = _Server([own]);
      final calls = <String>[];
      final history = RecordingWatchHistory(calls);
      final film = await begin(
        tester,
        links: const [_torrent, _plain],
        server: server,
        series: series,
        segments: segments,
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          ...overrides,
        ],
      );
      await firstFrame(tester, film.engine);
      for (final seconds in [598, 599, 600]) {
        await report(tester, film.engine, position: Duration(seconds: seconds));
      }
      expect(film.session.panelData.value.currentFileIndex, 1);
      return (film, server, history);
    }

    /// What plays goes on to [seconds] of something [length] long.
    Future<void> plays(
      WidgetTester tester,
      FilmSession film,
      List<int> seconds, {
      required Duration length,
    }) async {
      for (final at in seconds) {
        await report(
          tester,
          film.engine,
          position: Duration(seconds: at),
          duration: length,
        );
      }
      await settle(tester);
    }

    testWidgets('of the same episode goes on where the viewer is', (
      tester,
    ) async {
      final (film, _, _) = await tenMinutesIn(tester);
      await film.session.pickTorrentFile(small);
      await settle(tester);
      expect(opens(film.engine).last, '${_file(5)}@600000');
      expect(film.session.currentEpisode, firstEpisode);
      expect(film.session.panelData.value.currentFileIndex, 5);
      await film.dispose(tester);
    });

    for (final (name, length, counts) in [
      ('3 seconds longer', filmLength + const Duration(seconds: 3), true),
      ('of 15 minutes', const Duration(minutes: 15), false),
    ]) {
      testWidgets(
        'of the same episode, $name, is '
        '${counts ? 'watched at its own end' : 'no episode that was watched'}',
        (tester) async {
          final marks = _Marks();
          final trackers = RecordingTrackers();
          final (film, _, _) = await tenMinutesIn(
            tester,
            overrides: [
              episodeWatchRepositoryProvider.overrideWithValue(marks),
              watchTrackerProvider.overrideWithValue(trackers),
            ],
          );
          await film.session.pickTorrentFile(small);
          await settle(tester);
          await firstFrame(tester, film.engine);
          await plays(tester, film, [
            for (var at = 602; at < length.inSeconds; at += 30) at,
            length.inSeconds - 1,
          ], length: length);
          await film.dispose(tester);
          expect(marks.marked, counts ? [firstEpisode] : isEmpty);
          expect(
            trackers.calls.where((call) => call == 'watched'),
            hasLength(counts ? 1 : 0),
          );
          final stops = [
            for (final call in trackers.calls)
              if (call.startsWith('stop:')) int.parse(call.substring(5)),
          ];
          expect(stops, counts ? everyElement(99) : everyElement(lessThan(80)));
        },
      );
    }

    testWidgets('of another episode plays as that one, and ends this one', (
      tester,
    ) async {
      final (film, server, history) = await tenMinutesIn(tester);
      await film.session.pickTorrentFile(second);
      await settle(tester);
      expect(film.session.currentEpisode, secondEpisode);
      expect(opens(film.engine).last, '${_file(2)}@default');
      expect(startupOf(film).sources, [_torrent]);
      // Where the first one was left is written down, before the next one's row.
      expect(history.writes.map((write) => write.position), contains(600000));
      // It was picked once: a torrent with two of that episode doesn't ask.
      expect(server.asked, 2);
      expect(startupOf(film).files, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('of no episode starts at its beginning, beside the title', (
      tester,
    ) async {
      final (film, _, _) = await tenMinutesIn(tester);
      await film.session.pickTorrentFile(extra);
      await settle(tester);
      expect(opens(film.engine).last, '${_file(3)}@default');
      expect(film.session.viewState.value.torrentFileLabel, 'Making of.mkv');
      expect(film.session.panelData.value.currentFileIndex, 3);
      await film.dispose(tester);
    });

    testWidgets('of no episode counts for none, however long it is', (
      tester,
    ) async {
      final marks = _Marks();
      final trackers = RecordingTrackers();
      final (film, _, history) = await tenMinutesIn(
        tester,
        segments: [
          SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
        ],
        overrides: [
          episodeWatchRepositoryProvider.overrideWithValue(marks),
          watchTrackerProvider.overrideWithValue(trackers),
        ],
      );
      List<SkipSegment> skips() => film.session.viewState.value.skipSegments;
      expect(skips(), hasLength(1));
      await film.session.pickTorrentFile(extra);
      await settle(tester);
      await firstFrame(tester, film.engine);
      expect(skips(), isEmpty, reason: 'they are the episode’s');
      expect(
        trackers.calls.last,
        startsWith('pause'),
        reason: 'the episode waits meanwhile',
      );
      history.writes.clear();
      trackers.calls.clear();

      const length = Duration(minutes: 45);
      await plays(tester, film, [
        for (var at = 60; at < 2700; at += 60) at,
        2698,
        2699,
      ], length: length);
      film.engine.end();
      await settle(tester);
      // The episode isn't finished by it, so nothing goes on to the next one.
      expect(film.session.ended, EndedKind.finished);
      expect(film.session.currentEpisode, firstEpisode);
      expect(marks.marked, isEmpty);
      expect(
        trackers.calls.where((call) => !call.startsWith('pause')),
        isEmpty,
      );
      expect(
        history.writes.map((write) => write.position),
        everyElement(600000),
      );
      await film.dispose(tester);
      expect(
        history.writes.map((write) => write.position),
        everyElement(600000),
      );
    });

    for (final (name, own) in [
      ('named after it', first),
      (
        'with a name that says no episode',
        const TorrentEntry(index: 1, path: 'Pack/Pilot.mkv', sizeBytes: 900),
      ),
    ]) {
      testWidgets('that the episode began with, $name, goes on where that was '
          'left', (tester) async {
        final (film, _, _) = await tenMinutesIn(tester, own: own);
        await film.session.pickTorrentFile(extra);
        await settle(tester);
        await firstFrame(tester, film.engine);
        await plays(tester, film, [
          68,
          69,
          70,
        ], length: const Duration(minutes: 45));

        await film.session.pickTorrentFile(TorrentFile.of(own));
        await settle(tester);
        expect(opens(film.engine).last, '${_file(1)}@600000');
        expect(film.session.viewState.value.torrentFileLabel, isNull);
        await film.dispose(tester);
      });
    }

    testWidgets('that is the film in another size goes on where the viewer is, '
        'and another film doesn’t', (tester) async {
      final (film, _, _) = await tenMinutesIn(
        tester,
        own: const TorrentEntry(
          index: 1,
          path: 'Harbour.Lights.2024.1080p.WEB-DL.mkv',
          sizeBytes: 900,
        ),
        series: false,
      );
      await tester.pump(film.session.torrent.every);
      await settle(tester);
      await film.session.pickTorrentFile(
        const TorrentFile(index: 4, name: 'Harbour Lights (2024) 720p.mkv'),
      );
      await settle(tester);
      expect(opens(film.engine).last, '${_file(4)}@600000');

      await film.session.pickTorrentFile(
        const TorrentFile(index: 6, name: 'Northern.Harbour.2021.1080p.mkv'),
      );
      await settle(tester);
      expect(opens(film.engine).last, '${_file(6)}@default');
      await film.dispose(tester);
    });

    testWidgets(
      'that is the film in another size does so too while the torrent '
      'is opened again',
      (tester) async {
        final (film, server, _) = await tenMinutesIn(
          tester,
          own: const TorrentEntry(
            index: 1,
            path: 'Harbour.Lights.2024.1080p.WEB-DL.mkv',
            sizeBytes: 900,
          ),
          series: false,
        );
        await tester.pump(film.session.torrent.every);
        await settle(tester);
        film.session.pickSource(1, onTrial: false);
        await settle(tester);
        final again = server.waits[_torrent.url] = Completer<void>();
        film.session.pickSource(0, onTrial: false);
        await settle(tester);
        // It ends with the open, which waits for the server.
        final picked = film.session.pickTorrentFile(
          const TorrentFile(index: 4, name: 'Harbour Lights (2024) 720p.mkv'),
        );
        await settle(tester);
        again.complete();
        await settle(tester);
        await picked;
        expect(opens(film.engine).last, '${_file(4)}@600000');
        await film.dispose(tester);
      },
    );

    testWidgets('that plays already is left alone', (tester) async {
      final (film, _, _) = await tenMinutesIn(tester);
      final before = opens(film.engine).length;
      await film.session.pickTorrentFile(TorrentFile.of(first));
      await settle(tester);
      expect(opens(film.engine), hasLength(before));
      await film.dispose(tester);
    });

    for (final (name, file, at) in [
      ('of the same episode', small, '600000'),
      ('of no episode', extra, 'default'),
    ]) {
      testWidgets('$name opens in the torrent’s row while another link plays', (
        tester,
      ) async {
        final (film, _, _) = await tenMinutesIn(tester);
        film.session.pickSource(1, onTrial: false);
        await settle(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(minutes: 10),
        );
        expect(opens(film.engine).last, '$_b@600000');
        expect(film.session.panelData.value.currentFileIndex, isNull);

        await film.session.pickTorrentFile(file);
        await settle(tester);
        expect(opens(film.engine).last, '${_file(file.index)}@$at');
        expect(film.session.panelData.value.currentSourceIndex, 0);
        // The other link is still itself.
        expect(startupOf(film).sources[1], _plain);
        await film.dispose(tester);
      });
    }

    testWidgets('that the server can’t give yet changes nothing', (
      tester,
    ) async {
      final (film, server, _) = await tenMinutesIn(tester);
      server.gone = true;
      final before = opens(film.engine).length;
      await film.session.pickTorrentFile(extra);
      await settle(tester);
      expect(opens(film.engine), hasLength(before));
      expect(film.asked, contains('TorrentFileNotReadyNotice'));
      expect(film.session.pictureUp, isTrue);
      expect(film.session.panelData.value.currentFileIndex, 1);
      await film.dispose(tester);
    });
  });
}
