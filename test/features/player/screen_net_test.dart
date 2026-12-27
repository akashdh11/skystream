/// What the player's screen must keep while its parts move out of it: each
/// test goes red when one statement of `player_screen.dart` is lost that no
/// other test of the player missed. "Holds" names the statement.
library;

import 'dart:async';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodCall;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, Key, Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/intro_db_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/fake_watch_tracker.dart';
import '../../support/memory_preferences.dart';
import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/panel_finders.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

class _Torrents implements TorrentService {
  final Completer<void> ready = Completer<void>();
  final List<String> calls = <String>[];

  /// What the server makes of the torrent; null when it can't be prepared.
  String? address = 'http://127.0.0.1:9/pack/0';

  @override
  Future<String?> getStreamUrl(
    String magnetLink, {
    ChooseTorrentVideo? choose,
  }) async {
    calls.add('url');
    await ready.future;
    return address;
  }

  @override
  Future<TorrentStatus?> getCurrentStatus() async => null;
  @override
  TorrentSettings? takeStartSettings() => null;
  @override
  String? get serverUrl => null;
  @override
  void bufferForNextStart({
    required int cacheMb,
    required int readAheadPercent,
  }) {}
  @override
  Future<TorrentHold> hold(String holder) async =>
      TorrentHold.forTesting(holder);
  @override
  Future<void> release(TorrentHold claim) async {}
  @override
  Future<void> releaseExternal() async {}
  @override
  Future<bool> holdExternal() async => true;
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Whose extends MuteWatchHistory {
  final List<String> writes = <String>[];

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
  }) async {
    writes.add(
      '$position of S${season}E$episode $lastEpisodeUrl from $lastStreamUrl',
    );
  }
}

class _Marks extends QuietEpisodeWatch {
  final List<String> marked = <String>[];

  @override
  Future<void> setWatched(
    String mainUrl,
    Episode episode,
    bool watched,
  ) async => marked.add(episode.url);
}

/// IntroDB is on, whatever its default is.
MemoryPreferences _skipOn() =>
    MemoryPreferences({'introdb_integration_enabled': true});

/// Bands for the first episode, none for any other.
class _FirstOnly extends IntroDbService {
  _FirstOnly() : super(Dio());

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    required int season,
    required int episode,
    int? duration,
  }) async => episode == 1
      ? [SkipSegment(startTime: 300, endTime: 400, type: SkipType.intro)]
      : const [];
}

/// Bands that arrive when [ready] says so.
class _LateBands extends IntroDbService {
  _LateBands(this.ready) : super(Dio());

  final Completer<void> ready;

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    required int season,
    required int episode,
    int? duration,
  }) async {
    await ready.future;
    return [SkipSegment(startTime: 300, endTime: 400, type: SkipType.intro)];
  }
}

class _Trackers extends FakeWatchTracker {
  final List<String> stops = <String>[];
  int pauses = 0;

  @override
  Future<void> scrobblePause(
    MultimediaItem item,
    Episode? episode,
    double fraction,
  ) async => pauses++;

  @override
  Future<void> scrobbleStop(
    MultimediaItem item,
    Episode? episode,
    double fraction, {
    required String sessionKey,
  }) async => stops.add('${episode?.url} at ${(fraction * 100).round()}');
}

class _Plugin extends SkyStreamProvider {
  static const String pluginName = 'Plugin';

  @override
  String get packageName => 'test.plugin';
  @override
  String get name => pluginName;
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => const [StreamResult(url: 'https://b.test/e2.mp4', source: 'Two')];
}

class _Extensions extends ExtensionManager {
  @override
  List<SkyStreamProvider> build() => <SkyStreamProvider>[_Plugin()];
}

/// A pack of two files, every one of them ready.
class _Pack extends _Torrents {
  @override
  Future<TorrentStatus?> getCurrentStatus() async =>
      TorrentStatus.fromMap(<dynamic, dynamic>{
        'title': 'Pack',
        'stat_string': 'Seeding',
        'file_stats': <dynamic>[
          <dynamic, dynamic>{
            'id': 0,
            'path': 'Pack/First file.mkv',
            'length': 10,
          },
          <dynamic, dynamic>{
            'id': 1,
            'path': 'Pack/Second file.mkv',
            'length': 20,
          },
        ],
      });

  @override
  Future<String?> getStreamUrlForFileIndex(int index) async =>
      'http://127.0.0.1:9/pack/$index';
}

void main() => onEveryEngine(_cases);

void _cases() {
  late PlayedFilm film;

  setUp(() {
    film = PlayedFilm();
    installEngineMocks(film: film);
  });
  tearDown(removeEngineMocks);

  List<String> opened() => [for (final open in engineOpens()) open.url];

  // Holds the checks `generation != _generation` in `_openAttempt`, before the
  // engine is handed anything. Each is backed by the next one: this goes red
  // when all of them are gone.
  testWidgets(
    'a torrent that is ready after the viewer picked another source plays nothing',
    variant: texturePlatform,
    (tester) async {
      final torrents = _Torrents();
      await pumpPlayer(
        tester,
        preloadedStreams: const [
          StreamResult(
            url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
            source: 'Torrent 1080p',
            providerName: 'T',
          ),
          StreamResult(url: 'https://cdn.test/film.mp4', source: 'Server'),
        ],
        overrides: [torrentServiceProvider.overrideWithValue(torrents)],
      );
      await settle(tester);
      expect(
        torrents.calls,
        contains('url'),
        reason: 'the torrent is being prepared',
      );
      expect(opened(), isEmpty);
      await tester.tap(find.byKey(PlayerKeys.startupRow(1)));
      await settle(tester);
      expect(opened(), ['https://cdn.test/film.mp4']);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 120000, duration: 5400000));

      torrents.ready.complete();
      await settle(tester);
      expect(opened(), [
        'https://cdn.test/film.mp4',
      ], reason: 'the film the viewer picked plays on');
      await tester.pumpWidget(const SizedBox());
    },
  );

  final one = Episode(
    name: 'Ep 01',
    url: 'https://example.com/e1.mp4',
    season: 1,
    episode: 1,
  );
  final two = Episode(
    name: 'Ep 02',
    url: 'https://example.com/e2.mp4',
    season: 1,
    episode: 2,
  );
  final show = MultimediaItem(
    title: 'Show',
    // TMDB's, with an IMDb id: IntroDB is asked about it.
    url: 'tmdb:tv:209867',
    source: kTmdbItemSource,
    imdbId: 'tt1234567',
    posterUrl: '',
    contentType: MultimediaContentType.series,
    episodes: [one, two],
    provider: 'Remote',
  );

  Future<(_Whose, _Marks)> playBoth(WidgetTester tester) async {
    final history = _Whose();
    final marks = _Marks();
    await pumpPlayer(
      tester,
      item: show,
      episode: one,
      videoUrl: one.url,
      overrides: [
        watchHistoryProvider.overrideWith(() => history),
        episodeWatchRepositoryProvider.overrideWithValue(marks),
        downloadServiceProvider.overrideWith(
          (ref) => GatedDownloads(ref)..gate.complete(),
        ),
      ],
    );
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 599000, duration: 1200000));
    await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
    await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
    await sendEvent(tester, snapshot(state: 'ended'));
    // The up-next card's countdown, should it still run.
    await tester.pump(const Duration(seconds: 16));
    await settle(tester);
    expect(opened(), hasLength(2), reason: 'the next episode opened');
    return (history, marks);
  }

  // Holds `_recorder = PlaybackProgressRecorder(episode: currentEpisode)` at each
  // start, and `lastStreamUrl: _lastStreamUrl` in the write.
  testWidgets(
    "the next episode's position is written as that episode's, with its own address",
    variant: texturePlatform,
    (tester) async {
      final (history, _) = await playBoth(tester);
      history.writes.clear();
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 299000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 300000, duration: 1200000));
      expect(history.writes, isNotEmpty);
      expect(
        history.writes,
        everyElement(
          contains(
            'S1E2 https://example.com/e2.mp4 from https://example.com/e2.mp4',
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_tracker = PlaybackTracker(episode: currentEpisode)`.
  testWidgets(
    'watching the next episode to its end marks that one watched',
    variant: texturePlatform,
    (tester) async {
      final (_, marks) = await playBoth(tester);
      expect(marks.marked, [one.url]);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1098000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      expect(marks.marked, [one.url, two.url]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_nextEpisodeDeclined = false` in `_startEpisode`.
  testWidgets(
    "a card refused in one episode comes again in the next",
    variant: texturePlatform,
    (tester) async {
      final three = Episode(
        name: 'Ep 03',
        url: 'https://example.com/e3.mp4',
        season: 1,
        episode: 3,
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Show',
          url: 'https://example.com/show',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          episodes: [one, two, three],
          provider: 'Remote',
        ),
        episode: one,
        videoUrl: one.url,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1190000, duration: 1200000));
      await tester.pump();
      await tester.tap(find.text(l10n.cancel));
      await tester.pump();
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      await tester.tap(find.text(l10n.playEpisode(l10n.next, 1, 2)));
      await settle(tester);
      expect(opened(), hasLength(2), reason: 'episode 2 opened');
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1190000, duration: 1200000));
      await tester.pump();
      expect(
        find.byKey(PlayerKeys.upNextCard),
        findsOneWidget,
        reason: "episode 1's refusal says nothing about this one",
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_skipSegments = const <SkipSegment>[]` in `_startEpisode`.
  testWidgets(
    "an episode without skip bands shows none of the last one's",
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        item: show,
        episode: one,
        videoUrl: one.url,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
          preferencesProvider.overrideWithValue(_skipOn()),
          introDbServiceProvider.overrideWithValue(_FirstOnly()),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 349000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 350000, duration: 1200000));
      expect(find.byKey(PlayerKeys.skipChip), findsOneWidget);
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await tester.pump(const Duration(seconds: 16));
      await settle(tester);
      expect(opened(), hasLength(2), reason: 'episode 2 opened');
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 349000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 350000, duration: 1200000));
      expect(find.byKey(PlayerKeys.skipChip), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  final three = Episode(
    name: 'Ep 03',
    url: 'https://example.com/e3.mp4',
    season: 1,
    episode: 3,
  );
  final longShow = MultimediaItem(
    title: 'Show',
    url: 'https://example.com/show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
    episodes: [one, two, three],
    provider: 'Remote',
  );
  downloads() => downloadServiceProvider.overrideWith(
    (ref) => GatedDownloads(ref)..gate.complete(),
  );
  void pressNext(WidgetTester tester) => playerHooks(tester).debugNext!();

  // Holds `_sawEnded = false` at each open.
  testWidgets(
    'the last episode ends with its card after another ended before it',
    variant: texturePlatform,
    (tester) async {
      await playBoth(tester);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `recorder.recordLivestream()`.
  testWidgets(
    'a live channel that plays is put back in the history',
    variant: texturePlatform,
    (tester) async {
      final history = _Whose();
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Channel',
          url: 'https://example.com/live.m3u8',
          posterUrl: '',
          contentType: MultimediaContentType.livestream,
          provider: 'Remote',
        ),
        videoUrl: 'https://example.com/live.m3u8',
        overrides: [watchHistoryProvider.overrideWith(() => history)],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 3000));
      expect(history.writes, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_pauseRequestsAtFailure = _controller.pauseRequests`.
  testWidgets(
    'a film paused and played on earlier plays on after a reconnect',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: const [
          StreamResult(url: 'https://a.test/one.mp4', source: 'One'),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
      await pausePlayback(tester);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 120000, duration: 5400000),
      );
      await resumePlayback(tester);
      await sendEvent(tester, snapshot(position: 121000, duration: 5400000));
      await sendEvent(tester, snapshot(position: 122000, duration: 5400000));
      await sendEvent(
        tester,
        snapshot(state: 'error', position: 122000, duration: 5400000),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opened().length, greaterThan(1), reason: 'reconnected');
      expect(engineOpens().last.plays, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  const magnet = StreamResult(
    url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
    source: 'Torrent 1080p',
    providerName: 'T',
  );

  // Holds `torrent: isTorrentSource(stream) || ...` of the first-frame
  // watch.
  testWidgets(
    'a torrent that takes 100 seconds to its first picture is waited for',
    variant: texturePlatform,
    (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await pumpPlayer(
        tester,
        preloadedStreams: const [magnet],
        overrides: [
          torrentServiceProvider.overrideWithValue(
            _Torrents()..ready.complete(),
          ),
        ],
      );
      await settle(tester);
      expect(opened(), hasLength(1));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opened(), hasLength(1));
      expect(find.text(l10n.playerStartupTryAgain), findsNothing);
      await sendFirstFrame(tester);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_attemptIsTorrent ? kTorrentStallRecoverAfter`.
  testWidgets(
    'a torrent that stalls for a minute is waited for',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: const [magnet],
        overrides: [
          torrentServiceProvider.overrideWithValue(
            _Torrents()..ready.complete(),
          ),
        ],
      );
      await settle(tester);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
      await sendEvent(tester, snapshot(position: 121000, duration: 5400000));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opened(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_advancing` in `_advance`.
  testWidgets(
    'Next pressed twice at once goes one episode on',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        item: longShow,
        episode: one,
        videoUrl: one.url,
        overrides: [downloads()],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
      final next = playerHooks(tester).debugNext!;
      next();
      next();
      await settle(tester);
      expect(opened(), [one.url, two.url]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds the `setState` around `_skipSegments = segments`.
  testWidgets(
    'bands that arrive while the film plays show the chip',
    variant: texturePlatform,
    (tester) async {
      final ready = Completer<void>();
      await pumpPlayer(
        tester,
        item: show,
        episode: one,
        videoUrl: one.url,
        overrides: [
          downloads(),
          preferencesProvider.overrideWithValue(_skipOn()),
          introDbServiceProvider.overrideWithValue(_LateBands(ready)),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 349000, duration: 1200000));
      ready.complete();
      await settle(tester);
      await sendEvent(tester, snapshot(position: 350000, duration: 1200000));
      expect(find.byKey(PlayerKeys.skipChip), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_platform.syncPipState(...)`.
  testWidgets(
    'the window of picture-in-picture hears of a pause',
    variant: texturePlatform,
    (tester) async {
      final told = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pipChannel,
        (MethodCall call) async {
          if (call.method == 'setPipState') {
            told.add((call.arguments as Map<Object?, Object?>)['isPlaying']);
          }
          return null;
        },
      );
      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
      await pausePlayback(tester);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 120000, duration: 5400000),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(told, isNotEmpty);
      expect(told.last, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_tracker?.finish()` in `_advance`.
  testWidgets(
    'Next tells the trackers where the last episode stopped',
    variant: texturePlatform,
    (tester) async {
      final trackers = _Trackers();
      await pumpPlayer(
        tester,
        item: show,
        episode: one,
        videoUrl: one.url,
        overrides: [
          downloads(),
          watchTrackerProvider.overrideWithValue(trackers),
        ],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 599000, duration: 1200000));
      await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
      pressNext(tester);
      await settle(tester);
      expect(trackers.stops, ['${one.url} at 50']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  /// Android's own order of an app sent away and brought back.
  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  }

  void leave(WidgetTester tester) => lifecycle(tester, const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]);
  void comeBack(WidgetTester tester) => lifecycle(tester, const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]);

  const hls = [StreamResult(url: 'https://a.test/film.m3u8', source: 'A')];

  Future<void> tick(WidgetTester tester) async {
    await film.emit(const <String, Object?>{});
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> embed(WidgetTester tester, String name) async {
    film
      ..subtitle = <Map<String, Object?>>[
        <String, Object?>{'id': 3, 'name': name},
      ]
      ..activeSubtitleId = -1;
    await film.emit();
    await tester.pump(const Duration(milliseconds: 400));
    await tick(tester);
    await tick(tester);
  }

  Future<AppLocalizations> openTab(
    WidgetTester tester,
    String Function(AppLocalizations) tab,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await revealPlayerControls(tester);
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    await tester.tap(find.text(tab(l10n)));
    await settle(tester);
    return l10n;
  }

  // Holds `_subtitlesOffPending = false` as the panel opens.
  testWidgets(
    'with subtitles off by default, a track the viewer picks in the video stays on',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        settings: const PlayerSettings(subtitleDefault: SubtitleDefault.off),
      );
      await tick(tester);
      await embed(tester, 'Commentary');
      await openTab(tester, (l10n) => l10n.subtitles);
      await tester.tap(panelRow('Commentary'));
      await settle(tester);
      await tick(tester);
      await tick(tester);
      expect(film.activeSubtitleId, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a film that has ended is not opened again as the app comes back',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: hls);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 5398000, duration: 5400000));
      await sendEvent(tester, snapshot(position: 5399000, duration: 5400000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      leave(tester);
      await tester.pump(const Duration(minutes: 2));
      comeBack(tester);
      await settle(tester);
      expect(opened(), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  /// Episode 1 out of a pack, by its second file, which the viewer picked;
  /// episode 2 a plain address.
  Future<void> playPack(WidgetTester tester) async {
    await pumpPlayer(
      tester,
      item: MultimediaItem(
        title: 'Show',
        url: 'https://example.com/show',
        posterUrl: '',
        contentType: MultimediaContentType.series,
        episodes: [one, two],
        provider: _Plugin.pluginName,
      ),
      episode: one,
      videoUrl: one.url,
      preloadedStreams: const [magnet],
      overrides: [
        downloads(),
        torrentServiceProvider.overrideWithValue(_Pack()..ready.complete()),
        extensionManagerProvider.overrideWith(_Extensions.new),
      ],
    );
    await settle(tester);
    await sendFirstFrame(tester);
    expect(opened().last, 'http://127.0.0.1:9/pack/0');
    await openTab(tester, (l10n) => l10n.subtitles);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await pressPanelTab(tester, PlayerPanelTab.files);
    await settle(tester);
    await tester.tap(panelText(nameInParts('Second file.mkv')));
    await settle(tester);
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 60000, duration: 1200000));
    await revealPlayerControls(tester);
    expect(
      find.textContaining('Second file.mkv'),
      findsWidgets,
      reason: 'named by its file',
    );
    pressNext(tester);
    await settle(tester);
    expect(opened().last, 'https://b.test/e2.mp4');
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 60000, duration: 1200000));
    await revealPlayerControls(tester);
  }

  // Holds `_torrentFileLabel`, `_torrentFileIndex` and
  // `_torrentStatus` reset in `_startEpisode`.
  testWidgets(
    'the file picked from one episode does not name the next',
    variant: texturePlatform,
    (tester) async {
      await playPack(tester);
      expect(find.textContaining('Second file.mkv'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `_tracker?.onPaused()`.
  testWidgets('the trackers hear of a pause', variant: texturePlatform, (
    tester,
  ) async {
    final trackers = _Trackers();
    await pumpPlayer(
      tester,
      item: show,
      episode: one,
      videoUrl: one.url,
      overrides: [watchTrackerProvider.overrideWithValue(trackers)],
    );
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 599000, duration: 1200000));
    await sendEvent(tester, snapshot(position: 600000, duration: 1200000));
    await pausePlayback(tester);
    await sendEvent(
      tester,
      snapshot(state: 'paused', position: 600000, duration: 1200000),
    );
    expect(trackers.pauses, 1);
    await tester.pumpWidget(const SizedBox());
  });

  // Holds `_nextEpisodeOffer = null` in `_startEpisode`: left standing,
  // the card counts down again over the episode it offered, and skips it.
  testWidgets(
    'the card that offered an episode is gone once that episode plays',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        item: longShow,
        episode: one,
        videoUrl: one.url,
        overrides: [downloads()],
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1190000, duration: 1200000));
      expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
      await sendEvent(tester, snapshot(position: 1199000, duration: 1200000));
      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      expect(opened(), [one.url, two.url]);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 60000, duration: 1200000));
      expect(find.byKey(PlayerKeys.upNextCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `episode: _currentEpisode` in the bar's title and on the start-up
  // view.
  testWidgets(
    'the next episode is named while it loads and while it plays',
    variant: texturePlatform,
    (tester) async {
      await playBoth(tester);
      Finder named(Key part, String episode) => find.descendant(
        of: find.byKey(part),
        matching: find.textContaining(episode),
      );
      expect(named(PlayerKeys.startupView, 'S1 E2'), findsOneWidget);
      await sendFirstFrame(tester);
      expect(named(PlayerKeys.topBar, 'S1 E2'), findsOneWidget);
      expect(find.textContaining('S1 E1'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Holds `profileKnown: profile != null` in `build`, and the controls' look at
  // the volume once the device turns out to be one that has its own.
  testWidgets(
    'a player opened before its device is known offers no padlock until that '
    'is a phone',
    variant: texturePlatform,
    (tester) async {
      final device = Completer<DeviceProfile>();
      await pumpPlayer(
        tester,
        overrides: [deviceProfileProvider.overrideWith((_) => device.future)],
      );
      await sendFirstFrame(tester);
      final padlock = playerButton(PlayerStop.lock);
      expect(find.byKey(PlayerKeys.topBar), findsOneWidget);
      expect(padlock, findsNothing);
      expect(film.deviceCalls, isEmpty);

      device.complete(const DeviceProfile());
      await tester.pump();
      await tester.pump();
      expect(padlock, findsOneWidget);
      expect(
        film.deviceCalls.map((c) => c.method),
        contains('getSystemVolume'),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Each holds what one place that gives a source up calls the reason. The
  // others are held where their failure is made: `loggedFailures()` in
  // screen_detection_test.dart and screen_recovery_test.dart.
  group('a source given up for', () {
    // Widevine is given to an engine that can play it:
    // `neutral_delivery_test.dart`.
    testWidgets('its playready protection says so', variant: texturePlatform, (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await pumpPlayer(
        tester,
        preloadedStreams: const [
          StreamResult(
            url: 'https://cdn.test/film.mpd',
            source: 'A',
            licenseUrl: 'https://licence.test/playready',
          ),
        ],
      );
      expect(loggedFailures(), ['unplayable: DRM']);
      expect(find.textContaining(l10n.playerDrmPlayReady), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'a torrent that could not be prepared says so',
      variant: texturePlatform,
      (tester) async {
        final torrents = _Torrents()
          ..address = null
          ..ready.complete();
        await pumpPlayer(
          tester,
          preloadedStreams: const [
            StreamResult(
              url: 'magnet:?xt=urn:btih:08ada5a7a6183aae1e09d831df6748d566095a10',
              source: 'Torrent',
            ),
          ],
          overrides: [torrentServiceProvider.overrideWithValue(torrents)],
        );
        expect(loggedFailures(), ['unplayable: torrent could not be prepared']);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'an address nothing can open says so',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          preloadedStreams: const [StreamResult(url: 'film', source: 'A')],
        );
        expect(loggedFailures(), [
          'unplayable: source has no playable address',
        ]);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'the network, when that was away as the film stood still',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          preloadedStreams: const [
            StreamResult(url: 'https://cdn.test/film.mp4', source: 'A'),
          ],
        );
        await sendFirstFrame(tester);
        await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
        await sendConnectivity(tester, ['none']);
        await tester.pump(const Duration(seconds: 12));
        await sendConnectivity(tester, ['wifi']);
        await tester.pump();
        expect(loggedFailures(), ['stalled: the network dropped']);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
