/// What is kept of a viewing: the place in the history, what the trackers hear,
/// the end, and the offer of the next episode.
///
/// An engine names a seek's target as its position at once, and says
/// nothing while nothing changes. So only a clock that runs is playback.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show FailureKind, TrackInfo, TrackRef, TrackType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show MaterialUiFinders;
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

final _film = MultimediaItem(
  title: 'Film',
  url: 'https://example.com/film.mp4',
  posterUrl: '',
  provider: 'Remote',
);

final _first = Episode(
  name: 'Ep 01',
  url: 'https://example.com/e1.mp4',
  season: 1,
  episode: 1,
);
final _second = Episode(
  name: 'Ep 02',
  url: 'https://example.com/e2.mp4',
  season: 1,
  episode: 2,
);
final _show = MultimediaItem(
  title: 'Show',
  url: 'https://example.com/show',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  episodes: [_first, _second],
  provider: 'Remote',
);

const _channelUrl = 'https://example.com/live/index.m3u8';
final _channel = MultimediaItem(
  title: 'Channel',
  url: _channelUrl,
  posterUrl: '',
  provider: 'Remote',
  contentType: MultimediaContentType.livestream,
);

const _tenMinutes = Duration(minutes: 10);

/// Two servers for whatever is asked for: `a.test` and `b.test`.
class _TwoServers extends SkyStreamProvider {
  @override
  String get name => 'Two';
  @override
  String get packageName => 'test.two';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => const [
    StreamResult(url: 'https://a.test/two.mp4', source: 'A'),
    StreamResult(url: 'https://b.test/two.mp4', source: 'B'),
  ];
}

/// A history that keeps whose each place is, in seconds.
class _ByEpisode extends RecordingWatchHistory {
  _ByEpisode(super.engineCalls);

  final List<(String?, int)> rows = [];

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) {
    rows.add((lastEpisodeUrl, position ~/ 1000));
    return super.saveProgress(item, position, duration);
  }
}

void main() {
  late FakePlayerEngine engine;
  late RecordingWatchHistory history;
  late RecordingTrackers trackers;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    history = RecordingWatchHistory(engine.calls);
    trackers = RecordingTrackers();
  });
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  /// The places written, in seconds, in order.
  List<int> places() => [
    for (final write in history.writes) write.position ~/ 1000,
  ];

  Future<void> open(
    WidgetTester tester,
    MultimediaItem item, {
    Episode? episode,
    bool isTv = true,
    List<StreamResult>? sources,
    List<Override> overrides = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    preloadedStreams: sources,
    item: item,
    episode: episode,
    videoUrl: episode?.url ?? item.url,
    isTv: isTv,
    overrides: [
      watchHistoryProvider.overrideWith(() => history),
      historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
      watchTrackerProvider.overrideWithValue(trackers),
      ...overrides,
    ],
  );

  /// Plays to ten minutes, which is written, and forgets what was told until
  /// then. The trackers know the length by now.
  Future<void> playToTen(
    WidgetTester tester,
    MultimediaItem item, {
    Episode? episode,
    List<Override> overrides = const [],
  }) async {
    await open(tester, item, episode: episode, overrides: overrides);
    await firstFrame(tester, engine);
    await report(tester, engine, position: _tenMinutes);
    expect(places(), [600]);
    expect(trackers.calls, ['start:0']);
    history.writes.clear();
    trackers.calls.clear();
  }

  testWidgets(
    'a drag to the end counts for nothing until it plays there',
    variant: texturePlatform,
    (tester) async {
      const nearTheEnd = Duration(minutes: 89, seconds: 50);
      await playToTen(tester, _show, episode: _first);

      await playerHooks(tester).debugPlayback.seekTo(nearTheEnd);
      await tester.pump(const Duration(seconds: 3));
      expect(playerHooks(tester).debugPlayback.value.position, nearTheEnd);
      expect(history.writes, isEmpty);
      expect(trackers.calls, isEmpty);
      expect(find.byKey(PlayerKeys.upNextCard), findsNothing);

      await report(tester, engine, position: nearTheEnd);
      await settle(tester);
      expect(places().first, nearTheEnd.inSeconds);
      expect(trackers.calls, ['watched']);
      expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
    },
  );

  /// The seeks in the log, from where to where in milliseconds, and `landed`
  /// for each that got there.
  List<Object?> loggedSeeks(WidgetTester tester) => [
    for (final event in playerHooks(tester).debugSession.qoe.log.events)
      if (event.kind == QoeEventKind.seek)
        (event.fields['fromMs'], event.fields['toMs'])
      else if (event.kind == QoeEventKind.seekDone)
        'landed',
  ];

  // Such an engine has no seek target to read, so the log goes by the requests
  // and by where it says it is.
  testWidgets(
    'the log has each seek, from where to where, and when it landed',
    variant: texturePlatform,
    (tester) async {
      const there = Duration(minutes: 30), further = Duration(minutes: 40);
      await playToTen(tester, _film);
      List<Object?> seeks() => loggedSeeks(tester);

      await playerHooks(tester).debugPlayback.seekTo(there);
      await tester.pump(const Duration(seconds: 1));
      expect(seeks(), [(600000, 1800000)], reason: 'still on its way');
      await report(tester, engine, position: there);
      expect(seeks(), [(600000, 1800000), 'landed']);

      // Paused, where nothing plays that could say so.
      await report(tester, engine, position: there, paused: true);
      await playerHooks(tester).debugPlayback.seekTo(further);
      await report(tester, engine, position: further, paused: true);
      expect(seeks().skip(2), [(1800000, 2400000), 'landed']);
    },
  );

  testWidgets(
    'the log has a drag along the bar, and two steps that land as one',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _film, isTv: false);
      await firstFrame(tester, engine);
      await report(tester, engine, position: _tenMinutes);
      await revealPlayerControls(tester);
      await tester.pump();

      final bar = tester.getRect(find.byKey(PlayerKeys.seekBar));
      final finger = await tester.startGesture(
        Offset(bar.left + bar.width / 4, bar.center.dy),
      );
      await finger.moveTo(bar.center);
      await tester.pump();
      await finger.up();
      await tester.pump();
      final there = playerHooks(tester).debugPlayback.value.position;
      expect(there.inMinutes, closeTo(filmLength.inMinutes / 2, 2));
      await report(tester, engine, position: there);
      final dragged = loggedSeeks(tester);
      expect(dragged.first, isA<(Object?, Object?)>());
      expect((dragged.first! as (Object?, Object?)).$1, 600000);
      expect(
        (dragged[dragged.length - 2]! as (Object?, Object?)).$2,
        there.inMilliseconds,
      );
      expect(dragged.where((entry) => entry == 'landed'), hasLength(1));

      // The second counts from where the first is going.
      for (var press = 0; press < 2; press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(seconds: 1));
      final at = there.inMilliseconds;
      expect(loggedSeeks(tester).skip(dragged.length), [
        (at, at + 10000),
        (at + 10000, at + 20000),
      ]);
      await report(
        tester,
        engine,
        position: there + const Duration(seconds: 20),
      );
      expect(loggedSeeks(tester).skip(dragged.length + 2), ['landed']);
    },
  );

  testWidgets(
    'a drag to the very end ends the film, and Start Over begins at the start',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      await playToTen(tester, _film);
      await playerHooks(tester).debugPlayback.seekTo(filmLength);
      engine.end();
      await settle(tester);

      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(1), reason: 'no recovery');
      expect(trackers.calls, [
        'stop:11',
      ], reason: 'nobody can take a "watched" back');
      expect(
        places().last,
        filmLength.inSeconds,
        reason: 'or the title page would go on where the drag began',
      );

      await tester.tap(find.text(l10n.startOver));
      await settle(tester);
      expect(opens(engine), ['open:${_film.url}@0', 'open:${_film.url}@0']);
    },
  );

  testWidgets(
    'a seek away from the end plays on without the card, and the next end '
    'brings it back',
    variant: texturePlatform,
    (tester) async {
      const nearTheEnd = Duration(minutes: 89, seconds: 45);
      await playToTen(tester, _film);
      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 1),
      );
      engine.end();
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);

      // As the small window's Back 10 seconds does.
      await playerHooks(tester).debugPlayback.seekTo(nearTheEnd);
      await report(tester, engine, position: nearTheEnd);
      await playFor(tester, const Duration(seconds: 2));
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      expect(opens(engine), hasLength(1));

      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 1),
      );
      engine.end();
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
    },
  );

  testWidgets(
    'a failure behind the ended card changes nothing',
    variant: texturePlatform,
    (tester) async {
      await playToTen(tester, _film);
      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 1),
      );
      engine.end();
      await settle(tester);
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'an end in the middle is a failure, and the place before it is kept',
    variant: texturePlatform,
    (tester) async {
      await playToTen(
        tester,
        _film,
        overrides: [sourceCheckProvider.overrideWithValue(answeringCheck)],
      );
      engine.end();
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      expect(opens(engine).last, 'open:${_film.url}@600000');
      expect(places().toSet(), {600});
    },
  );

  // Such an engine names where it stands in every report, a seek's target too.
  testWidgets(
    "a host's clip in the film's place is no place in it, whatever is done "
    'there',
    variant: texturePlatform,
    (tester) async {
      const clip = Duration(seconds: 40);
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        videoUrl: _film.url,
        preloadedStreams: const [
          StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
          StreamResult(url: 'https://b.test/film.mp4', source: 'B'),
          StreamResult(url: 'https://c.test/film.mp4', source: 'C'),
        ],
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
          watchTrackerProvider.overrideWithValue(trackers),
          sourceCheckProvider.overrideWithValue(goneCheck),
        ],
      );
      await firstFrame(tester, engine);
      await report(tester, engine, position: _tenMinutes);
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine).last, 'open:https://b.test/film.mp4@600000');

      Future<void> at(int seconds, {bool paused = false}) => report(
        tester,
        engine,
        position: Duration(seconds: seconds),
        duration: clip,
        paused: paused,
      );
      await at(2);
      await at(3);
      await playerHooks(tester).debugPlayback
          .seekTo(const Duration(seconds: 20));
      await at(20);
      await at(21, paused: true);
      await at(39);
      engine.end();
      await settle(tester);

      expect(opens(engine).last, 'open:https://c.test/film.mp4@600000');
      expect(places().toSet(), {600});
      // The pause is told, at the film's own place: ten minutes of ninety.
      expect(trackers.calls, ['start:0', 'pause:11']);
    },
  );

  testWidgets(
    "a host's clip in the place of a film nobody has played yet is known by "
    'how long its page says the film is',
    variant: texturePlatform,
    (tester) async {
      const clip = Duration(seconds: 40);
      await pumpPlayerOn(
        tester,
        engine,
        item: _film.copyWith(duration: 90),
        videoUrl: _film.url,
        preloadedStreams: const [
          StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
          StreamResult(url: 'https://b.test/film.mp4', source: 'B'),
        ],
        overrides: [
          watchHistoryProvider.overrideWith(() => history),
          historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
          watchTrackerProvider.overrideWithValue(trackers),
          sourceCheckProvider.overrideWithValue(goneCheck),
        ],
      );
      for (final at in const [1, 2, 20, 39, 40]) {
        await report(
          tester,
          engine,
          position: Duration(seconds: at),
          duration: clip,
        );
      }
      engine.end();
      await settle(tester);
      expect(opens(engine).last, 'open:https://b.test/film.mp4@0');
      expect(history.writes, isEmpty);
      expect(trackers.calls, isEmpty);
    },
  );

  testWidgets(
    'a pause writes the place once, however often it is reported',
    variant: texturePlatform,
    (tester) async {
      await playToTen(tester, _film);
      await report(
        tester,
        engine,
        position: _tenMinutes + const Duration(minutes: 1),
      );
      expect(places(), isEmpty, reason: 'too near to the last write');
      for (var i = 0; i < 10; i++) {
        await report(
          tester,
          engine,
          paused: true,
          position: _tenMinutes + const Duration(minutes: 1),
          buffered: Duration(minutes: 11 + i),
        );
        await tester.pump(const Duration(seconds: 1));
      }
      expect(places(), [660]);
      expect(trackers.calls, ['pause:12']);
    },
  );

  testWidgets(
    'a film that plays on without a word is no stall, and its place is kept',
    variant: texturePlatform,
    (tester) async {
      await playToTen(tester, _film);
      await playFor(tester, const Duration(minutes: 2));
      expect(opens(engine), hasLength(1));
      expect(
        playerHooks(tester).debugPlayback.value.position.inSeconds,
        inInclusiveRange(719, 720),
      );

      await tester.pumpWidget(const SizedBox());
      expect(places().single, inInclusiveRange(719, 720));
      expect(engine.calls.last, 'dispose');
      expect(
        history.writes.single.engineCalls,
        lessThan(engine.calls.length),
        reason: 'written before the engine goes',
      );
    },
  );

  testWidgets(
    'what the engine calls live is kept without a place, and nobody is told',
    variant: texturePlatform,
    (tester) async {
      // A film whose stream turns out to be a live one: its window's end is
      // no 85 % of anything.
      await open(tester, _film);
      for (var s = 0; s < 5; s++) {
        await report(
          tester,
          engine,
          position: Duration(seconds: 1100 + s),
          window: (const Duration(seconds: 1000), Duration(seconds: 1120 + s)),
        );
      }
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect([for (final write in history.writes) write.position], [0]);
      expect(trackers.calls, isEmpty);
    },
  );

  testWidgets(
    'the end of what only the engine calls live is a dropped feed, not a '
    'finished film',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _film,
        overrides: [sourceCheckProvider.overrideWithValue(answeringCheck)],
      );
      for (var s = 0; s < 3; s++) {
        await report(
          tester,
          engine,
          position: Duration(seconds: 1880 + s),
          window: (
            const Duration(seconds: 1000),
            const Duration(seconds: 1900),
          ),
        );
      }
      engine.end();
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      expect([for (final write in history.writes) write.position], [0]);
      expect(opens(engine), [
        'open:${_film.url}@0',
        'open:${_film.url}@default',
      ]);
    },
  );

  testWidgets(
    'a live window is sought in by position, and LIVE goes to its edge',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      const window = (Duration(seconds: 1000), Duration(seconds: 1120));
      await open(tester, _channel, isTv: false);
      await report(
        tester,
        engine,
        position: const Duration(seconds: 1060),
        window: window,
      );
      await revealPlayerControls(tester);
      await tester.pump();
      expect(find.text('\u22121:00'), findsOneWidget);
      engine.calls.clear();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(seconds: 1));
      expect(engine.calls, ['seek:1050000']);

      engine.calls.clear();
      await tester.tap(find.byMaterialTooltip(l10n.playerGoLive));
      await tester.pump(const Duration(seconds: 1));
      expect(engine.calls, ['live-edge']);
      expect(opens(engine), isEmpty, reason: 'it lands its seeks by itself');
    },
  );

  testWidgets(
    'a pause while the next episode is made ready is no place in that one',
    variant: texturePlatform,
    (tester) async {
      // Pages rather than files, so that servers are looked for.
      final [one, two] = [
        for (final number in [1, 2])
          Episode(
            name: 'Ep $number',
            url: 'https://site.test/show/$number',
            season: 1,
            episode: number,
          ),
      ];
      final kept = _ByEpisode(engine.calls);
      history = kept;
      await open(
        tester,
        MultimediaItem(
          title: 'Show',
          url: 'https://site.test/show',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          episodes: [one, two],
        ),
        episode: one,
        sources: const [
          StreamResult(url: 'https://a.test/one.mp4', source: 'A'),
        ],
        overrides: [
          activeProviderProvider.overrideWithValue(_TwoServers()),
          sourceCheckProvider.overrideWithValue(goneCheck),
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      await firstFrame(tester, engine);
      await report(tester, engine, position: _tenMinutes);
      final ready = Completer<void>();
      engine
        ..calls.clear()
        ..onConfigure = () => ready.future;

      playerHooks(tester).debugNext!();
      await settle(tester);
      await report(tester, engine, paused: true, position: _tenMinutes);
      expect(opens(engine), isEmpty);
      ready.complete();
      await settle(tester);
      const first = 'open:https://a.test/two.mp4@0';
      expect(opens(engine).single, startsWith(first));

      // What was said meanwhile is no place at its next server either.
      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), [
        startsWith(first),
        startsWith('open:https://b.test/two.mp4@0'),
      ]);
      await firstFrame(tester, engine);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(kept.rows, contains((one.url, 600)));
      expect(kept.rows, isNot(contains((two.url, 600))));
    },
  );

  testWidgets(
    "the next episode starts without the last one's delays",
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      await open(
        tester,
        _show,
        episode: _first,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      await firstFrame(tester, engine);
      await playerHooks(tester).debugPlayback.setDelays(
        audio: const Duration(milliseconds: -300),
        subtitles: const Duration(milliseconds: 500),
      );
      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 10),
      );
      await tester.pump();
      engine.calls.clear();

      await tester.tap(find.text(l10n.playNow));
      await settle(tester);
      expect(
        [
          for (final call in engine.calls)
            if (call.startsWith('delays:') || call.startsWith('open:')) call,
        ],
        ['delays:0:0', 'open:${_second.url}@0'],
      );
    },
  );

  testWidgets(
    "the next episode starts on its own audio, also when the last one's was "
    'shifted against the picture',
    variant: texturePlatform,
    (tester) async {
      TrackInfo audio(String id, String language, {bool on = false}) =>
          TrackInfo(
            ref: TrackRef(TrackType.audio, id),
            label: '',
            language: language,
            selected: on,
          );
      await open(
        tester,
        _show,
        episode: _first,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      await firstFrame(tester, engine);
      engine.setTracks([audio('a1', 'en'), audio('a2', 'hi', on: true)]);
      await settle(tester);
      await playerHooks(tester).debugPlayback
          .setDelays(audio: const Duration(milliseconds: -300));
      await tester.pump();

      playerHooks(tester).debugNext!();
      await settle(tester);
      expect(opens(engine), hasLength(2));
      engine.calls.clear();
      engine.setTracks([audio('b1', 'en', on: true), audio('b2', 'hi')]);
      await firstFrame(tester, engine);
      await settle(tester);
      expect(engine.calls.where((call) => call.startsWith('track:')), isEmpty);
    },
  );

  testWidgets(
    'the bar shows how far the buffer reaches',
    variant: texturePlatform,
    (tester) async {
      double band() => switch (filmControls(tester).seekBar.value.loaded) {
        [] => 0,
        [(0, final end)] => end,
        final parts => throw StateError('not one stretch: $parts'),
      };
      await open(tester, _film);
      await firstFrame(tester, engine);
      await report(
        tester,
        engine,
        position: _tenMinutes,
        buffered: filmLength * 0.5,
      );
      expect(band(), 0.5);
      await report(
        tester,
        engine,
        position: _tenMinutes,
        duration: Duration.zero,
        buffered: filmLength * 0.5,
      );
      expect(band(), 0, reason: 'half of what?');
    },
  );
}
