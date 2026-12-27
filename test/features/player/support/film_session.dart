/// A film that plays in a session of its own, with no screen: for what draws the
/// controls, and for the controls without anything drawn.
library;

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/torrent_service.dart'
    show TorrentService;
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/data/player_brightness.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/data/torrent_service_provider.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart'
    show SideCarFetch;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/skip/data/intro_db_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../../../support/memory_preferences.dart';
import '../vlc_screen_harness.dart';
import 'fake_system_volume.dart';
import 'neutral_player_harness.dart';
import 'ready_torrents.dart';
import 'recording_player_system.dart';

final firstEpisode = Episode(
  name: 'Whiteout',
  url: 'https://site.test/e1',
  season: 1,
  episode: 1,
);
final secondEpisode = Episode(
  name: 'The Hollow',
  url: 'https://site.test/e2',
  season: 1,
  episode: 2,
);
final series = _seriesOf('Remote');
MultimediaItem _seriesOf(String provider) => MultimediaItem(
  title: 'Hollow Peak',
  url: 'https://site.test/series',
  posterUrl: '',
  provider: provider,
  contentType: MultimediaContentType.series,
  episodes: [firstEpisode, secondEpisode],
);

/// [title] as a series that IntroDB is asked about: it has an IMDb id, and it is TMDB's,
/// so that nobody can take it for one for adults.
MultimediaItem knownToIntroDb(MultimediaItem title) => title.copyWith(
  url: 'tmdb:tv:209867',
  source: kTmdbItemSource,
  imdbId: 'tt1234567',
);

class _Segments extends IntroDbService {
  _Segments(this.segments) : super(Dio());
  final List<SkipSegment> segments;

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    required int season,
    required int episode,
    int? duration,
  }) async => segments;
}

/// Preferences with IntroDB on, which gives the bands of an episode.
final class SkipsOn extends MemoryPreferences {
  SkipsOn() : super({'introdb_integration_enabled': true});
}

class _Torrents extends ReadyTorrents {
  _Torrents(this.said);
  final TorrentStatus? Function() said;

  @override
  Future<TorrentStatus?> getCurrentStatus() async => said();
}

/// What stands round a film for what can be skipped in it and for its torrent,
/// which says [torrent] whenever it is asked, unless it is one of [torrents].
List<Override> aroundFilm({
  required MemoryPreferences stored,
  required List<SkipSegment> segments,
  required TorrentStatus? Function() torrent,
  TorrentService? torrents,
}) => [
  preferencesProvider.overrideWithValue(stored),
  torrentServiceProvider.overrideWithValue(torrents ?? _Torrents(torrent)),
  introDbServiceProvider.overrideWithValue(_Segments(segments)),
];

class QuietBrightness implements PlayerBrightness {
  @override
  Future<double?> read() async => 0.5;
  @override
  void set(double level) {}
  @override
  void reset() {}
}

/// The session, and what stands round it.
class FilmSession implements PlayerSessionHost {
  FilmSession(
    this.form, {
    this.episode,
    this.provider = 'Remote',
    this.segments = const [],
    this.settings = const PlayerSettings(),
    this.links = const [
      StreamResult(url: 'https://site.test/a.mp4', source: 'One'),
      StreamResult(url: 'https://site.test/b.mp4', source: 'Two'),
    ],
    this.torrents,
    this.served,
    this.overrides = const [],
    MemoryPreferences? stored,
    EngineCapabilities capabilities = FakePlayerEngine.everything,
  }) : stored = stored ?? SkipsOn(),
       engine = FakePlayerEngine(capabilities: capabilities);

  final PlayerFormFactor form;
  final Episode? episode;

  /// Where the series' links come from. The address of 'Remote' plays itself.
  final String provider;
  final List<SkipSegment> segments;
  final PlayerSettings settings;
  final List<StreamResult> links;

  /// The torrent server, in place of the one that says [torrent].
  final TorrentService? torrents;

  /// The subtitle files there are, in place of one of a single line each.
  final SideCarFetch? served;

  /// What else a test brings of its own.
  final List<Override> overrides;
  final FakePlayerEngine engine;
  final system = RecordingPlayerSystem();
  final volume = FakeSystemVolume();

  /// What is stored: every setting as it comes, and IntroDB on.
  final MemoryPreferences stored;

  late final ProviderContainer container;
  late final PlayerSession session;
  late final ui = PlayerUiController(
    isPlaying: () => session.playback.value.isPlaying,
    isWaiting: () => session.playback.value.isWaiting,
  );
  final asked = <String>[];

  /// The toasts, whole.
  final toasts = <PlayerNotice>[];

  /// What the engine was told up to the first picture.
  final started = <String>[];

  /// What the torrent server says, once [seeds] has been called.
  TorrentStatus? torrent;

  /// The film comes from a torrent from now on.
  Future<void> seeds(WidgetTester tester, TorrentStatus status) async {
    torrent = status;
    session.torrent.start();
    await tester.pump(session.torrent.every);
    await settle(tester);
  }

  bool get isTv => form == PlayerFormFactor.tv;
  bool get isDesktop => form == PlayerFormFactor.desktop;

  List<String> callsOf(String what) => [
    for (final call in engine.calls)
      if (call.startsWith('$what:')) call.substring(what.length + 1),
  ];
  List<String> get seeks => callsOf('seek');
  List<String> get rates => callsOf('rate');

  @override
  void clearLock() => ui.clearLock();
  @override
  void showToast(PlayerNotice notice) {
    asked.add('${notice.runtimeType}');
    toasts.add(notice);
  }

  @override
  void leaveQuietly() => asked.add('leave');
  @override
  void showControls() => ui.chrome.poke();

  /// Makes the session, which plays nothing yet.
  void make() {
    debugMonotonicMicros = 0;
    addTearDown(() => debugMonotonicMicros = null);
    final profile = DeviceProfile(isTv: isTv, isDesktopOS: isDesktop);
    container = ProviderContainer(
      overrides: playerOverrides(
        [
          playerEngineBuilderProvider.overrideWithValue(() => engine),
          sideCarFetchProvider.overrideWithValue(
            served ??
                (url, headers) async =>
                    url.isScheme('gone') ? null : servedSubtitle(url, headers),
          ),
          ...aroundFilm(
            stored: stored,
            segments: segments,
            torrent: () => torrent,
            torrents: torrents,
          ),
          ...overrides,
        ],
        profile: profile,
        settings: settings,
      ),
    );
    final played = episode;
    session = PlayerSession(
      args: PlayerSessionArgs(
        item: played == null
            ? MultimediaItem(
                title: 'Harbour Lights',
                url: 'https://site.test/film',
                posterUrl: '',
                provider: 'Remote',
              )
            : segments.isEmpty
            ? _seriesOf(provider)
            : knownToIntroDb(_seriesOf(provider)),
        episode: played,
        videoUrl: played?.url ?? 'https://site.test/film',
        moreEpisodes: false,
        preloadedStreams: links,
      ),
      read: container.read,
      host: this,
      system: system,
    );
    session.onDevice(
      PlayerCapabilities.resolve(
        platform: isDesktop ? TargetPlatform.windows : TargetPlatform.android,
        form: form,
        obeysOrientationRequests: true,
      ),
    );
  }

  /// Plays, up to the first picture, which is that at [from].
  Future<void> play(
    WidgetTester tester, {
    Duration from = const Duration(milliseconds: 1500),
  }) async {
    container.listen(playerSettingsProvider, (_, next) {
      if (next.asData?.value case final settings?) {
        session.onPlayerSettings(settings);
      }
    });
    session.start();
    await settle(tester);
    await report(tester, engine, position: from);
    await settle(tester);
    started.addAll(engine.calls);
    engine.calls.clear();
  }

  /// After whatever draws it.
  Future<void> dispose(WidgetTester tester) async {
    session.dispose();
    ui.dispose();
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  }
}
