/// Where another device left the film. Told before a source opens, the film
/// starts there. Told later it has started without, and the place is offered.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show FailureKind, PlaybackState;
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/domain/torrent_files.dart'
    show TorrentFile;

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/ready_torrents.dart';
import '../vlc_screen_harness.dart';

const _a = 'https://site.test/a.mp4';
const _b = 'https://site.test/b.mp4';
const _two = [
  StreamResult(url: _a, source: 'One'),
  StreamResult(url: _b, source: 'Two'),
];

/// When the other device stopped.
final _then = DateTime(2026, 5);
final _before = DateTime(2026, 4);
final _since = DateTime(2026, 6);

/// 40 % of the film.
const _there = Duration(minutes: 36);
final _thereMs = '${_there.inMilliseconds}';

typedef _Left = ({Duration at, DateTime when});

/// What this device has stored: where the film was [left] before, and since then
/// what this play writes, which is newer than anything that was told.
class _Store extends NoHistory {
  _Store(this.history, this.left);

  final RecordingWatchHistory history;
  final _Left? left;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) {
    if (history.writes.lastOrNull case final write?) {
      return (
        positionMs: write.position,
        durationMs: write.duration,
        updatedAtMs: _since.millisecondsSinceEpoch,
      );
    }
    final left = this.left;
    if (left == null) return null;
    return (
      positionMs: left.at.inMilliseconds,
      durationMs: filmLength.inMilliseconds,
      updatedAtMs: left.when.millisecondsSinceEpoch,
    );
  }
}

/// Can be read once, and never again.
class _BrokenStore extends _Store {
  _BrokenStore(super.history, super.left);

  bool _isRead = false;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) {
    if (_isRead) throw StateError('no store');
    _isRead = true;
    return super.placeOf(item, episode);
  }
}

/// Needs a while for a torrent.
class _SlowTorrents extends ReadyTorrents {
  final ready = Completer<void>();

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) => ready.future.then((_) => super.getStreamUrl(magnetLink));
}

void main() {
  late RecordingWatchHistory history;
  late RecordingTrackers trackers;

  /// What the trackers say, once they do. Made in the test, whose clock it goes
  /// by, and not before it.
  Completer<List<SyncProgressItem>>? answer;
  Completer<List<SyncProgressItem>> told() => answer ??= Completer();

  setUp(() {
    installEngineMocks();
    history = RecordingWatchHistory([]);
    answer = null;
    trackers = RecordingTrackers()..places = () => told().future;
  });
  tearDown(removeEngineMocks);

  /// The other device has seen [percent] of the film, or of episode [episode].
  void tell(double percent, {int? episode}) => told().complete([
    SyncProgressItem(
      title: episode == null ? 'Harbour Lights' : series.title,
      progressPercentage: percent,
      pausedAt: _then,
      type: episode == null
          ? MultimediaContentType.movie
          : MultimediaContentType.series,
      season: episode == null ? null : 1,
      episode: episode,
    ),
  ]);

  FilmSession make({
    _Left? left,
    Episode? episode,
    List<StreamResult>? links,
    TorrentService? torrents,
    _Store? store,
  }) => FilmSession(
    PlayerFormFactor.phone,
    episode: episode,
    links: links ?? const [StreamResult(url: _a, source: 'One')],
    torrents: torrents,
    overrides: [
      watchHistoryProvider.overrideWith(() => history),
      historyRepositoryProvider.overrideWithValue(
        store ?? _Store(history, left),
      ),
      watchTrackerProvider.overrideWithValue(trackers),
    ],
  )..make();

  Future<FilmSession> begin(
    WidgetTester tester, {
    _Left? left,
    Episode? episode,
    List<StreamResult>? links,
    TorrentService? torrents,
    _Store? store,
  }) async {
    final film = make(
      left: left,
      episode: episode,
      links: links,
      torrents: torrents,
      store: store,
    );
    film.session.start();
    await settle(tester);
    return film;
  }

  PlayerViewState view(FilmSession film) => film.session.viewState.value;
  Duration? offered(FilmSession film) => view(film).otherPlace?.position;

  /// The film plays on for a moment, and with it all that is due comes.
  Future<void> moment(WidgetTester tester) =>
      playFor(tester, const Duration(milliseconds: 1500));

  /// Servers that send the whole file for its first bytes where it is one of
  /// [whole], and for any other part as well unless [parts]. [asks] counts what
  /// is asked for beside the first bytes. A link that is [gone] is a 404.
  MockClient servers({
    required Set<String> whole,
    required bool parts,
    String? gone,
    List<String>? asks,
  }) => MockClient((request) async {
    if ('${request.url}' == gone) return http.Response('', 404);
    final range = request.headers['Range'] ?? '';
    final first = range.startsWith('bytes=0-');
    if (!first) asks?.add(range);
    final isPart = !whole.contains('${request.url}') || (!first && parts);
    return http.Response.bytes(
      List.filled(64, 0),
      isPart ? 206 : 200,
      headers: {
        'content-type': 'video/mp4',
        if (isPart) 'content-range': 'bytes 0-63/1000000000',
      },
    );
  });

  group('told before a source opens', () {
    testWidgets('the film starts there, and nothing is offered', (
      tester,
    ) async {
      tell(40);
      final film = await begin(
        tester,
        left: (at: const Duration(minutes: 10), when: _before),
      );
      expect(opens(film.engine), ['open:$_a@$_thereMs']);
      await report(tester, film.engine, position: _there);
      await moment(tester);
      expect(offered(film), isNull);
      expect(view(film).resumeHint?.position, _there);
      expect(film.seeks, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('also while a torrent is still got ready', (tester) async {
      final torrents = _SlowTorrents();
      final film = await begin(
        tester,
        left: (at: const Duration(minutes: 10), when: _before),
        links: const [StreamResult(url: 'magnet:?xt=urn:btih:a', source: 'T')],
        torrents: torrents,
      );
      tell(40);
      await tester.pump(const Duration(seconds: 20));
      expect(opens(film.engine), isEmpty);
      torrents.ready.complete();
      await settle(tester);
      expect(opens(film.engine).single, endsWith('@$_thereMs'));
      await report(tester, film.engine, position: _there);
      await moment(tester);
      expect(offered(film), isNull);
      await film.dispose(tester);
    });

    testWidgets('a place here is not lost where the question fails', (
      tester,
    ) async {
      const here = Duration(minutes: 10);
      tell(40);
      final film = await begin(
        tester,
        store: _BrokenStore(history, (at: here, when: _before)),
      );
      expect(opens(film.engine), ['open:$_a@${here.inMilliseconds}']);
      await film.dispose(tester);
    });
  });

  group('told once a source has opened, and before its first picture', () {
    const here = Duration(minutes: 10);
    final _Left left = (at: here, when: _before);

    void fail(FilmSession film) => film.engine.fail(FailureKind.source);
    void pick(FilmSession film) => film.session.pickSource(1, onTrial: false);

    for (final (what, goesOn) in [
      ('the source after one that fails starts there', fail),
      ('so does one that the viewer picks', pick),
    ]) {
      testWidgets(what, (tester) async {
        final film = await begin(tester, left: left, links: _two);
        expect(opens(film.engine), ['open:$_a@${here.inMilliseconds}']);
        tell(40);
        await tester.pump(const Duration(seconds: 5));
        goesOn(film);
        await settle(tester);
        expect(opens(film.engine).skip(1), ['open:$_b@$_thereMs']);
        await report(tester, film.engine, position: _there);
        await moment(tester);
        expect(offered(film), isNull);
        expect(view(film).resumeHint?.position, _there);
        expect(film.seeks, isEmpty);
        await film.dispose(tester);
      });
    }

    testWidgets('also where only the source knows how long the film is', (
      tester,
    ) async {
      final film = await begin(tester, links: _two);
      tell(40);
      await tester.pump(const Duration(seconds: 5));
      fail(film);
      await settle(tester);
      expect(opens(film.engine), hasLength(2));
      await report(tester, film.engine, position: Duration.zero);
      expect(film.seeks, [_thereMs]);
      await report(tester, film.engine, position: _there);
      await moment(tester);
      expect(offered(film), isNull);
      expect(film.seeks, hasLength(1));
      await film.dispose(tester);
    });

    testWidgets('a source that can go there comes first', (tester) async {
      const gone = 'https://site.test/gone.mp4';
      const third = 'https://site.test/c.mp4';
      await http.runWithClient(() async {
        final film = await begin(
          tester,
          // The others are only checked once the first of them is dead.
          links: [
            const StreamResult(url: gone, source: 'None'),
            ..._two,
            const StreamResult(url: third, source: 'Three'),
          ],
        );
        expect(opens(film.engine), ['open:$_a@0']);
        tell(40);
        await tester.pump(const Duration(seconds: 5));
        fail(film);
        await settle(tester);
        expect(opens(film.engine).skip(1), ['open:$third@0']);
        await film.dispose(tester);
      }, () => servers(whole: {_b}, parts: false, gone: gone));
    });

    testWidgets('but not over a seek of the viewer’s', (tester) async {
      const theirs = Duration(minutes: 50);
      final film = await begin(tester, left: left, links: _two);
      unawaited(film.session.playback.seekTo(theirs));
      await report(
        tester,
        film.engine,
        state: PlaybackState.buffering,
        position: theirs,
      );
      tell(40);
      await tester.pump(const Duration(seconds: 5));
      fail(film);
      await settle(tester);
      expect(opens(film.engine).last, 'open:$_b@${theirs.inMilliseconds}');
      await report(tester, film.engine, position: theirs);
      await moment(tester);
      expect(offered(film), isNull);
      await film.dispose(tester);
    });

    testWidgets('and after the first picture it is only offered', (
      tester,
    ) async {
      final film = await begin(tester, left: left, links: _two);
      await report(tester, film.engine, position: here);
      tell(40);
      fail(film);
      await settle(tester);
      expect(opens(film.engine).skip(1), ['open:$_b@${here.inMilliseconds}']);
      await report(tester, film.engine, position: here);
      expect(offered(film), _there);
      await film.dispose(tester);
    });

    testWidgets('a source that begins anew stays at its start, as it broke off '
        'at the place here', (tester) async {
      final film = await begin(tester, left: left);
      tell(40);
      await tester.pump(const Duration(seconds: 5));
      fail(film);
      await settle(tester);
      expect(opens(film.engine).skip(1), ['open:$_a@0']);
      await report(tester, film.engine, position: Duration.zero);
      expect(offered(film), _there);
      await film.dispose(tester);
    });
  });

  group('told once the film has opened', () {
    testWidgets(
      'it has started without a wait, the place is offered, and a press goes '
      'there once',
      (tester) async {
        final film = make();
        final asked = tester.binding.clock.now();
        film.session.start();
        for (var i = 0; i < 100 && opens(film.engine).isEmpty; i++) {
          await tester.pump();
        }
        expect(opens(film.engine), ['open:$_a@0']);
        expect(tester.binding.clock.now().difference(asked), Duration.zero);

        await firstFrame(tester, film.engine);
        await tester.pump(const Duration(seconds: 5));
        expect(offered(film), isNull);
        tell(40);
        await moment(tester);
        expect(offered(film), _there);
        expect(film.seeks, isEmpty, reason: 'nothing moves by itself');
        expect(history.writes, isEmpty);

        film.session
          ..goOnFromOtherPlace()
          ..goOnFromOtherPlace();
        await tester.pump();
        expect(film.seeks, [_thereMs]);
        expect(offered(film), isNull);

        // From here it is this device's place.
        await report(tester, film.engine, position: _there);
        await moment(tester);
        expect(history.writes.last.position, _there.inMilliseconds);
        await report(tester, film.engine, position: _there, paused: true);
        expect(trackers.calls.last, 'pause:40');
        expect(offered(film), isNull);
        expect(opens(film.engine), hasLength(1));
        await film.dispose(tester);
      },
    );

    testWidgets('it comes in the place of "Start over", which stays away', (
      tester,
    ) async {
      const here = Duration(minutes: 10);
      final film = await begin(tester, left: (at: here, when: _before));
      expect(opens(film.engine), ['open:$_a@${here.inMilliseconds}']);
      await report(tester, film.engine, position: here);
      expect(view(film).resumeHint?.position, here);

      tell(40);
      await moment(tester);
      expect(offered(film), _there);
      expect(view(film).resumeHint, isNull);

      film.session.dismissResumeHint();
      await moment(tester);
      expect(offered(film), isNull);
      expect(view(film).resumeHint, isNull);
      expect(film.seeks, isEmpty);
      await film.dispose(tester);
    });

    testWidgets('a place that this play has stored meanwhile is no newer one', (
      tester,
    ) async {
      final film = await begin(tester);
      const minute = Duration(minutes: 1);
      await firstFrame(tester, film.engine);
      await report(tester, film.engine, position: minute);
      await report(tester, film.engine, position: minute, paused: true);
      expect(history.writes.last.position, minute.inMilliseconds);
      tell(40);
      await report(tester, film.engine, position: minute);
      expect(offered(film), _there);
      await film.dispose(tester);
    });

    testWidgets('it waits for a length, and for one that is not a clip’s', (
      tester,
    ) async {
      final film = await begin(tester);
      tell(40);
      for (final length in const [Duration.zero, Duration(minutes: 4)]) {
        await report(tester, film.engine, duration: length);
        await moment(tester);
        expect(offered(film), isNull, reason: '$length');
      }
      await report(tester, film.engine);
      expect(offered(film), _there);
      await film.dispose(tester);
    });

    testWidgets('it goes as the viewer seeks by themselves', (tester) async {
      const theirs = Duration(minutes: 50);
      final film = await begin(tester);
      await firstFrame(tester, film.engine);
      tell(40);
      await moment(tester);
      expect(offered(film), _there);
      await film.session.playback.seekTo(theirs);
      await report(tester, film.engine, position: theirs);
      expect(offered(film), isNull);
      await film.dispose(tester);
    });

    testWidgets('it comes also once "Start over" has gone', (tester) async {
      const here = Duration(minutes: 10);
      final film = await begin(tester, left: (at: here, when: _before));
      await report(tester, film.engine, position: here);
      film.session.dismissResumeHint();
      tell(40);
      await moment(tester);
      expect(offered(film), _there);
      await film.dispose(tester);
    });

    for (final (what, parts) in [
      ('sends any part, once that is known', true),
      ('only sends the whole film, never', false),
    ]) {
      testWidgets('of a server that $what', (tester) async {
        final asks = <String>[];
        await http.runWithClient(() async {
          final film = await begin(tester);
          await firstFrame(tester, film.engine);
          expect(asks, isEmpty);
          tell(40);
          await moment(tester);
          await moment(tester);
          expect(asks, hasLength(1));
          expect(offered(film), parts ? _there : null);
          await film.dispose(tester);
        }, () => servers(whole: {_a}, parts: parts, asks: asks));
      });
    }
  });

  group('while it is offered', () {
    /// The place is offered over a film that began at [at].
    Future<FilmSession> offer(
      WidgetTester tester, {
      Duration at = Duration.zero,
      List<StreamResult> links = _two,
      TorrentService? torrents,
    }) async {
      final film = await begin(
        tester,
        left: at == Duration.zero ? null : (at: at, when: _before),
        links: links,
        torrents: torrents,
      );
      await report(tester, film.engine, position: at);
      tell(40);
      await moment(tester);
      expect(offered(film), _there);
      return film;
    }

    /// The film plays on at [at], and it isn't offered again.
    Future<void> expectGone(
      WidgetTester tester,
      FilmSession film, {
      Duration at = const Duration(seconds: 5),
    }) async {
      expect(offered(film), isNull);
      await report(tester, film.engine, position: at);
      await moment(tester);
      expect(offered(film), isNull);
      expect(view(film).resumeHint, isNull);
      expect(film.seeks, isEmpty);
      await film.dispose(tester);
    }

    // Behind the lock, under the panel or in a small window nobody answers it,
    // and its ten seconds don't run.
    testWidgets('two minutes of the film take it back', (tester) async {
      final film = await offer(tester);
      await report(tester, film.engine, position: const Duration(seconds: 110));
      expect(offered(film), _there);
      await report(tester, film.engine, position: const Duration(seconds: 121));
      await expectGone(tester, film);
    });

    testWidgets('so does the film as it comes near', (tester) async {
      final film = await offer(
        tester,
        at: _there - const Duration(seconds: 100),
      );
      await report(
        tester,
        film.engine,
        position: _there - const Duration(seconds: 58),
      );
      await expectGone(tester, film, at: _there - const Duration(seconds: 90));
    });

    for (final (what, length, window) in [
      ('a clip in the place of the film', const Duration(seconds: 30), null),
      (
        'a channel',
        filmLength,
        (const Duration(seconds: 1000), const Duration(hours: 1)),
      ),
    ]) {
      testWidgets('$what takes it back, for the film after it too', (
        tester,
      ) async {
        final film = await offer(tester);
        film.session.pickSource(1, onTrial: false);
        await settle(tester);
        await report(
          tester,
          film.engine,
          position: window == null
              ? const Duration(seconds: 1)
              : const Duration(seconds: 3500),
          duration: length,
          window: window,
        );
        expect(offered(film), isNull);
        film.session.pickSource(0, onTrial: false);
        await settle(tester);
        expect(opens(film.engine), hasLength(3));
        await report(tester, film.engine);
        await expectGone(tester, film);
      });
    }

    testWidgets('so does a file beside the title', (tester) async {
      final film = await offer(
        tester,
        links: const [
          StreamResult(url: 'magnet:?xt=urn:btih:a', source: 'T'),
          StreamResult(url: _b, source: 'Two'),
        ],
        torrents: ReadyTorrents(),
      );
      await film.session.pickTorrentFile(
        const TorrentFile(index: 1, name: 'Extra.mkv'),
      );
      await settle(tester);
      expect(view(film).torrentFileLabel, 'Extra.mkv');
      // As long as the film.
      await report(tester, film.engine);
      expect(offered(film), isNull);
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(view(film).torrentFileLabel, isNull);
      await report(tester, film.engine);
      await expectGone(tester, film);
    });

    testWidgets(
      'a seek that no report has told of does, with the next source',
      (tester) async {
        const theirs = Duration(minutes: 1);
        final film = await offer(tester);
        unawaited(film.session.playback.seekTo(theirs));
        film.session.pickSource(1, onTrial: false);
        await settle(tester);
        expect(opens(film.engine), hasLength(2));
        expect(offered(film), isNull);
        await report(tester, film.engine, position: theirs);
        await moment(tester);
        expect(offered(film), isNull);
        await film.dispose(tester);
      },
    );

    testWidgets('another source of the film has it at its own place', (
      tester,
    ) async {
      final film = await offer(tester);
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(opens(film.engine), hasLength(2));
      // 40 % of this one.
      await report(tester, film.engine, duration: const Duration(minutes: 100));
      expect(offered(film), const Duration(minutes: 40));
      film.session.goOnFromOtherPlace();
      await tester.pump();
      expect(film.seeks, ['${const Duration(minutes: 40).inMilliseconds}']);
      await film.dispose(tester);
    });

    testWidgets('one that is only sent from its start takes it back', (
      tester,
    ) async {
      await http.runWithClient(() async {
        final film = await offer(tester);
        film.session.pickSource(1, onTrial: false);
        await settle(tester);
        expect(opens(film.engine), hasLength(2));
        await report(tester, film.engine);
        await moment(tester);
        await expectGone(tester, film);
      }, () => servers(whole: {_b}, parts: false));
    });
  });

  group('told once the film has opened, nothing is offered', () {
    /// The answer has come, and the film plays on.
    Future<void> expectNothing(WidgetTester tester, FilmSession film) async {
      final sought = [...film.seeks];
      final opened = opens(film.engine).length;
      await moment(tester);
      expect(offered(film), isNull);
      expect(film.seeks, sought);
      expect(opens(film.engine), hasLength(opened));
      await film.dispose(tester);
    }

    for (final (what, percent, left) in <(String, double, _Left?)>[
      (
        'where this device was later',
        40,
        (at: const Duration(minutes: 20), when: _since),
      ),
      (
        'where the film is already',
        40,
        (at: _there + const Duration(seconds: 50), when: _before),
      ),
      ('of a finished film', 95, null),
      ('where it had hardly begun', 1.9, null),
    ]) {
      testWidgets(what, (tester) async {
        final film = await begin(tester, left: left);
        await report(tester, film.engine, position: left?.at ?? Duration.zero);
        tell(percent);
        await expectNothing(tester, film);
      });
    }

    testWidgets('once the viewer has sought, also in the source before', (
      tester,
    ) async {
      // No two minutes on: that alone would be enough.
      const theirs = Duration(minutes: 1);
      final film = await begin(
        tester,
        links: const [
          StreamResult(url: _a, source: 'One'),
          StreamResult(url: 'https://site.test/b.mp4', source: 'Two'),
        ],
      );
      await firstFrame(tester, film.engine);
      // The first says no word any more from where they went.
      unawaited(film.session.playback.seekTo(theirs));
      film.session.pickSource(1, onTrial: false);
      await settle(tester);
      expect(opens(film.engine), hasLength(2));
      await report(tester, film.engine, position: theirs);
      tell(40);
      await expectNothing(tester, film);
    });

    testWidgets('after "Start over"', (tester) async {
      // Less than two minutes back: those alone would be enough.
      const here = Duration(seconds: 90);
      final film = await begin(tester, left: (at: here, when: _before));
      await report(tester, film.engine, position: here);
      film.session
        ..startOverFromHint()
        ..dismissResumeHint();
      await report(tester, film.engine, position: Duration.zero);
      tell(40);
      await expectNothing(tester, film);
    });

    testWidgets('after two minutes of the film', (tester) async {
      const here = Duration(minutes: 10);
      final film = await begin(tester, left: (at: here, when: _before));
      await report(tester, film.engine, position: here);
      await report(
        tester,
        film.engine,
        position: here + const Duration(minutes: 2),
      );
      tell(40);
      await expectNothing(tester, film);
    });

    testWidgets('of another episode', (tester) async {
      final film = await begin(tester, episode: firstEpisode);
      await firstFrame(tester, film.engine);
      tell(40, episode: 2);
      await expectNothing(tester, film);
    });

    testWidgets('of an episode that has gone meanwhile', (tester) async {
      final film = await begin(tester, episode: firstEpisode);
      await firstFrame(tester, film.engine);
      trackers.places = () async => const [];
      film.session.next();
      await settle(tester);
      expect(view(film).episode, secondEpisode);
      await firstFrame(tester, film.engine);
      tell(40, episode: 1);
      await expectNothing(tester, film);
    });

    testWidgets('on a live channel', (tester) async {
      final film = await begin(tester);
      Future<void> onAir(int seconds) => report(
        tester,
        film.engine,
        position: Duration(seconds: seconds),
        window: (const Duration(seconds: 1000), const Duration(hours: 1)),
      );
      await onAir(3500);
      tell(40);
      await onAir(3501);
      await expectNothing(tester, film);
    });

    testWidgets('as the same film plays again', (tester) async {
      const here = Duration(minutes: 10);
      final film = await begin(tester, left: (at: here, when: _before));
      await report(tester, film.engine, position: here);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await settle(tester);
      expect(view(film).ended, EndedKind.finished);
      // As if the other device had been later than this play.
      history.writes.clear();
      film.session.startOver();
      await settle(tester);
      await firstFrame(tester, film.engine);
      tell(40);
      await expectNothing(tester, film);
    });

    testWidgets('where the trackers fail', (tester) async {
      const here = Duration(minutes: 10);
      final film = await begin(tester, left: (at: here, when: _before));
      await report(tester, film.engine, position: here);
      told().completeError(StateError('no answer'));
      await expectNothing(tester, film);
    });
  });
}
