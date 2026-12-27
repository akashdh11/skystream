/// The QoE suite (spec section 7.2): plays `tool/qoe`'s media through the
/// real player screen, on the scenario server's link, and prints one
/// `QOE {json}` line per scenario for `tool/qoe/report.py`.
///
/// ```
/// flutter test integration_test/player/qoe_test.dart -d DEVICE \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --no-uninstall \
///   --dart-define=QOE_E2E=true --dart-define=QOE_HOST=127.0.0.1 \
///   [--dart-define=QOE_PORT=18081] [--dart-define=QOE_PORT2=18082] \
///   [--dart-define=QOE_ONLY=a,b] [--dart-define=QOE_SKIP=a,b] \
///   [--dart-define=QOE_SILENT=true]
/// ```
///
/// `tool/qoe/README.md` has each platform's server address, and the profile
/// run the start-up scenarios are judged on. The preview flavor and
/// `--no-uninstall` keep a device's production app safe; Windows and Linux take
/// the channel define without `--flavor` (`tool/qoe/run.sh` passes all three).
// The printed lines are the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_torrent_server/flutter_torrent_server.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, SkyStreamPluginSource;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show
        EngineCapabilities,
        MediaType,
        ProxyReason,
        RemoteSource,
        SkyPlayerPlatform,
        TrackInfo,
        TrackRef,
        TrackType,
        VideoSelection;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:sky_player_mpv/testing.dart' show MpvWithLog, withScreen;
import 'package:skystream/common/background/network_is_metered_provider.dart'
    show networkIsMeteredProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/app_stream_addresses.dart'
    show AppStreamAddresses;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamRuntimeProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/local_proxy_provider.dart'
    show localProxyProvider;
import 'package:skystream/core/network/link_probe_service.dart'
    show HlsVariant, dashVideoSetsOf, hlsVariantsOf, resolutionLabelFor;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';
import 'package:skystream/core/services/torrent_service.dart';
import 'package:skystream/features/player/application/engine_report_tap.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_notice.dart'
    show ReconnectingNotice, WaitingForNetworkNotice;
import 'package:skystream/features/player/application/player_session.dart'
    show PlayerSessionEpisodes;
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/data/registry/base_provider.dart'
    show SkyStreamProvider;
import 'package:skystream/features/player/domain/hls_quality.dart';
import 'package:skystream/features/player/domain/live_window.dart';
import 'package:skystream/features/player/domain/media_options.dart';
import 'package:skystream/features/player/domain/network_buffer.dart'
    show kNetworkBufferChoicesMb;
import 'package:skystream/features/player/domain/next_episode_time.dart';
import 'package:skystream/features/player/domain/playback_value.dart'
    show PlaybackPhase;
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/written_uri.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreenTestHooks, PlayerScreen;
import 'package:skystream/features/player/presentation/screen/seek_bar.dart'
    show SeekBar;
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart'
    show EndedPrompt;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/player/presentation/view_models/player_tracks.dart'
    show trackTitles;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettingsNotifier, playerSettingsProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:window_manager/window_manager.dart';

import '../../test/features/player/support/panel_finders.dart';
import '../cloudstream/support.dart';
import '../support/film_binding.dart';
import '../support/player_controls.dart';
import '../support/synthetic_extensions.dart' show SyntheticExtensions;
import 'qoe_http.dart';
import 'qoe_measures.dart';
import 'smoke_links.dart';
import 'smoke_sources.dart';

part 'qoe_engine_rows.dart';
part 'qoe_host_rows.dart';
part 'qoe_proxy_rows.dart';

const _run = bool.fromEnvironment('QOE_E2E');
const _host = String.fromEnvironment('QOE_HOST', defaultValue: '127.0.0.1');
const _port = int.fromEnvironment('QOE_PORT', defaultValue: 18081);

/// The second scenario server: the two-source rows' other host, which
/// `run.sh` starts beside the first.
const _port2 = int.fromEnvironment('QOE_PORT2', defaultValue: 18082);

/// The rows to run ([scenarioSelected]). `ask` in the define has the scenario
/// server say them, and those to leave out, so that one app built beforehand
/// runs any of them (`run.sh --app`).
String _only = const String.fromEnvironment('QOE_ONLY');

/// Whether the scenario server names the rows: the app then runs alone.
bool _asked = false;

/// Rows to leave out, named as `QOE_ONLY` names them: each memory row runs in
/// a process of its own, so the main run skips both (research A 2.4).
String _skipNames = const String.fromEnvironment('QOE_SKIP');

/// The scenario server's TLS 1.3-only port (P2 Part 1's `tls13-only`), 0
/// when the run serves none, and where the run's test CA is trusted:
/// `simulator` (the iOS simulator's keychain), `vm` (the VM's own store) or
/// `none` (macOS, the phone and the TV, whose stores are the owner's).
const _tlsPort = int.fromEnvironment('QOE_TLS_PORT');
const _tlsTrust = String.fromEnvironment('QOE_TLS_TRUST', defaultValue: 'none');

/// That CA, in base64, where the device doesn't trust it: Dart's own TLS can be
/// told to, for this app alone. Empty where nobody needs it.
const _tlsCa = String.fromEnvironment('QOE_TLS_CA');

/// Shows the bars after a seek row's back seek and prints the seek bar as a
/// PNG (P2 Part 2, Task 19's device check: the bar's bands).
const _shot = bool.fromEnvironment('QOE_SHOT');

/// Plays without sound, for a run on a Mac somebody sits at: the player runs
/// as ever, its volume at 0 from the moment it takes one.
const _silent = bool.fromEnvironment('QOE_SILENT');

/// The player's picture, whether or not it is on stage yet: the screen builds
/// it before the first picture.
final _player = find.byKey(PlayerKeys.video, skipOffstage: false);

/// What the open player's screen plays through.
PlaybackNotifier _playbackOf(WidgetTester tester) => (tester.state(
  // For its first frame a new page is off stage.
  find.byType(PlayerScreen, skipOffstage: false),
) as PlayerScreenTestHooks).debugPlayback;

/// Every scenario plays its own address, so none resumes where an earlier
/// one left off: history is kept per address. Its media is under a path of
/// its own too (`/r/<tag>/`, served as the shared media), so none reads what a
/// player's cache kept from another (P2 Part 2, Task 21).
String _tag = 'none';

String _url(String path) => path.startsWith('_control/')
    ? 'http://$_host:$_port/$path'
    : 'http://$_filmHost:$_port/r/$_tag/$path'
          '${path.contains('?') ? '&' : '?'}qoe=$_tag';

/// The host in a film's address; see [_fromElsewhere].
String _filmHost = _host;

/// Runs [row] with its film as if it came from another device. What is on this
/// one is never read over several connections, and the simulator's and the Mac's
/// server is. This name leads there too, and the app doesn't know it. (Apple's
/// own client refuses 0.0.0.0.)
Future<T> _fromElsewhere<T>(Future<T> Function() row) async {
  if (_originIsHere) _filmHost = 'qoe.localhost';
  try {
    return await row();
  } finally {
    _filmHost = _host;
  }
}

/// The scenario server's clock minus this device's, from the last control
/// call. An emulator's or a VM's clock can be seconds off the Mac's, and the
/// live feed's program dates and the server's request times are the Mac's.
int _serverClockOffsetMs = 0;

/// The control command [cmd] on the server at [port].
Uri _controlUri(String cmd, Map<String, String> query, int port) =>
    Uri.parse('http://$_host:$port/_control/$cmd')
        .replace(queryParameters: query.isEmpty ? null : query);

/// Changes the link of the server on [port] from now on (reset, rate, stall,
/// drop, schedule, status), the live feed (live, live-stop), the device's
/// network (offline) or the device (trigger), and reads the server's clock.
/// Returns the server's answer: `epochMs` is its clock when the change took.
/// A command whose answer is lost fails the row with its name, after three
/// tries for one that changes nothing when sent twice ([sendControl]).
Future<Map<String, Object?>> _control(
  WidgetTester tester,
  String cmd, [
  Map<String, String> query = const {},
  int port = _port,
]) async {
  final answer = await tester.runAsync(
    () => sendControl(_controlUri(cmd, query, port)),
  );
  if (answer == null) {
    throw TestFailure('the scenario server did not answer $cmd');
  }
  if (answer.body['epochMs'] case final num epochMs) {
    _serverClockOffsetMs =
        epochMs.round() - (answer.sentMs + answer.backMs) ~/ 2;
  }
  return answer.body;
}

/// [cmd] at a row's end: an answer lost there must not hide the row's own
/// failure, so nothing is thrown.
Future<void> _controlAtEnd(
  WidgetTester tester,
  String cmd, [
  Map<String, String> query = const {},
]) async {
  await tester.runAsync(() => sendControl(_controlUri(cmd, query, _port)));
}

/// A text file the scenario server serves, or empty when it has none yet or
/// gave no answer in 5 s: the callers ask again.
Future<String> _fetch(WidgetTester tester, String path) async {
  final body = await tester.runAsync(
    () => fetchText(Uri.parse('http://$_host:$_port/$path')),
  );
  return body ?? '';
}

/// The paths the server was asked for since [deviceEpochMs], a time on this
/// device's clock, oldest first; none when it gave no answer in 5 s.
Future<List<String>> _requestsSince(
  WidgetTester tester,
  int deviceEpochMs,
) async {
  final rows = await tester.runAsync(
    () => fetchJson(
      Uri.parse(_url('_control/requests')).replace(
        queryParameters: {'since': '${deviceEpochMs + _serverClockOffsetMs}'},
      ),
    ),
  );
  return [
    if (rows is List)
      for (final row in rows)
        if (row is Map) '${row['path']}',
  ];
}

/// Every request the server answered since [serverEpochMs], a time on its
/// own clock, with its method, status and range; null when the server's log
/// could not be read in three tries of 10 s. One 5 s read timed out at the
/// end of a Windows outage row, and the row was scored on no requests.
Future<List<ServedRequest>?> _servedSince(
  WidgetTester tester,
  int serverEpochMs,
) async {
  for (var attempt = 0; attempt < 3; attempt += 1) {
    final rows = await tester.runAsync(() async {
      try {
        final uri = Uri.parse(_url('_control/requests'))
            .replace(queryParameters: {'since': '$serverEpochMs'});
        final response = await http
            .get(uri, headers: controlHeaders)
            .timeout(const Duration(seconds: 10));
        return jsonDecode(response.body);
      } on Object catch (error) {
        print('qoe: the server log read failed ($error)');
        return null;
      }
    });
    if (rows is List) {
      return [
        for (final row in rows)
          if (row is Map)
            (
              t: (row['t'] as num).round(),
              method: '${row['method']}',
              path: '${row['path']}',
              status: (row['status'] as num?)?.toInt() ?? 0,
              range: '${row['range'] ?? ''}',
              taken: (row['taken'] as num?)?.toDouble() ?? 1,
            ),
      ];
    }
  }
  return null;
}

/// Whether the second scenario server answers on [_port2].
Future<bool> _secondServer(WidgetTester tester) async {
  final up = await tester.runAsync(() async {
    try {
      // A time after every request, so the answer is an empty list.
      final uri = Uri.parse(
        'http://$_host:$_port2/_control/requests?since=${1 << 52}',
      );
      final response = await http
          .get(uri, headers: controlHeaders)
          .timeout(const Duration(seconds: 3));
      return response.statusCode == 200;
    } on Object {
      return false;
    }
  });
  return up ?? false;
}

/// [path] on both scenario servers: source A on the first, which a
/// two-source row cuts, and B on the second. Recovery tells hosts apart with
/// their ports, so the two are two hosts.
List<StreamResult> _twoSources(String path) => [
  StreamResult(url: _url(path), source: 'A', providerName: 'QoE'),
  StreamResult(
    url: 'http://$_host:$_port2/r/$_tag/$path?qoe=$_tag',
    source: 'B',
    providerName: 'QoE',
  ),
];

MultimediaItem _item(
  String path, {
  bool live = false,
  int? minutes,
  String provider = 'Remote',
}) => MultimediaItem(
  title: 'QoE $path',
  url: _url(path),
  posterUrl: '',
  provider: provider,
  contentType: live
      ? MultimediaContentType.livestream
      : MultimediaContentType.movie,
  duration: minutes,
);

/// One value the player published, at a time on the scenario's clock.
typedef _Sample = ({
  int t,
  PlaybackPhase state,
  int pos,
  bool stalled,
  double h,
  bool shown,
  String? audio,
  String? subtitle,
});

/// The status lines recovery shows over the picture (the app's en strings),
/// by the label its waits carry in the QoE log.
const _statusTexts = {
  'reconnecting': 'Reconnecting…',
  'waitingForNetwork': 'Waiting for network…',
};

/// Every value the player publishes, with the time since the scenario began,
/// and the process's peak memory.
class _Trace {
  _Trace(this.playback)
    : engine = playback.capabilities.name,
      clock = Stopwatch()..start(),
      startEpochMs = DateTime.now().millisecondsSinceEpoch,
      rssAtOpen = ProcessInfo.currentRss {
    playback.addListener(_onValue);
    _rss = Timer.periodic(const Duration(seconds: 1), (_) {
      final rss = ProcessInfo.currentRss;
      if (rss > maxRss) maxRss = rss;
    });
  }

  final PlaybackNotifier playback;

  /// The engine's name, for the row's line.
  final String engine;
  final Stopwatch clock;

  /// This device's clock when [clock] started: the trace's time 0.
  final int startEpochMs;

  /// Resident memory when the player appeared, before its buffer filled.
  final int rssAtOpen;
  final samples = <_Sample>[];
  int maxRss = 0;
  Timer? _rss;
  int startupViews = 0;

  /// When the start-up view was last up, on [clock].
  int? lastStartupViewAt;

  /// Every raw report of the engine, through [debugEngineReportTap]: what a
  /// seek's resume is read from (research A 2.2).
  final reports = <NativeReport>[];

  /// The engine's count of the pictures it has shown, read once a second after
  /// [watchPictures]: what tells a moving picture from a frozen one.
  final pictures = <PictureSample>[];

  /// `position` once the position had to stand in for that count, on an engine
  /// that has none.
  String? pictureProof;

  /// The status lines seen over the picture, by label ([_statusTexts]).
  final statuses = <({int t, String label})>[];
  Timer? _pictureTimer;
  bool _readingPictures = false;

  /// Whether the engine has ever said how many pictures it has shown.
  bool _countsPictures = false;

  void _onValue() {
    final v = playback.value;
    samples.add((
      t: clock.elapsedMilliseconds,
      state: v.phase,
      pos: v.position.inMilliseconds,
      stalled: v.stalled,
      h: v.videoSize?.height ?? 0,
      shown: pictureShown,
      audio: v.activeAudioId,
      subtitle: v.activeTextId,
    ));
  }

  /// Whether a moving picture is up. The engine says so, and may know the size
  /// and the position before.
  bool get pictureShown {
    final v = playback.value;
    return v.videoSize != null && v.position > Duration.zero && v.pictured;
  }

  void onReport(EngineReport report) => reports.add((
    t: clock.elapsedMilliseconds,
    state: report.state,
    pos: report.positionMs,
  ));

  /// Starts reading [pictures] once a second. Only the outage rows
  /// ask: everything else measures what it always did.
  void watchPictures() {
    _pictureTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_readPicture()),
    );
  }

  /// One reading, skipped while the last is still out: a platform thread
  /// busy with a reopen answers late, and readings must not pile up.
  Future<void> _readPicture() async {
    if (_readingPictures) return;
    _readingPictures = true;
    try {
      final counted = playback.capabilities.stats
          ? (await playback.engine.stats()).renderedFrames
          : null;
      // An engine can have numbers and yet count no pictures. One that has
      // counted before says nothing this once: its count and a position don't
      // go into one list.
      if (counted != null) {
        _countsPictures = true;
      } else if (_countsPictures) {
        return;
      } else {
        pictureProof = 'position';
      }
      pictures.add((
        t: clock.elapsedMilliseconds,
        pos: playback.value.position.inMilliseconds,
        decoded:
            counted ??
            standInCount(
              pictures,
              moving: playback.value.moving,
              pos: playback.value.position.inMilliseconds,
            ),
      ));
    } on Object {
      // A player detached or gone between readings: none this second.
    } finally {
      _readingPictures = false;
    }
  }

  void dispose() {
    playback.removeListener(_onValue);
    _rss?.cancel();
    _pictureTimer?.cancel();
  }

  int get now => clock.elapsedMilliseconds;

  /// The active audio or subtitle track id at each published value.
  List<({int t, String? id})> trackIds({required bool audio}) => [
    for (final x in samples) (t: x.t, id: audio ? x.audio : x.subtitle),
  ];

  /// What the player published, for the measures.
  List<PlayerSample> get published => [
    for (final x in samples)
      (t: x.t, state: x.state.name, pos: x.pos, stalled: x.stalled),
  ];

  /// First time after [from] the position reached [target] and kept moving:
  /// within 1.5 s of it, or up to [early] ms before it (an HLS seek lands on
  /// a segment boundary, up to a segment early).
  int? resumedAt(
    int from,
    int target, {
    int until = 1 << 30,
    int early = 1500,
  }) => landing(from, target, until: until, early: early)?.$1;

  /// When and where a seek to [target] began to play, by the engine's reports:
  /// a seek shows the target at once ([engineResume]).
  (int, int)? landing(
    int from,
    int target, {
    int until = 1 << 30,
    int early = 1500,
  }) {
    final resumed = heard(
      from,
      target,
      segmentMs: early,
      watchMs: until - from,
    );
    return resumed == null
        ? null
        : (resumed.resumeMs, target + resumed.landedOffMs);
  }

  /// The same as [engineResume] has it: the time, and how far off it landed.
  ({int resumeMs, int landedOffMs})? heard(
    int from,
    int target, {
    required int segmentMs,
    int watchMs = 15000,
  }) => engineResume(
    reports,
    seekAt: from,
    target: target,
    early: segmentMs,
    watchMs: watchMs,
    now: now,
  );

  /// Stalls in a stretch: the stall flag's rising edges and their total length.
  ({int count, int ms}) stalls({int from = 0, int? until}) {
    final intervals = stallIntervals(
      published,
      from: from,
      until: until,
      now: now,
    );
    return (
      count: intervals.length,
      ms: intervals.fold(0, (sum, x) => sum + x.ms),
    );
  }

  /// The same stretch as a viewer saw it (research A 2.3): the stalls of
  /// 250 ms or more and their time, the shorter flashes, and the first 20
  /// stretches as `[start, ms]`, so the report can count them again.
  Map<String, Object?> stallFields({int from = 0, int? until}) {
    final intervals = stallIntervals(
      published,
      from: from,
      until: until,
      now: now,
    );
    final seen = visibleStalls(intervals);
    return {
      'visibleStalls': seen.count,
      'visibleStalledMs': seen.ms,
      'flashes': seen.flashes,
      'stallIntervals': [
        for (final x in intervals.take(20)) [x.start, x.ms],
      ],
    };
  }

  /// The waits a viewer sees from [from] until now, each until the next picture
  /// is there, also where the film was opened again for it ([waitsForPicture]).
  ({int count, int ms, int flashes}) waits({required int from}) =>
      visibleStalls(
        waitsForPicture(
          stallIntervals(published, from: from, now: now),
          _timedEvents(this),
          from: from,
          now: now,
        ),
      );

  /// Whether the session ended or failed after [from], and the states it
  /// passed through, in order.
  ({bool endedOrError, List<String> states}) statesAfter(int from) {
    final states = <String>[];
    var ended = false;
    for (final x in samples.where((x) => x.t >= from)) {
      if (x.state == PlaybackPhase.ended || x.state == PlaybackPhase.error) {
        ended = true;
      }
      if (states.isEmpty || states.last != x.state.name) {
        states.add(x.state.name);
      }
    }
    return (endedOrError: ended, states: states);
  }
}

int _pushEpochMs = 0;
int _firstPosMs = 0;

/// Whether the open just measured was live: its first report is its place in
/// the window, so its start gets no correction from motion.
bool _openedLive = false;

/// The trace of the open just measured, for the fields every row reports.
_Trace? _lastTrace;

/// The engine that played the row, or without a player the one that would have.
String _engineName() =>
    _lastTrace?.engine ?? SkyPlayerPlatform.capabilities?.name ?? 'unnamed';

/// Opens [path] as a viewer would, through the player route, and returns what
/// it plays through, its trace, and the time from the push to a moving picture.
/// [sources] is a list of links handed in, as a sheet hands in the ones it
/// gathered.
Future<(PlaybackNotifier, _Trace, int)> _open(
  WidgetTester tester,
  String path, {
  bool live = false,
  int? minutes,
  List<StreamResult>? sources,
  MultimediaItem? series,
  Duration? start,
  Duration timeout = const Duration(minutes: 2),
  void Function()? whileOpening,
}) async {
  final clock = Stopwatch()..start();
  _pushEpochMs = DateTime.now().millisecondsSinceEpoch;
  // A row whose open fails reports no first position, not the last row's, nor
  // the trace of the open before.
  _firstPosMs = 0;
  _lastTrace = null;
  _openedLive = live;
  _lastLeaveBlockMs = null;
  // A `Remote` item is a direct link, and plays only itself: a list handed
  // in plays for an item of any other provider. Of a [series] it is the first
  // episode's.
  final item =
      series ??
      _item(
        path,
        live: live,
        minutes: minutes,
        provider: sources == null ? 'Remote' : 'QoE',
      );
  final episode = series?.episodes?.first;
  unawaited(
    ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
          listen: false,
        )
        .read(appNavigatorProvider)
        .openPlayer(
          PlayerLaunch(
            item: item,
            videoUrl: episode?.url ?? item.url,
            episode: episode,
            preloadedStreams: sources,
            start: start == null ? null : LaunchStart(start),
          ),
        ),
  );
  await waitFor(tester, _player, timeout: const Duration(minutes: 1));
  final playback = _playbackOf(tester);
  final traceAt = clock.elapsedMilliseconds;
  final trace = _Trace(playback);
  _lastTrace = trace;
  if (_silent) unawaited(playback.engine.setVolume(0));
  await pumpUntil(
    tester,
    () {
      whileOpening?.call();
      return trace.pictureShown;
    },
    what: 'a moving picture',
    timeout: timeout,
  );
  _firstPosMs = playback.value.position.inMilliseconds;
  // When the player published it, not when the poll noticed.
  final moving = trace.samples.where((x) => x.shown).firstOrNull;
  return (
    playback,
    trace,
    moving == null ? clock.elapsedMilliseconds : traceAt + moving.t,
  );
}

/// The longest the Dart event loop went without running a timer during the
/// last [_leave] since the last open; null before one.
int? _lastLeaveBlockMs;

/// The running row's app's providers, for a row that reads one (the TV's
/// device profile).
ProviderContainer? _container;

/// Backs out of the player as Back does, and returns how long that took, to
/// tens of ms: the player is looked for at every frame, not every 500 ms
/// (research A 3.12).
Future<int> _leave(WidgetTester tester) async {
  final clock = Stopwatch()..start();
  var last = 0, maxGap = 0;
  final ticker = Timer.periodic(const Duration(milliseconds: 8), (_) {
    final now = clock.elapsedMilliseconds;
    if (now - last > maxGap) maxGap = now - last;
    last = now;
  });
  Future<void> frame() => pumpFor(
    tester,
    const Duration(milliseconds: 16),
    step: const Duration(milliseconds: 16),
  );
  // The first Back can be spent putting the bars or a panel away: a player
  // whose route is still on the navigator half a second after a Back gets
  // another, and one that has popped gets none (routeTakesBack).
  for (var i = 0; i < 3 && routeTakesBack(_player); i++) {
    await tester.binding.handlePopRoute();
    final next = clock.elapsedMilliseconds + 500;
    while (routeTakesBack(_player) && clock.elapsedMilliseconds < next) {
      await frame();
    }
  }
  // Popped: the leave ends when the player is gone, without another Back.
  final gone = clock.elapsedMilliseconds + 5000;
  while (_player.evaluate().isNotEmpty && clock.elapsedMilliseconds < gone) {
    await frame();
  }
  ticker.cancel();
  _lastLeaveBlockMs = maxGap;
  return clock.elapsedMilliseconds;
}

/// Plays on for [d], or until [until] holds, counting the 250 ms ticks the
/// start-up view was up, and noting each tick a status line showed over the
/// picture or on that view, behind which an engine may reopen.
Future<void> _watch(
  WidgetTester tester,
  _Trace trace,
  Duration d, {
  bool Function()? until,
}) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await pumpFor(tester, const Duration(milliseconds: 250));
    if (until != null && until()) return;
    if (find.byKey(PlayerKeys.startupView).evaluate().isNotEmpty) {
      trace.startupViews++;
      trace.lastStartupViewAt = trace.now;
    }
    if (filmHasItsWindow) {
      if (_lineOverTheFilm(tester) case final label?) {
        trace.statuses.add((t: trace.now, label: label));
      }
      continue;
    }
    for (final MapEntry(key: label, value: text) in _statusTexts.entries) {
      if (find.text(text).evaluate().isNotEmpty) {
        trace.statuses.add((t: trace.now, label: label));
      }
    }
  }
}

/// The label of the status line that mpv's window shows: it is no widget there.
String? _lineOverTheFilm(WidgetTester tester) {
  final screen = find.byType(PlayerScreen);
  if (screen.evaluate().isEmpty) return null;
  final hooks = tester.state(screen) as PlayerScreenTestHooks;
  final view = hooks.debugSession.viewState.value;
  if (view.ended != null) return null;
  return switch (view.notice) {
    ReconnectingNotice() => 'reconnecting',
    WaitingForNetworkNotice() => 'waitingForNetwork',
    _ => null,
  };
}

/// What the screen's QoE log recorded for the open just measured: the
/// start-up split (spec 1.8) and the buffer it chose (spec 1.2).
Map<String, Object?> _qoeFields() {
  final events = QoeLog.latest?.events ?? const <QoeEvent>[];
  final first = events
      .where((e) => e.kind == QoeEventKind.firstFrame)
      .firstOrNull;
  final buffer = events.where((e) => e.kind == QoeEventKind.buffer).lastOrNull;
  return {
    if (first != null) 'appMs': first.fields['appMs'],
    if (first != null) 'engineMs': first.fields['engineMs'],
    if (buffer != null) 'buffer': buffer.fields,
  };
}

/// The buffer the screen planned for the open just measured (spec 1.2), as
/// the memory and smoke rows report it: the QoE log's last `buffer` event.
Map<String, Object?>? _plan() {
  final buffer = (QoeLog.latest?.events ?? const <QoeEvent>[])
      .where((e) => e.kind == QoeEventKind.buffer)
      .lastOrNull;
  if (buffer == null) return null;
  return {
    for (final key in const ['ringMb', 'capMb', 'bitrateFrom', 'freeMb'])
      key: buffer.fields[key],
  };
}

/// Prints [name]'s line: what every row reports, then [fields], which win.
/// Every row gets the server's clock offset, its start counted from motion
/// (VOD; research A 2.1), the longest the UI stopped when it left, and its
/// stalls as a viewer saw them over the whole open; a row that counts its
/// stalls over a stretch passes its own.
void _report(String name, Map<String, Object?> fields) =>
    _line(asciiJson(_rowOf(name, fields)));

/// What the row [name] reports: [fields], and what every row does of the film
/// that was opened last.
Map<String, Object?> _rowOf(String name, Map<String, Object?> fields) {
  final ttff = fields['ttffMs'];
  final firstOpen = (QoeLog.latest?.events ?? const <QoeEvent>[])
      .where((e) => e.kind == QoeEventKind.open)
      .firstOrNull;
  final startAt = firstOpen?.fields['startAtMs'];
  final common = <String, Object?>{
    'scenario': name,
    'platform': Platform.operatingSystem,
    'engine': _engineName(),
    // What a moving picture was judged by, when not by the engine's count.
    'picture': ?_lastTrace?.pictureProof,
    // It reads the film a second time then, for the pictures over the seek bar.
    'hasSeekPictures': ?_lastTrace?.playback.capabilities.seekPreviews,
    'tag': _tag,
    'pushEpochMs': _pushEpochMs,
    'firstPosMs': _firstPosMs,
    'serverOffsetMs': _serverClockOffsetMs,
    ..._qoeFields(),
    'startMs': motionStartMs(
      ttffMs: ttff is int ? ttff : null,
      firstPosMs: _firstPosMs,
      startAtMs: startAt is int ? startAt : 0,
      live: _openedLive,
    ),
    'leaveBlockMs': ?_lastLeaveBlockMs,
    ...?_lastTrace?.stallFields(),
  };
  return {...common, ...fields};
}

/// Prints a row. Where nothing drives the app, Android's own log is all there
/// is of it, and that drops what a line has past its first thousand signs: such
/// a row comes in pieces as well, which `report.py` puts together.
void _line(String row) {
  print('QOE $row');
  if (!_asked || !Platform.isAndroid || row.length < _kPiece) return;
  final count = (row.length / _kPiece).ceil();
  for (var i = 0; i < count; i++) {
    final end = min((i + 1) * _kPiece, row.length);
    print('QOE-PART ${i + 1}/$count|${row.substring(i * _kPiece, end)}|');
  }
}

const int _kPiece = 800;

/// A row this run can't take, and why, for the report's table.
void _skip(String name, String why) => print(
  'QOE ${asciiJson({'scenario': name, 'platform': Platform.operatingSystem, 'engine': _engineName(), 'skipped': why})}',
);

/// The screen's QoE log, on [trace]'s clock. The log starts with the screen,
/// a frame or two after the push, so its events are placed up to that much
/// early.
List<TimedEvent> _timedEvents(_Trace trace) => [
  for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
    (
      kind: e.kind.name,
      t: _pushEpochMs + e.atMs - trace.startEpochMs,
      fields: e.fields,
    ),
];

/// The screen's events over a row, timed from its open, for what the row's
/// numbers alone can't say (P2 Part 2, Task 8): the first [cap].
void _printEvents(String name, _Trace trace, {int cap = 120}) => print(
  'qoe_events: $name ${[for (final e in _timedEvents(trace)) '${e.t}:${e.kind}${e.fields}'].take(cap).join(' | ')}',
);

/// The player's states from a second before [cut], each with the position,
/// and recovery's events: what a row's numbers alone can't say (P1 Part 3's
/// Windows round needed both).
void _printAfterCut(
  String name,
  _Trace trace,
  List<TimedEvent> events,
  int cut,
) {
  final changes = <String>[];
  String? lastState;
  for (final x in trace.samples) {
    if (x.t < cut - 1000) continue;
    if (x.state.name == lastState) continue;
    lastState = x.state.name;
    changes.add('${x.t - cut}:${x.state.name}@${x.pos}');
  }
  print('qoe_states: $name ${changes.take(80).join(' ')}');
  print(
    'qoe_events: $name ${[for (final e in events)
      if (e.t >= cut - 1000) '${e.t - cut}:${e.kind}${e.fields}'].take(40).join(' | ')}',
  );
}

/// What a memory row reads at its end (P2 Part 2, Task 8): what recovery did
/// and, on iOS, the footprint the OS's limit counts.
Future<Map<String, Object?>> _memoryEnd(_Trace trace) async {
  return <String, Object?>{
    'reopens': recoveryOf(_timedEvents(trace), cut: 0)['reopens'],
    'physFootprintMb': ?(await readDeviceMemory()).physFootprintMb,
  };
}

/// The start of every request path of [path]'s media: its folder for HLS
/// (`/hls/`), the file itself otherwise.
String _mediaPrefix(String path) =>
    path.contains('/') ? '/${path.split('/').first}/' : '/$path';

/// An outage row (spec 7.2): plays [path] on a 30 Mbit/s link, cuts it with
/// the control command [cmd] for [secs] ([query] says more), watches
/// [after], and reports what the viewer saw and what recovery did, for
/// `report.py`'s `outage()`.
///
/// - [live] plays a live HLS feed started for the row.
/// - [twoSources] hands in the media on both servers, and the cut is A's.
/// - [endOutageWhen] ends the outage early, once the QoE events since the
///   cut satisfy it. The row then reports the outage as long as it was.
/// - A [cmd] of `trigger` has the scenario server run a real-life trigger on
///   the device as the cut (research B 3.3): the row reports its steps and
///   the player around it as well, the outage counts from the server's own
///   drop where the trigger makes one, and a return the device never made
///   fails the row once its line is out.
/// - [kbps] is the link's rate.
///
/// HLS is cut 12 s after its picture moved, past the video-health verdict
/// (9–11 s after the first picture): a step-down there, which the emulators'
/// decoders bring on, is over before the cut, so the row measures the
/// recovery and not the decoder. A file is cut after 8 s, as before: nothing
/// reopens it at the verdict, and each second more on this link adds about
/// 6 s of film to its read-ahead, past the window's end on a 20 s drop.
Future<void> _outage(
  WidgetTester tester,
  String name,
  String path, {
  required String cmd,
  required int secs,
  Map<String, String> query = const {},
  Duration after = const Duration(seconds: 75),
  bool live = false,
  bool twoSources = false,
  String kbps = '30000',
}) async {
  if (twoSources && !await _secondServer(tester)) {
    _skip(name, 'no second server on port $_port2 (run.sh starts one)');
    return;
  }
  final adaptive = path.endsWith('.m3u8');
  await _control(tester, 'reset', {'kbps': kbps});
  if (twoSources) await _control(tester, 'reset', {'kbps': '30000'}, _port2);
  if (live) await _startLiveFeed(tester, 'hls', 6);
  final (playback, trace, ttff) = await _open(
    tester,
    path,
    live: live,
    sources: twoSources ? _twoSources(path) : null,
  );
  trace.watchPictures();
  await _watch(tester, trace, Duration(seconds: adaptive ? 12 : 8));
  // A step-down still opening at the cut froze the TV's picture past its
  // limit once (research A 6.2): it is waited out first, 10 s at most.
  if (stepDownPending(_timedEvents(trace))) {
    await _watch(
      tester,
      trace,
      const Duration(seconds: 10),
      until: () => !stepDownPending(_timedEvents(trace)),
    );
  }
  final cut = trace.now;
  final endAt = cut + after.inMilliseconds;
  final viewsBefore = trace.startupViews;
  final cutAnswer = await _control(tester, cmd, {'secs': '$secs', ...query});
  if (cutAnswer['ok'] == false) {
    await _leave(tester);
    trace.dispose();
    _skip(name, '${cutAnswer['why']}');
    return;
  }
  int epochOf(Map<String, Object?> answer) =>
      ((answer['epochMs'] as num?) ?? 0).round();
  // The offline mode takes the device off its network a moment after it
  // answers, so that its answer gets through first.
  var outageStart =
      epochOf(cutAnswer) + ((cutAnswer['delayMs'] as num?) ?? 0).round();
  // A trigger as the cut: the server's log says what the device did.
  final triggerName = cmd == 'trigger' ? query['name'] : null;
  var outageMs = secs * 1000;
  if (trace.now < endAt) {
    await _watch(tester, trace, Duration(milliseconds: endAt - trace.now));
  }
  final end = trace.now;
  final s = trace.stalls(from: cut);
  final states = trace.statesAfter(cut);
  final playingAtEnd = playback.value.isPlaying && !playback.value.stalled;
  final finalState = playback.value.phase.name;
  final endPos = playback.value.position.inMilliseconds;
  final events = _timedEvents(trace);
  _printAfterCut(name, trace, events, cut);
  final steps = triggerName == null
      ? const <TriggerStep>[]
      : await _triggerSteps(tester, triggerName, epochOf(cutAnswer) - 2000, 0);
  // A trigger that drops the source's server too times the outage from that.
  if (triggerDrop(steps) case final drop?) {
    outageStart = drop.atMs;
    outageMs = drop.ms;
  }
  final triggerFields = triggerName == null
      ? const <String, Object?>{}
      : _triggerFields(trace, triggerName, steps, cut: cut);
  final requests = await _servedSince(
    tester,
    trace.startEpochMs + _serverClockOffsetMs,
  );
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    'stalls': s.count,
    'stalledMs': s.ms,
    ...trace.stallFields(from: cut),
    'endedOrError': states.endedOrError,
    'startupViews': trace.startupViews - viewsBefore,
    'playingAtEnd': playingAtEnd,
    'states': states.states.take(12).toList(),
    'finalState': finalState,
    'endPosMs': endPos,
    'leaveMs': leave,
    'requestsRead': requests != null,
    // The trigger's fields first: the outage's spot and recovery win.
    ...triggerFields,
    ...outageMeasures(
      pictures: trace.pictures,
      statusSeen: {
        for (final x in trace.statuses)
          if (x.t >= cut) x.label,
      },
      events: events,
      requests: requests ?? const <ServedRequest>[],
      cut: cut,
      end: end,
      traceEpochMs: trace.startEpochMs,
      serverOffsetMs: _serverClockOffsetMs,
      outageStartMs: outageStart,
      outageMs: outageMs,
      media: live
          ? 'live'
          : adaptive
          ? 'hls'
          : 'file',
      pathPrefix: _mediaPrefix(path),
    ),
  });
  if (triggerName != null && !triggerReturned(steps)) {
    throw TestFailure(
      '$name: the device never came back: ${describeSteps(steps)}',
    );
  }
}

/// Takes [_only] and [_skipNames] from the scenario server, and says whether it
/// got them. A device that has only just started may have no network yet.
Future<bool> _askForRows() async {
  for (var tries = 0; tries < 60; tries++) {
    if (tries > 0) await Future<void>.delayed(const Duration(seconds: 2));
    try {
      final answer = await http
          .get(
            Uri.parse('http://$_host:$_port/_control/rows'),
            headers: controlHeaders,
          )
          .timeout(const Duration(seconds: 5));
      final {'only': String only, 'skip': String skip} =
          jsonDecode(answer.body) as Map<String, dynamic>;
      _only = only;
      _skipNames = skip;
      return true;
    } catch (e) {
      print('QOE: no rows from the scenario server yet: $e');
    }
  }
  return false;
}

/// [whenAsked] scenarios run only when `QOE_ONLY` names them: they need the
/// host to do something to the device while they run. `QOE_SKIP` leaves rows
/// out ([scenarioSelected]).
///
/// A row fails after [timeout] rather than wait for ever: an integration test
/// has no timeout of its own, and a pump waiting for a frame that never came
/// held runs for 16-95 minutes (research A 3.2). The longest default row
/// takes about 200 s.
///
/// CloudStream's catalog reaches the origins in [plain] over http ([withApp]).
void _scenario(
  String name,
  Future<void> Function(WidgetTester tester) body, {
  bool whenAsked = false,
  Set<String>? plain,
  Duration timeout = const Duration(minutes: 8),
}) {
  final selected = scenarioSelected(
    name,
    only: _only,
    skip: _skipNames,
    whenAsked: whenAsked,
  );
  testWidgets(name, skip: !_run || !selected, timeout: Timeout(timeout), (
    tester,
  ) async {
    _tag = '$name-${DateTime.now().millisecondsSinceEpoch}';
    _lastTrace = null;
    _lastLeaveBlockMs = null;
    await withApp(tester, plain: plain, (container) async {
      _container = container;
      await _keepOnTop();
      if (!_forgot) {
        _forgot = true;
        await container
            .read(preferencesProvider)
            .set(PrefKeys.playerKnownServers, null);
      }
      try {
        await body(tester);
      } on Object {
        // Nothing else of a row that fails says what the player went through.
        if (_lastTrace case final trace?) _printEvents('$name (failed)', trace);
        rethrow;
      } finally {
        await _controlAtEnd(tester, 'live-stop');
        await _controlAtEnd(tester, 'reset', {'kbps': '0'});
      }
    });
  });
}

/// Whether this process has dropped what an earlier run learned of the server.
/// What one row learns holds for the next in the same process, as it did before
/// the app kept it for a week.
bool _forgot = false;

/// Keeps the test window above other apps' windows on macOS. A window that is
/// fully covered gets no frames there, and the suite waits on frames: a run
/// on the owner's Mac stalled for minutes behind an editor's window.
Future<void> _keepOnTop() async {
  if (!Platform.isMacOS) return;
  try {
    await windowManager.setAlwaysOnTop(true);
  } on Object {
    // A window manager that isn't set up leaves the window as it is.
  }
}

Future<void> _startup(
  WidgetTester tester,
  String name,
  String path,
  String kbps, {
  bool live = false,
}) async {
  await _control(tester, 'reset', {'kbps': kbps});
  final (playback, trace, ttff) = await _open(tester, path, live: live);
  await _watch(tester, trace, const Duration(seconds: 12));
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    'height': playback.value.videoSize?.height,
    'stalls': trace.stalls().count,
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    'leaveMs': leave,
    'leaveBlockMs': _lastLeaveBlockMs,
  });
}

/// What one seek step reports, the position the player was last settled at,
/// and whether the step was taken after a reopen.
typedef _Step = ({Map<String, Object?> result, int settledAt, bool reopened});

/// One seek of [step] ms (research A 2.2). The player settles first, up to
/// 10 s; then the step is watched until the native reports and the published
/// value have both resumed, for 2 s at least and [watchMs] at most. A player
/// that never settled, a reopen under way, has the step taken from
/// [settledAt], the last position it was settled at, and says so. An HLS seek
/// lands on a segment's start, up to [segmentMs] early.
Future<_Step> _seekStep(
  WidgetTester tester,
  _Trace trace,
  int step, {
  required bool hls,
  required int settledAt,
  int segmentMs = 6000,
  int watchMs = 15000,
}) async {
  final playback = trace.playback;
  bool ready() => settled(
    trace.published,
    now: trace.now,
    lastStartupViewAt: trace.lastStartupViewAt,
  );
  if (!ready()) {
    await _watch(tester, trace, const Duration(seconds: 10), until: ready);
  }
  final wasSettled = ready();
  var lastSettled = wasSettled
      ? playback.value.position.inMilliseconds
      : settledAt;
  final target = (lastSettled + step).clamp(0, 1 << 30);
  final segment = hls ? segmentMs : 1500;
  final early = hls ? segmentMs + 1000 : 1500;
  final at = trace.now;
  // The app says no at once where a source can't go there.
  bool? went;
  unawaited(
    playback
        .seekTo(Duration(milliseconds: target))
        .then<void>((answer) => went = answer),
  );
  ({int resumeMs, int landedOffMs})? native() =>
      trace.heard(at, target, segmentMs: segment, watchMs: watchMs);
  await _watch(
    tester,
    trace,
    Duration(milliseconds: watchMs),
    until: () =>
        trace.now - at >= 2000 &&
        (went == false ||
            native() != null &&
                trace.landing(at, target, early: early) != null),
  );
  final resumed = native();
  final landed = trace.landing(at, target, early: early);
  if (ready()) lastSettled = playback.value.position.inMilliseconds;
  return (
    result: <String, Object?>{
      'step': step ~/ 1000,
      'resumeMs': landed?.$1,
      'landedOffMs': landed == null ? null : landed.$2 - target,
      'nativeResumeMs': resumed?.resumeMs,
      'nativeLandedOffMs': resumed?.landedOffMs,
      'posAfterMs': playback.value.position.inMilliseconds - target,
      if (went == false) 'went': false,
    },
    settledAt: lastSettled,
    reopened: !wasSettled,
  );
}

/// A 4K film of an hour from a host that does what [host] says, on a line
/// without a limit that is narrow once: 30 s from the film's start, a jump to
/// where nothing is loaded, and as soon as it plays there 12 s of 3 Mbit/s,
/// which is a seventh of what the film needs. That lets it run dry, and the
/// player ask itself whether the host is why.
///
/// `lateStalls` are the waits that begin when the line has been wide again for
/// 13 s: by then a film that goes on over one connection has enough.
Future<void> _narrowOnce(
  WidgetTester tester,
  String name,
  Map<String, String> host,
) async {
  await _control(tester, 'reset', {'kbps': '0'});
  await _control(tester, 'host', {...host, 'long': '20'});
  final (playback, trace, ttff) = await _fromElsewhere(
    () => _open(tester, 'big4k.mp4', minutes: 60),
  );
  final ahead = <int>[];
  final ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
    final value = playback.value;
    final loaded = (value.buffered ?? value.position) - value.position;
    ahead.add(loaded.inMilliseconds ~/ 100);
  });
  final firstFrame = trace.now;
  await _watch(tester, trace, const Duration(seconds: 30));
  final first = trace.waits(from: firstFrame);

  const target = 20 * 60 * 1000;
  final jump = trace.now;
  int? landed() => trace.resumedAt(jump, target);
  unawaited(playback.seekTo(const Duration(milliseconds: target)));
  await _watch(
    tester,
    trace,
    const Duration(seconds: 40),
    until: () => landed() != null,
  );
  final narrow = trace.now;
  await _control(tester, 'schedule', {'steps': '0:3000,12:0'});
  await _watch(tester, trace, const Duration(seconds: 100));
  final waits = trace.waits(from: narrow);
  final late = trace.waits(from: narrow + 25000);
  final played = playback.value.position.inMilliseconds - target;
  ticker.cancel();
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'visibleStallsAfterStart': first.count,
    'jumpMs': landed(),
    'stallsAfterNarrow': waits.count,
    'stalledAfterNarrowMs': waits.ms,
    'lateStalls': late.count,
    'lateStalledMs': late.ms,
    'playedMs': played,
    'reopens': [
      for (final event in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (event.kind == QoeEventKind.reopen) event.fields['reason'],
    ],
    'aheadTenths': ahead,
    'height': playback.value.videoSize?.height,
    'leaveMs': leave,
  });
}

/// A 4K film of an hour from a host whose first connections are slow ones, by
/// the order that [seed] gives. `runsAfterMs` is how long it took from the open
/// until the film ran for ten seconds without a break, and `waitsAfter` are the
/// waits behind that.
Future<void> _badDraw(
  WidgetTester tester,
  String name, {
  required String seed,
}) async {
  await _control(tester, 'reset', {'kbps': '0'});
  await _control(tester, 'host', {
    'lot': '8',
    'fast': '35MB',
    'connrate': '0.4MB',
    'seed': seed,
    'long': '20',
  });
  final (playback, trace, ttff) = await _fromElsewhere(
    () => _open(tester, 'big4k.mp4', minutes: 60),
  );
  final firstFrame = trace.now;
  final at = <int>[];
  int? runsAfter;
  final ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
    at.add(playback.value.position.inMilliseconds);
    if (runsAfter == null &&
        at.length > 20 &&
        at.last - at[at.length - 21] >= 9500) {
      runsAfter = trace.now - 10000;
    }
  });
  await _watch(
    tester,
    trace,
    const Duration(seconds: 120),
    until: () => runsAfter != null && trace.now - runsAfter! >= 70000,
  );
  ticker.cancel();
  final runs = runsAfter;
  final waits = trace.waits(from: firstFrame);
  final after = runs == null ? null : trace.waits(from: runs);
  final played = playback.value.position.inMilliseconds;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'runsAfterMs': runs == null ? null : ttff + runs - firstFrame,
    'stallsAfterStart': waits.count,
    'stalledAfterStartMs': waits.ms,
    'waitsAfter': after?.count,
    'waitedAfterMs': after?.ms,
    'playedMs': played,
    'reopens': [
      for (final event in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (event.kind == QoeEventKind.reopen) event.fields['reason'],
    ],
    'height': playback.value.videoSize?.height,
    'leaveMs': leave,
  });
}

/// A 4K film of an hour, paused for 75 s, from a host that gives a connection up
/// after 30 s of rest: it closes it, or it leaves it open and [dead]. The loaded
/// film plays at once, and what comes behind it is there before it has run out.
Future<void> _longPause(
  WidgetTester tester,
  String name, {
  required bool dead,
}) async {
  await _control(tester, 'reset', {'kbps': '0'});
  await _control(tester, 'host', {
    'rests': '30',
    'long': '20',
    if (dead) 'restsilent': '1',
  });
  final (playback, trace, ttff) = await _fromElsewhere(
    () => _open(tester, 'big4k.mp4', minutes: 60),
  );
  await _watch(tester, trace, const Duration(seconds: 15));
  unawaited(playback.pause());
  await _watch(tester, trace, const Duration(seconds: 75));
  final pausedAt = playback.value.position.inMilliseconds;
  final loaded = playback.value.buffered?.inMilliseconds;
  final playAt = trace.now;
  unawaited(playback.play());
  // Longer than the loaded film lasts.
  await _watch(tester, trace, const Duration(seconds: 90));
  final waits = trace.waits(from: playAt);
  final played = playback.value.position.inMilliseconds - pausedAt;
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'resumeMs': trace.landing(playAt, pausedAt, early: 7000)?.$1,
    'loadedMs': loaded == null ? null : loaded - pausedAt,
    'stallsAfterPause': waits.count,
    'stalledAfterPauseMs': waits.ms,
    'playedMs': played,
    'reopens': [
      for (final event in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (event.kind == QoeEventKind.reopen) event.fields['reason'],
    ],
    'leaveMs': leave,
  });
}

/// The 17-seek storm on [kbps]'s link (P2 Part 2, Task 9: at 8 Mbit/s too):
/// bursts, pauses, and five quick steps at the end, then 10 s to settle.
Future<void> _storm(WidgetTester tester, String name, String kbps) async {
  await _control(tester, 'reset', {'kbps': kbps});
  final (playback, trace, ttff) = await _open(tester, 'prog.mp4');
  await _watch(tester, trace, const Duration(seconds: 8));
  final start = trace.now;
  var target = playback.value.position.inMilliseconds;
  // Each seek: seconds to jump, then the ms to wait. Bursts, pauses, and
  // a run of five quick steps at the end.
  const storm = [
    (10, 600),
    (10, 600),
    (10, 2800),
    (-10, 600),
    (-10, 600),
    (-10, 2800),
    (10, 700),
    (-10, 700),
    (10, 700),
    (-10, 2900),
    (-30, 4000),
    (30, 4000),
    (5, 250),
    (5, 250),
    (5, 250),
    (5, 250),
    (5, 250),
  ];
  for (final (step, gap) in storm) {
    target = (target + step * 1000).clamp(0, 1 << 30);
    unawaited(playback.seekTo(Duration(milliseconds: target)));
    await _watch(tester, trace, Duration(milliseconds: gap));
  }
  final last = trace.now;
  await _watch(tester, trace, const Duration(seconds: 10));
  final settled = trace.resumedAt(last, target);
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'stormMs': last - start,
    'finalResumeMs': settled,
    'stalled': trace.stalls(from: start).ms,
    ...trace.stallFields(from: start),
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    'leaveMs': leave,
  });
}

Future<void> _seeks(
  WidgetTester tester,
  String name,
  String path,
  String kbps,
  List<int> steps, {
  bool dwellBack = false,
}) async {
  await _control(tester, 'reset', {'kbps': kbps});
  final (playback, trace, ttff) = await _open(tester, path);
  await _watch(tester, trace, const Duration(seconds: 5));
  final results = <Map<String, Object?>>[];
  final reopened = <int>[];
  var settledAt = playback.value.position.inMilliseconds;
  for (final step in steps) {
    final taken = await _seekStep(
      tester,
      trace,
      step,
      hls: path.endsWith('.m3u8'),
      settledAt: settledAt,
    );
    results.add(taken.result);
    settledAt = taken.settledAt;
    if (taken.reopened) reopened.add(step ~/ 1000);
  }
  // The bar's bands after the back seek, and where playback is.
  final bands = _bands(tester);
  final bandsPosMs = playback.value.position.inMilliseconds;
  if (_shot) {
    try {
      await _shoot(tester, name);
    } on Object catch (e) {
      // The bar's picture is evidence, not the row's result.
      print('QOE-PNG $name failed: $e');
    }
  }
  // The four steps' stalls are the row's, as the v2 baseline counted them;
  // the dwell's play and seek are its own (P2 Part 2 review, I2).
  int? dwellFrom;
  if (dwellBack) {
    // Part 2's back seek onto bytes just played (R1): 20 s of play, then
    // back 15 s, onto what the engine may still hold.
    dwellFrom = trace.now;
    await _watch(tester, trace, const Duration(seconds: 20));
    final taken = await _seekStep(
      tester,
      trace,
      -15000,
      hls: path.endsWith('.m3u8'),
      settledAt: settledAt,
    );
    results.add({...taken.result, 'dwell': true});
  }
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {
    'ttffMs': ttff,
    'seeks': results,
    'reopened': reopened,
    'bands': ?bands,
    if (bands != null) 'bandsPosMs': bandsPosMs,
    if (bands != null) 'bandsLengthMs': playback.value.duration.inMilliseconds,
    'stalls': trace.stalls(until: dwellFrom).count,
    ...trace.stallFields(until: dwellFrom),
    if (dwellFrom != null) 'dwellStalls': trace.stallFields(from: dwellFrom),
    'startupViews': trace.startupViews,
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    'leaveMs': leave,
  });
}

/// The seek bar's bands, 0 to 1 of the media, rounded to 0.001: what is loaded
/// of it. Null without the bars.
List<List<double>>? _bands(WidgetTester tester) {
  final ranges = playerControls(tester)?.seekBar.value.loaded;
  double rounded(double x) => (x * 1000).round() / 1000;
  return ranges == null
      ? null
      : [
          for (final (from, to) in ranges) [rounded(from), rounded(to)],
        ];
}

/// Shows the bars and prints the seek bar as a PNG cut from the screen's own
/// layers, base64 in lines of 800 characters (`QOE-PNG name i/n chunk`): no
/// screen recording on the host, the same on every target.
Future<void> _shoot(WidgetTester tester, String name) async {
  final scrubber = find.byType(SeekBar).hitTestable();
  if (scrubber.evaluate().isEmpty) {
    await tester.tapAt(tester.getCenter(_player));
    await waitFor(tester, scrubber, timeout: const Duration(seconds: 10));
  }
  // The bars fade in.
  await tester.pump(const Duration(milliseconds: 600));
  final box = tester.renderObject<RenderBox>(scrubber.first);
  RenderObject? node = box;
  while (node != null && node is! RenderRepaintBoundary) {
    node = node.parent;
  }
  if (node is! RenderRepaintBoundary) return;
  final ratio = tester.view.devicePixelRatio;
  final whole = await whilePumping(tester, node.toImage(pixelRatio: ratio));
  final at = box.localToGlobal(Offset.zero, ancestor: node);
  final cut = Rect.fromLTWH(
    0,
    at.dy - 32,
    node.size.width,
    box.size.height + 64,
  ).intersect(Offset.zero & node.size);
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    whole,
    Rect.fromLTWH(
      cut.left * ratio,
      cut.top * ratio,
      cut.width * ratio,
      cut.height * ratio,
    ),
    Offset.zero & Size(cut.width * ratio, cut.height * ratio),
    Paint(),
  );
  final image = await whilePumping(
    tester,
    recorder.endRecording().toImage(
      (cut.width * ratio).round(),
      (cut.height * ratio).round(),
    ),
  );
  final png = await whilePumping(
    tester,
    image.toByteData(format: ui.ImageByteFormat.png),
  );
  whole.dispose();
  image.dispose();
  if (png == null) return;
  final text = base64.encode(png.buffer.asUint8List());
  final n = (text.length / 800).ceil();
  for (var i = 0; i < n; i++) {
    final chunk = text.substring(i * 800, min(text.length, (i + 1) * 800));
    print('QOE-PNG $name ${i + 1}/$n $chunk');
  }
}

/// The engine's tracks of [type] as it lists them now, its off row aside.
List<TrackInfo> _tracksOf(PlaybackNotifier playback, TrackType type) => [
  for (final track in playback.engine.tracks)
    if (track.ref.type == type && !track.ref.isOff) track,
];

/// The same without the panel: in mpv's window there is no widget to tap. It
/// goes in where the panel's row does, and `player_window_test.dart` is what
/// clicks the row.
Future<(int, int)> _askForOtherTrack(
  WidgetTester tester,
  _Trace trace, {
  required bool audio,
}) async {
  final playback = trace.playback;
  final value = playback.value;
  final active = audio ? value.activeAudioId : value.activeTextId;
  final tracks = _tracksOf(playback, audio ? TrackType.audio : TrackType.text);
  final other = tracks.where((track) => track.ref.id != active).firstOrNull;
  if (other == null) throw TestFailure('The engine lists no other track.');
  final actions = (tester.state(
    find.byType(PlayerScreen),
  ) as PlayerScreenTestHooks).debugSession.trackActions;
  final at = trace.now;
  final pos = value.position.inMilliseconds;
  unawaited(audio ? actions.selectAudio(other) : actions.selectSubtitle(other));
  return (at, pos);
}

/// Opens the panel on Audio or Subtitles and taps a track row that isn't on,
/// as a viewer does: a tap on the picture for the bars, Options, the tab, the
/// row. The row is the engine's first other track, named as the panel names
/// it, and the one to leave is the player's active id, not the panel's
/// tick, which can lag the engine (P1 Part 4's F9). Rows out of view count
/// (research A 3.10). Returns the tap's time on [trace]'s clock and the
/// position then.
Future<(int, int)> _pickOtherTrack(
  WidgetTester tester,
  _Trace trace, {
  required bool audio,
}) async {
  if (filmHasItsWindow) return _askForOtherTrack(tester, trace, audio: audio);
  final l10n = AppLocalizations.of(
    tester.element(find.byType(Scaffold).first),
  )!;
  // Bars that fade are still there for a moment: only an Options button that
  // answers a tap is one a viewer can press.
  final options = playerButton(PlayerStop.options).hitTestable();
  if (options.evaluate().isEmpty) {
    await tester.tapAt(tester.getCenter(_player));
    await waitFor(tester, options, timeout: const Duration(seconds: 10));
  }
  await tester.tap(options);
  await waitFor(
    tester,
    find.byKey(PlayerKeys.panel),
    timeout: const Duration(seconds: 10),
  );
  // The panel slides in in a quarter of a second, and takes longer on an
  // emulator busy decoding, so the tab is waited for, not timed (a fixed
  // 600 ms missed it on the loaded phone and TV emulators).
  final tab = audio ? PlayerPanelTab.audio : PlayerPanelTab.subtitles;
  await showPanelTab(tester, tab);
  await waitFor(
    tester,
    panelTab(tab).hitTestable(),
    timeout: const Duration(seconds: 10),
  );
  await tester.tap(panelTab(tab));
  // The engine's tracks, called what the panel calls them.
  final playback = trace.playback;
  final type = audio ? TrackType.audio : TrackType.text;
  Future<Map<String, String>> engineLabels() async {
    final tracks = _tracksOf(playback, type);
    final listed = [
      for (final track in tracks)
        if (!track.ref.isOff) track,
    ];
    final titles = trackTitles(listed, l10n);
    return {
      for (final track in tracks)
        track.ref.id: track.ref.isOff
            ? l10n.off
            : titles[listed.indexOf(track)],
    };
  }

  final labels = await engineLabels();
  final ticked = panelRowsThat((row) => row.on);
  // The panel has caught up with the engine once one row is ticked.
  try {
    await pumpUntil(
      tester,
      () => ticked.evaluate().length == 1,
      what: 'one ticked row under $tab',
      timeout: const Duration(seconds: 10),
    );
  } on TestFailure {
    // Picked all the same: the print below says what the panel ticked.
  }
  // The tracks but the one playing, in the engine's order.
  List<String> othersOf(Map<String, String> labels) {
    final active = audio
        ? playback.value.activeAudioId
        : playback.value.activeTextId;
    final activeLabel = labels[active] ?? panelRowsOn(tester).firstOrNull;
    return [
      for (final MapEntry(key: id, value: label) in labels.entries)
        if (id != active && label != activeLabel) label,
    ];
  }

  var others = othersOf(labels);
  // The panel reloads its lists when the engine's track revision moves, and
  // the rows remount: on a slow emulator that lands between the find and the
  // tap (the phone's switch-audio-mkv), so the row is waited for, before and
  // after it is scrolled to.
  String? pick;
  bool listed() {
    pick = others
        .where(
          (label) =>
              panelRowsThat((row) => row.name == label && !row.on)
                  .evaluate()
                  .isNotEmpty,
        )
        .firstOrNull;
    return pick != null;
  }

  try {
    await pumpUntil(
      tester,
      listed,
      what: 'another track under $tab',
      timeout: const Duration(seconds: 10),
    );
  } on TestFailure {
    // A reopen in the row (the emulator's step-down) changed the engine's
    // tracks under the panel, which reloaded: the labels are read again
    // (P2 Part 2, Task 21: the phone's switch-audio-hls).
    final was = others;
    others = othersOf(await engineLabels());
    print('qoe_tick: $tab tracks read again: $was -> $others');
    await pumpUntil(
      tester,
      listed,
      what: 'another track under $tab, its tracks read again',
      timeout: const Duration(seconds: 10),
    );
  }
  final row = panelRowsThat((row) => row.name == pick && !row.on);
  await tester.ensureVisible(row.first);
  await pumpFor(tester, const Duration(milliseconds: 300));
  await pumpUntil(
    tester,
    () => row.evaluate().isNotEmpty,
    what: 'another track under $tab, after a reload',
    timeout: const Duration(seconds: 10),
  );
  final value = playback.value;
  print(
    'qoe_tick: $tab tap "$pick"; '
    'ticked ${panelRowsOn(tester)}; '
    'active audio ${value.activeAudioId} '
    'subtitle ${value.activeTextId}',
  );
  final at = trace.now;
  final pos = playback.value.position.inMilliseconds;
  await tester.tap(row.first);
  return (at, pos);
}

/// Picks [row] in the Quality tab as a viewer does, and measures the longest
/// the Dart event loop went without running a timer from the tap to [after]
/// past it (spec 7.2's UI row: under 100 ms), and when the panel closed.
/// A tap on Options that opens no panel within 3 s is tried again, twice at
/// most, and counted (`retries`): one macOS run in five saw none open in
/// 10 s during a stall, with no reopen near it (P1 Part 5), so the rows
/// record how often a tap there goes unanswered.
Future<({int blockMs, int? closedMs, int retries})> _pickQuality(
  WidgetTester tester,
  String row, {
  Duration after = const Duration(seconds: 5),
}) async {
  if (filmHasItsWindow) return _askForQuality(tester, row, after: after);
  final options = playerButton(PlayerStop.options).hitTestable();
  var retries = 0;
  while (true) {
    if (options.evaluate().isEmpty) {
      await tester.tapAt(tester.getCenter(_player));
      await waitFor(tester, options, timeout: const Duration(seconds: 10));
    }
    await tester.tap(options);
    try {
      await waitFor(
        tester,
        find.byKey(PlayerKeys.panel),
        timeout: const Duration(seconds: 3),
      );
      break;
    } on TestFailure {
      if (retries == 2) rethrow;
      retries += 1;
    }
  }
  await showPanelTab(tester, PlayerPanelTab.quality);
  final tab = panelTab(PlayerPanelTab.quality);
  await waitFor(
    tester,
    tab.hitTestable(),
    timeout: const Duration(seconds: 10),
  );
  await tester.tap(tab);
  final target = find.descendant(
    of: find.byKey(PlayerKeys.panel),
    matching: find.text(row, skipOffstage: false),
    skipOffstage: false,
  );
  await waitFor(tester, target, timeout: const Duration(seconds: 10));
  await tester.ensureVisible(target.first);
  await pumpFor(tester, const Duration(milliseconds: 300));
  final (:blockMs, :closedMs) = await _pickAndWatch(
    tester,
    () => tester.tap(target.first),
    after: after,
  );
  return (blockMs: blockMs, closedMs: closedMs, retries: retries);
}

/// The same without the panel, as [_askForOtherTrack]: [row] has to be one of
/// those the Quality tab shows.
Future<({int blockMs, int? closedMs, int retries})> _askForQuality(
  WidgetTester tester,
  String row, {
  required Duration after,
}) async {
  final screen =
      tester.state(find.byType(PlayerScreen)) as PlayerScreenTestHooks;
  final height = int.parse(row.replaceAll('p', ''));
  await pumpUntil(
    tester,
    () => screen.debugPanelData.value.qualityLadder.contains(height),
    what: '$row in the Quality tab',
    timeout: const Duration(seconds: 10),
  );
  final (:blockMs, closedMs: _) = await _pickAndWatch(
    tester,
    () async => playerControls(tester)!.controller.pickQuality(height),
    after: after,
  );
  return (blockMs: blockMs, closedMs: null, retries: 0);
}

/// Does [pick], and measures for [after] what [_pickQuality] tells of.
Future<({int blockMs, int? closedMs})> _pickAndWatch(
  WidgetTester tester,
  Future<void> Function() pick, {
  required Duration after,
}) async {
  final clock = Stopwatch()..start();
  var last = 0, maxGap = 0;
  final ticker = Timer.periodic(const Duration(milliseconds: 8), (_) {
    final now = clock.elapsedMilliseconds;
    if (now - last > maxGap) maxGap = now - last;
    last = now;
  });
  await pick();
  int? closedMs;
  while (clock.elapsed < after) {
    await pumpFor(
      tester,
      const Duration(milliseconds: 16),
      step: const Duration(milliseconds: 16),
    );
    if (closedMs == null && find.byKey(PlayerKeys.panel).evaluate().isEmpty) {
      closedMs = clock.elapsedMilliseconds;
    }
  }
  ticker.cancel();
  return (blockMs: maxGap, closedMs: closedMs);
}

/// Whether the card at the end of a film is up. In mpv's window it is no widget.
bool _endedCardIsUp(WidgetTester tester) => filmHasItsWindow
    ? playerControls(tester)?.prompts.prompt is EndedPrompt
    : find.byKey(PlayerKeys.endedCard).evaluate().isNotEmpty;

/// Closes the panel, if a pick left it open.
Future<void> _closePanel(WidgetTester tester) async {
  if (find.byKey(PlayerKeys.panel).evaluate().isEmpty) return;
  await tester.binding.handlePopRoute();
  await pumpUntil(
    tester,
    () => find.byKey(PlayerKeys.panel).evaluate().isEmpty,
    what: 'the panel to close',
    timeout: const Duration(seconds: 10),
  );
}

/// One track switch through the panel, watched for 8 s: when the engine's
/// active id first moved, when it last moved and what it settled on (an engine
/// may make a track again, and the id moves twice then), the time stalled, and
/// when the picture moved on from where it was at the tap.
Future<Map<String, Object?>> _switchOnce(
  WidgetTester tester,
  _Trace trace, {
  required bool audio,
}) async {
  final value = trace.playback.value;
  final before = audio ? value.activeAudioId : value.activeTextId;
  final (at, pos) = await _pickOtherTrack(tester, trace, audio: audio);
  await _watch(tester, trace, const Duration(seconds: 8));
  final move = trackSwitch(
    trace.trackIds(audio: audio),
    at: at,
    before: before,
    until: at + 8000,
  );
  await _closePanel(tester);
  return {
    'from': before,
    'to': move.to,
    'switchedMs': move.switchedMs,
    'settledMs': move.settledMs,
    'rebufferMs': trace.stalls(from: at, until: at + 8000).ms,
    // By the published values for every engine: a switch without a wait is
    // nothing an engine of the port reports.
    'resumeMs': seekLanding(
      trace.published,
      from: at,
      target: pos,
      until: at + 8000,
    )?.$1,
  };
}

/// Two track switches through the panel ([_switchOnce]).
Future<void> _switch(
  WidgetTester tester,
  String name,
  String path, {
  required bool audio,
}) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  final (_, trace, ttff) = await _open(tester, path);
  await _watch(tester, trace, const Duration(seconds: 6));
  final results = [
    for (var i = 0; i < 2; i++) await _switchOnce(tester, trace, audio: audio),
  ];
  final leave = await _leave(tester);
  trace.dispose();
  _printEvents(name, trace);
  _report(name, {'ttffMs': ttff, 'switches': results, 'leaveMs': leave});
}

/// Starts a live feed ([kind] `hls`, `hls-long`, `hls-hevc`, `hls-ladder` or
/// `dash-ladder`; see `live.sh`) and waits until it lists [segments]
/// segments, so the player meets a channel already running.
Future<void> _startLiveFeed(
  WidgetTester tester,
  String kind,
  int segments,
) async {
  await _control(tester, 'live', {'kind': kind, 'secs': '600'});
  // What lists the feed's segments: a ladder's top rendition, or its manifest.
  final listing = switch (kind) {
    'hls-ladder' => 'live/1080/index.m3u8',
    'dash-ladder' => 'live/manifest.mpd',
    _ => 'live/index.m3u8',
  };
  final deadline = DateTime.now().add(Duration(seconds: segments * 4 + 30));
  while (DateTime.now().isBefore(deadline)) {
    final text = await _fetch(tester, listing);
    final listed = kind == 'dash-ladder'
        ? timelineSegments(text)
        : '#EXTINF'.allMatches(text).length;
    if (listed >= segments) return;
    await pumpFor(tester, const Duration(seconds: 1));
  }
  throw TestFailure('the live feed never listed $segments segments');
}

/// The heights of [pictures], tallest first, each once.
List<int> _ladderOf(Iterable<HlsVariant> pictures) =>
    {for (final picture in pictures) ?picture.height}.toList()
      ..sort((a, b) => b.compareTo(a));

/// A 1080/720/480 ladder played on Auto for 30 s, then picked at 720p in the
/// Quality tab and played 25 s more (2026-10-21's fixes): what the server
/// served of each, as rendition heights. Live from the feed [feed] starts,
/// or on demand. Auto should play the top height throughout, up to a step-down
/// if decoding forces one; the pick, its height.
Future<void> _ladderRow(
  WidgetTester tester,
  String name,
  String path, {
  String? feed,
}) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  // A film before it tells the engine how fast the line is: one that doesn't
  // know begins lower, and stays there on a live channel.
  final (_, first, _) = await _open(tester, 'hls/master.m3u8');
  await _watch(tester, first, const Duration(seconds: 20));
  await _leave(tester);
  first.dispose();
  if (feed != null) await _startLiveFeed(tester, feed, 6);
  final listed = await _fetch(tester, path);
  final ladder = _ladderOf([
    ...hlsVariantsOf(listed),
    for (final set in dashVideoSetsOf(listed)) ...set,
  ]);
  if (ladder.isEmpty) throw TestFailure('$path listed no ladder');
  final dashHeights = dashHeightsById(listed);
  final (playback, trace, ttff) = await _open(
    tester,
    path,
    live: feed != null,
    minutes: feed == null ? 10 : null,
  );
  final openedAt = _pushEpochMs + _serverClockOffsetMs;
  await _watch(tester, trace, const Duration(seconds: 30));
  // Auto is judged up to a step-down, or up to the pick.
  final stepDown = firstStepDown(_timedEvents(trace));
  final pickFrom = stepDown != null
      ? trace.startEpochMs + stepDown + _serverClockOffsetMs
      : DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;
  // The pick shows the ladder came from the media: no 720p row, no tap.
  final pick = await _pickQuality(tester, '720p');
  await _closePanel(tester);
  // Five seconds after the tap: the media the pick opened is the one asking.
  final pickedFrom =
      DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs;
  await _watch(tester, trace, const Duration(seconds: 25));
  final served = await _servedSince(tester, openedAt) ?? const [];
  final heights = <int>[];
  for (final x in trace.samples) {
    final h = x.h.round();
    if (h > 0 && (heights.isEmpty || heights.last != h)) heights.add(h);
  }
  final leave = await _leave(tester);
  trace.dispose();
  _report(name, {
    'ttffMs': ttff,
    'ladder': ladder,
    'topHeight': ladder.firstOrNull,
    'autoSegments': playedSegments(
      served.where((r) => r.t < pickFrom),
      ladder: ladder,
      dashHeights: dashHeights,
    ),
    'pickedHeight': heightUnderCap(720, ladder),
    'pickedSegments': renditionSegments(
      served.where((r) => r.t >= pickedFrom),
      dashHeights: dashHeights,
    ),
    'stepDownMs': stepDown,
    'pickRetries': pick.retries,
    'heights': heights,
    'stalls': trace.stalls().count,
    'leaveMs': leave,
  });
}

/// Each listed segment's number and program date (epoch ms, the Mac's clock)
/// in a live media playlist.
Map<int, int> _programDates(String playlist) {
  final dates = <int, int>{};
  int? date;
  for (final line in const LineSplitter().convert(playlist)) {
    const tag = '#EXT-X-PROGRAM-DATE-TIME:';
    if (line.startsWith(tag)) {
      date = DateTime.parse(line.substring(tag.length).trim())
          .millisecondsSinceEpoch;
      continue;
    }
    final segment = RegExp(r'^seg(\d+)\.ts').firstMatch(line.trim());
    if (segment != null && date != null) {
      dates[int.parse(segment.group(1)!)] = date;
      date = null;
    }
  }
  return dates;
}

/// How far behind real time the first picture of a live HLS feed was: the
/// program date of the first segment the player fetched, against the moment
/// the picture moved, both on the Mac's clock. Segments are 4 s, so one
/// listed date places a segment that has already left the window.
Future<int?> _behindRealTime(WidgetTester tester, int firstFrameEpochMs) async {
  final first = (await _requestsSince(tester, _pushEpochMs - 2000))
      .map((path) => RegExp(r'live/seg(\d+)\.ts').firstMatch(path))
      .nonNulls
      .firstOrNull;
  if (first == null) return null;
  final dates = _programDates(await _fetch(tester, 'live/index.m3u8'));
  if (dates.isEmpty) return null;
  final segment = int.parse(first.group(1)!);
  final (known, knownDate) = (dates.keys.first, dates.values.first);
  final played = dates[segment] ?? knownDate + (segment - known) * 4000;
  return firstFrameEpochMs + _serverClockOffsetMs - played;
}

/// WebTorrent's Sintel (Blender Foundation, CC BY 3.0), as a magnet with its
/// trackers: the phase-5 real torrent (spec 5; research A, section 5). Its
/// public swarm serves it: TorrServer drops webseeds. The last two trackers
/// replace two that no longer answered on 2026-10-16 (Part 5 research B 1.4).
const _sintelHash = '08ada5a7a6183aae1e09d831df6748d566095a10';
const _sintelMagnet =
    'magnet:?xt=urn:btih:$_sintelHash&dn=Sintel'
    '&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337'
    '&tr=udp%3A%2F%2Fexplodie.org%3A6969'
    '&tr=udp%3A%2F%2Ftracker.leechers-paradise.org%3A6969'
    '&tr=udp%3A%2F%2Fopen.stealth.si%3A80'
    '&tr=udp%3A%2F%2Ftracker.torrent.eu.org%3A451';

/// TorrServer's own answer to [body] on [path], with the app's token, from the
/// server the app started: on desktop that is on 8090 only when nothing else
/// was.
Future<Map<String, Object?>> _torrServer(
  WidgetTester tester,
  String path,
  Map<String, Object?> body,
) async {
  final server = TorrentService().serverUrl ?? 'http://127.0.0.1:8090';
  final answer = await tester.runAsync(() async {
    final response = await http
        .post(
          Uri.parse('$server/$path'),
          headers: {
            'Content-Type': 'application/json',
            FlutterTorrentServer.authTokenHeader:
                FlutterTorrentServer().authToken ?? '',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 5));
    // A settings write answers 200 with no body (the torrent-cache row's).
    final decoded = response.statusCode == 200 && response.body.isNotEmpty
        ? jsonDecode(response.body)
        : null;
    return decoded is Map<String, Object?> ? decoded : <String, Object?>{};
  });
  return answer ?? const <String, Object?>{};
}

/// The suite's seeder's torrent of big4k.mp4 (P2 Part 2, Task 20): its info
/// hash (one per piece length), the cache to measure it under, in MB, and the
/// seeder's rate in MB/s, which the row only records.
const _seedHash = String.fromEnvironment('QOE_SEED_HASH');
const _seedCacheMb = int.fromEnvironment('QOE_CACHE_MB', defaultValue: 64);
const _seedRate = String.fromEnvironment('QOE_SEED_RATE');

/// TorrServer's cache under a fast local swarm (P2 Part 2, Task 20; rule R8):
/// the suite's seeder serves big4k.mp4 at a set rate to TorrServer's peer
/// port 47000, the cache set to QOE_CACHE_MB first (a hot write), and the row
/// reads /cache about four times a second through 20 s of play and seeks of
/// +60, -30 and +120 s, with the process's RSS, and the Go runtime's figures
/// once a second (ReadMemStats stops the world). The peaks are the row's; the
/// series goes to the scenario server. TorrServer's settings are put back.
Future<void> _torrentCacheRow(WidgetTester tester, String name) async {
  if (_seedHash.isEmpty) return _skip(name, 'no QOE_SEED_HASH');
  await _control(tester, 'reset', {'kbps': '0'});
  await tester.runAsync(() => TorrentService().start());
  final before = await _torrServer(tester, 'settings', {'action': 'get'});
  if (before['CacheSize'] is! int) return _skip(name, 'no TorrServer settings');
  // Nothing of the row leaves the device: no DHT, PEX, UPnP or added
  // trackers while the seeder's torrent plays (TorrServer bootstraps the DHT
  // at its own start, before this write).
  final want = <String, Object?>{
    'CacheSize': _seedCacheMb << 20,
    'PeersListenPort': 47000,
    'DisableDHT': true,
    'DisablePEX': true,
    'DisableUPNP': true,
    'RetrackersMode': 0,
  };
  Future<Map<String, Object?>> settle() async {
    // A port change rebuilds TorrServer's client: about 2 s on a Mac.
    var read = <String, Object?>{};
    for (var i = 0; i < 30; i++) {
      read = await _torrServer(tester, 'settings', {'action': 'get'});
      if (want.entries.every((e) => read[e.key] == e.value)) break;
      await pumpFor(tester, const Duration(milliseconds: 500));
    }
    return read;
  }

  await _torrServer(tester, 'settings', {
    'action': 'set',
    'sets': {...before, ...want},
  });
  final settings = await settle();
  // Before the open: by the first picture a fast seeder has filled some of
  // the cache already.
  final rssBefore = ProcessInfo.currentRss;
  final (playback, trace, ttff) = await _open(
    tester,
    'big4k.mp4',
    minutes: 3,
    sources: const [
      StreamResult(
        url: 'magnet:?xt=urn:btih:$_seedHash&dn=big4k.mp4',
        source: 'big4k · 2160p · Torrent',
        providerName: 'QoE',
      ),
    ],
    timeout: const Duration(minutes: 3),
  );
  final series = <Map<String, Object?>>[];
  var heldMax = 0, allocMax = 0, piecesMax = 0, rssMax = 0;
  var capacity = 0, pieceLength = 0;
  final clock = Stopwatch()..start();
  Future<void> sampleFor(Duration d) async {
    final end = clock.elapsed + d;
    while (clock.elapsed < end) {
      await _watch(tester, trace, const Duration(milliseconds: 250));
      final cache = await _torrServer(tester, 'cache', {
        'action': 'get',
        'hash': _seedHash,
      });
      final held = (cache['Filled'] as num?)?.toInt() ?? 0;
      final pieces = (cache['Pieces'] as Map?)?.length ?? 0;
      capacity = (cache['Capacity'] as num?)?.toInt() ?? capacity;
      pieceLength = (cache['PiecesLength'] as num?)?.toInt() ?? pieceLength;
      final rss = ProcessInfo.currentRss;
      final sample = <String, Object?>{
        't': clock.elapsedMilliseconds,
        'held': held,
        'pieces': pieces,
        'readers': (cache['Readers'] as List?)?.length ?? 0,
        'rss': rss,
        'pos': playback.value.position.inMilliseconds,
      };
      series.add(sample);
      heldMax = max(heldMax, held);
      piecesMax = max(piecesMax, pieces);
      allocMax = max(allocMax, pieces * pieceLength);
      rssMax = max(rssMax, rss);
    }
  }

  await sampleFor(const Duration(seconds: 20));
  final resumes = <int?>[];
  for (final step in const [60, -30, 120]) {
    final from = playback.value.position.inMilliseconds;
    final last = playback.value.duration.inMilliseconds - 5000;
    final target = (from + step * 1000).clamp(0, max(0, last)).toInt();
    final at = trace.now;
    unawaited(playback.seekTo(Duration(milliseconds: target)));
    await sampleFor(Duration(seconds: step == 120 ? 25 : 20));
    resumes.add(trace.resumedAt(at, target));
  }
  final leave = await _leave(tester);
  trace.dispose();
  // TorrServer's own settings again, as the app had them: its database keeps
  // what a write sets.
  await tester.runAsync(() => TorrentService().start());
  final now = await _torrServer(tester, 'settings', {'action': 'get'});
  if (now['CacheSize'] is int) {
    await _torrServer(tester, 'settings', {
      'action': 'set',
      'sets': {...now, for (final key in want.keys) key: before[key]},
    });
  }
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    await tester.runAsync(() => TorrentService().stop());
  }
  await tester.runAsync(
    () => http
        .post(
          _controlUri('series', {'name': name}, _port),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'scenario': name, 'samples': series}),
        )
        .timeout(const Duration(seconds: 10))
        .then((_) {}, onError: (Object _) {}),
  );
  double mb(int bytes) => (bytes / (1 << 20) * 10).round() / 10;
  double ratio(int a, int b) => b <= 0 ? 0 : (a / b * 100).round() / 100;
  _report(name, {
    'ttffMs': ttff,
    'seedRate': _seedRate,
    'cacheMb': _seedCacheMb,
    'settings': {for (final key in want.keys) key: settings[key]},
    'capacityMb': mb(capacity),
    'pieceMb': mb(pieceLength),
    'heldMaxMb': mb(heldMax),
    'heldRatio': ratio(heldMax, capacity),
    'allocMaxMb': mb(allocMax),
    'allocRatio': ratio(allocMax, capacity),
    'piecesMax': piecesMax,
    'rssBeforeOpenMb': mb(rssBefore),
    'rssAtOpenMb': mb(trace.rssAtOpen),
    'rssMaxMb': mb(max(rssMax, trace.maxRss)),
    'rssGrowthMb': mb(max(rssMax, trace.maxRss) - rssBefore),
    'rssRatio': ratio(max(rssMax, trace.maxRss) - rssBefore, capacity),
    'samples': series.length,
    'resumes': resumes,
    'stalls': trace.stalls().count,
    ...trace.stallFields(),
    'leaveMs': leave,
  });
}

/// One real-torrent row: Sintel under a [label] with no size, on a 15-minute
/// item, so the rule plans from the label's bitrate guess; seeks of +10,
/// +60 and -30 s, measured as the seek rows measure them; two minutes of
/// play.
Future<void> _torrentRow(WidgetTester tester, String name, String label) async {
  await _control(tester, 'reset', {'kbps': '0'});
  final pushed = Stopwatch()..start();
  int? peerLineMs;
  final (playback, trace, ttff) = await _open(
    tester,
    'prog.mp4',
    minutes: 15,
    sources: [
      StreamResult(
        url: _sintelMagnet,
        source: 'Sintel · $label · Torrent',
        providerName: 'QoE',
      ),
    ],
    timeout: const Duration(minutes: 3),
    whileOpening: () {
      if (peerLineMs == null &&
          find.textContaining(' peers · ').evaluate().isNotEmpty) {
        peerLineMs = pushed.elapsedMilliseconds;
      }
    },
  );
  final settings = await _torrServer(tester, 'settings', {'action': 'get'});
  final cache = await _torrServer(tester, 'cache', {
    'action': 'get',
    'hash': _sintelHash,
  });
  final atFirst = await _torrServer(tester, 'torrents', {
    'action': 'get',
    'hash': _sintelHash,
  });
  final resumes = <int?>[];
  for (final step in const [10, 60, -30]) {
    final from = playback.value.position.inMilliseconds;
    final target = (from + step * 1000).clamp(0, 1 << 30);
    final at = trace.now;
    unawaited(playback.seekTo(Duration(milliseconds: target)));
    await _watch(tester, trace, const Duration(seconds: 8));
    resumes.add(trace.resumedAt(at, target));
  }
  await _watch(tester, trace, const Duration(seconds: 60));
  final later = await _torrServer(tester, 'torrents', {
    'action': 'get',
    'hash': _sintelHash,
  });
  await _watch(tester, trace, const Duration(seconds: 60));
  final event = (QoeLog.latest?.events ?? const <QoeEvent>[])
      .where((e) => e.kind == QoeEventKind.torrent)
      .firstOrNull;
  final leave = await _leave(tester);
  trace.dispose();
  // The server stays up for a minute after the screen has let it go. On
  // desktop it is a process of its own, and a run that ends right after this
  // row would leave it to notice that the app has gone. The row stops it.
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    await tester.runAsync(() => TorrentService().stop());
  }
  _report(name, {
    'ttffMs': ttff,
    'peerLineMs': peerLineMs,
    'torrent': event?.fields,
    'readBack': {
      for (final key in const [
        'CacheSize',
        'ReaderReadAHead',
        'PreloadCache',
        'RetrackersMode',
        'ConnectionsLimit',
        'TorrentDisconnectTimeout',
      ])
        key: settings[key],
    },
    'cacheCapacity': cache['Capacity'],
    'peersAtFirstFrame': atFirst['active_peers'] ?? 0,
    'totalPeersAtFirstFrame': atFirst['total_peers'] ?? 0,
    'peers60s': later['active_peers'] ?? 0,
    'stalls': trace.stalls().count,
    'seekResumeMs': resumes,
    'maxRssMb': trace.maxRss ~/ (1 << 20),
    'leaveMs': leave,
  });
}

/// What [_openOrWhy] opened.
typedef _Opened = ({PlaybackNotifier playback, _Trace trace, int ttff});

/// [_open] for a row that reports a stream that never played instead of
/// failing: what opened, or null and the first line of why it didn't, the
/// player that came (if any) left.
Future<(_Opened?, String?)> _openOrWhy(
  WidgetTester tester,
  String path, {
  bool live = false,
  int? minutes,
  List<StreamResult>? sources,
  Duration timeout = const Duration(minutes: 2),
}) async {
  try {
    final (playback, trace, ttff) = await _open(
      tester,
      path,
      live: live,
      minutes: minutes,
      sources: sources,
      timeout: timeout,
    );
    return ((playback: playback, trace: trace, ttff: ttff), null);
  } on Object catch (error) {
    // What the app reported while it failed is in the line, not the test's.
    tester.takeException();
    if (_player.evaluate().isNotEmpty) {
      try {
        await _leave(tester);
      } on Object {
        // The line says what failed first.
      }
    }
    _lastTrace?.dispose();
    return (null, smokeFailure(error));
  }
}

/// Every request the server answered since [serverEpochMs] (its clock), with
/// what each carried; null when its log could not be read.
Future<List<HeaderedRequest>?> _headeredSince(
  WidgetTester tester,
  int serverEpochMs,
) async {
  final rows = await tester.runAsync(
    () => fetchJson(
      Uri.parse(_url('_control/requests'))
          .replace(queryParameters: {'since': '$serverEpochMs'}),
    ),
  );
  return rows is List ? headeredRequestsOf(rows) : null;
}

/// The server's clock now, a second early: where a row's own requests start.
int _serverNowMs() =>
    DateTime.now().millisecondsSinceEpoch + _serverClockOffsetMs - 1000;

/// A header row (P2 Part 1): [path] from a host that wants [headers] on every
/// request, and the source is handed in with them. It sends each request to a
/// signed address first and, where it [setsCookie], sets a cookie with each
/// playlist that it wants back with every part. 30 s of play, a jump to 80 %,
/// and 10 s more.
///
/// An engine that can't do that by itself gets the source through the app's
/// proxy, some only once the host has refused it. What was refused until then is
/// counted apart, as `refusedFirst`: only from the picture on does it have to
/// have everything.
Future<void> _headerRow(
  WidgetTester tester,
  String name,
  String path, {
  Map<String, String> headers = const {
    'Cookie': 'qoe=1',
    'Origin': 'http://qoe.test',
  },
  bool setsCookie = true,
}) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  for (final MapEntry(key: header, :value) in headers.entries) {
    await _control(tester, 'require', {'header': header, 'value': value});
  }
  if (setsCookie) {
    await _control(tester, 'cookie', {'name': 'qoesrv', 'value': 'kept'});
  }
  await _control(tester, 'host', {'redirect': '1'});
  final since = _serverNowMs();
  final (opened, why) = await _openOrWhy(
    tester,
    path,
    sources: [
      StreamResult(
        url: _url(path),
        source: 'Headers',
        providerName: 'QoE',
        headers: headers,
      ),
    ],
    timeout: const Duration(minutes: 1),
  );
  final tookSecondWay = (QoeLog.latest?.events ?? const <QoeEvent>[]).any(
    (e) =>
        e.kind == QoeEventKind.open &&
        '${e.fields['reason']}'.startsWith('proxy-'),
  );
  final played = <String, Object?>{};
  List<HeaderedRequest>? sincePicture;
  if (opened case (:final playback, :final trace, ttff: _)?) {
    // Without the second that a row begins early: the first way ends right here.
    final pictureAt = _serverNowMs() + 1000;
    await _watch(tester, trace, const Duration(seconds: 30));
    final position = playback.value.position.inMilliseconds;
    final length = playback.value.duration.inMilliseconds;
    final jump = await _seekStep(
      tester,
      trace,
      length * 8 ~/ 10 - position,
      hls: true,
      settledAt: position,
    );
    await _watch(tester, trace, const Duration(seconds: 10));
    played['jump'] = jump.result;
    if (tookSecondWay) sincePicture = await _headeredSince(tester, pictureAt);
    played['leaveMs'] = await _leave(tester);
    trace.dispose();
  }
  final requests = await _headeredSince(tester, since);
  final way = (QoeLog.latest?.events ?? const <QoeEvent>[])
      .where((e) => e.kind == QoeEventKind.engine)
      .lastOrNull
      ?.fields;
  final all = headerMeasures(requests ?? const []);
  _report(name, {
    'ttffMs': opened?.ttff,
    'played': opened != null,
    'failed': why,
    'requestsRead': requests != null,
    ...all,
    if (sincePicture != null) ...{
      'refused': headerMeasures(sincePicture)['refused'],
      'refusedFirst': all['refused'],
    },
    'via': way?['via'],
    'proxyReason': way?['reason'],
    ...played,
  });
}

/// A hostile host's row (P2 Part 1): [path], a 10-minute film, from a host
/// [host] makes hostile; seeks of +60, -30 and +120 s and to 590 s, then up
/// to 150 s for the ended card and 15 s more, in which nothing may reopen
/// it. Reports what recovery did over the whole open, what the host refused,
/// and for HLS the segments no request ever got.
///
/// [lostPart] is where a part of the film begins that [host] never has. Then
/// the film is sent to 15 s before it instead, plays over it, and goes to 590 s
/// from there. That part is none of the segments that nobody got.
Future<void> _hostileRow(
  WidgetTester tester,
  String name,
  String path,
  Map<String, String> host, {
  Duration? lostPart,
}) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _control(tester, 'host', host);
  final since = _serverNowMs();
  final hls = path.endsWith('.m3u8');
  final (opened, why) = await _openOrWhy(tester, path, minutes: 10);
  final fields = <String, Object?>{'host': host, 'played': opened != null};
  if (opened case (:final playback, :final trace, :final ttff)?) {
    await _watch(tester, trace, const Duration(seconds: 5));
    final seeks = <Map<String, Object?>>[];
    var settledAt = playback.value.position.inMilliseconds;
    for (final step in [
      if (lostPart == null) ...const [60000, -30000, 120000] else
        lostPart.inMilliseconds - 15000 - settledAt,
      null,
    ]) {
      final taken = await _seekStep(
        tester,
        trace,
        // The last is to 590 s, 10 s before the end.
        step ?? 590000 - playback.value.position.inMilliseconds,
        hls: hls,
        settledAt: settledAt,
      );
      seeks.add(taken.result);
      settledAt = taken.settledAt;
      if (lostPart != null && step != null) {
        // An engine may ask for the part for half a minute before it says that
        // it is gone, and the app looks for the film's next part from there.
        final behind = lostPart + const Duration(seconds: 20);
        // An engine names the place it opens at before it has anything of it.
        bool plays() =>
            playback.value.moving && playback.value.position >= behind;
        final over = trace.now;
        await _watch(tester, trace, const Duration(seconds: 150), until: plays);
        fields['overLostPartMs'] = plays() ? trace.now - over : null;
      }
    }
    bool carded() => _endedCardIsUp(tester);
    await _watch(tester, trace, const Duration(seconds: 150), until: carded);
    final cardAt = carded() ? trace.now : null;
    await _watch(tester, trace, const Duration(seconds: 15));
    fields.addAll({
      'ttffMs': ttff,
      'seeks': seeks,
      'endedCard': cardAt != null && carded(),
      'afterEnd': [
        if (cardAt != null)
          for (final e in _timedEvents(trace))
            if (e.t >= cardAt &&
                const {'reopen', 'failover', 'error'}.contains(e.kind))
              e.kind,
      ],
      ...recoveryOf(_timedEvents(trace), cut: 0),
      'stalls': trace.stalls().count,
      'finalState': playback.value.phase.name,
    });
    // Recovery's checks over the seeks (chunked-mp4's reopen, P2 Part 2's Task
    // 21).
    _printEvents(name, trace);
    fields['leaveMs'] = await _leave(tester);
    trace.dispose();
  } else {
    // A film that never played: what recovery did before it gave up.
    fields.addAll({
      'failed': why,
      'reopens': [
        for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
          if (e.kind == QoeEventKind.reopen) e.fields,
      ],
    });
    final cause = (QoeLog.latest?.events ?? const <QoeEvent>[])
        .where((e) => e.kind == QoeEventKind.gaveUp)
        .firstOrNull
        ?.fields['cause'];
    fields['gaveUp'] = cause ?? 'never played: $why';
  }
  final requests = await _headeredSince(tester, since);
  _report(name, {
    ...fields,
    'requestsRead': requests != null,
    'refused': refusedBy(requests ?? const []),
    if (hls)
      'segmentsLost': segmentsLost([
        for (final request in requests ?? const <HeaderedRequest>[])
          if (lostPart == null || request.why != 'injected') request,
      ], hasSeekPictures: opened?.playback.capabilities.seekPreviews ?? false),
  });
}

/// The 10-minute film from a [host] that sends it only as a whole, from its
/// start. A place the player holds is there at once. For any other the host
/// would send all of the film up to it, so the app says that it can't go there,
/// and the film plays on. The same steps as [_hostileRow]'s after 40 s of play,
/// each with 4 s behind it; the end is minutes away, and isn't waited for.
Future<void> _wholeRow(
  WidgetTester tester,
  String name,
  Map<String, String> host,
) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _control(tester, 'host', host);
  final (opened, why) = await _openOrWhy(tester, 'prog.mp4', minutes: 10);
  final fields = <String, Object?>{'host': host, 'played': opened != null};
  if (opened case (:final playback, :final trace, :final ttff)?) {
    final screen = find.byType(PlayerScreen);
    final hooks = tester.state(screen) as PlayerScreenTestHooks;
    final words = AppLocalizations.of(tester.element(screen))!
        .playerPlaysFromStartOnly;
    // Whether the words are on the screen, half a second behind a refusal.
    var isSaid = false;
    final say = playback.onRefused;
    playback.onRefused = () {
      say?.call();
      Timer(const Duration(milliseconds: 500), () {
        isSaid = hooks.debugToast?.message == words;
      });
    };
    int at() => playback.value.position.inMilliseconds;
    await _watch(tester, trace, const Duration(seconds: 40));
    final seeks = <Map<String, Object?>>[];
    var settledAt = at();
    for (final step in const [60000, -30000, 120000, null]) {
      isSaid = false;
      final taken = await _seekStep(
        tester,
        trace,
        step ?? 590000 - at(),
        hls: false,
        settledAt: settledAt,
      );
      final from = at();
      await _watch(tester, trace, const Duration(seconds: 4));
      seeks.add({...taken.result, 'said': isSaid, 'playedOnMs': at() - from});
      settledAt = taken.settledAt;
    }
    fields.addAll({
      'ttffMs': ttff,
      'seeks': seeks,
      ...recoveryOf(_timedEvents(trace), cut: 0),
      'stalls': trace.stalls().count,
      'finalState': playback.value.phase.name,
    });
    _printEvents(name, trace);
    fields['leaveMs'] = await _leave(tester);
    trace.dispose();
  } else {
    fields.addAll({'failed': why, 'gaveUp': 'never played: $why'});
  }
  _report(name, fields);
}

/// The TLS 1.3-only host (P2 Part 1): the 10-minute film from the scenario
/// server's TLS port, which offers nothing older, where the target trusts the
/// run's test CA ([_tlsTrust]); 20 s of play, a jump to 5 minutes, and the
/// server's account of each handshake. An engine without TLS 1.3 (Android 7 to
/// 9) gets it through the app's proxy.
Future<void> _tlsRow(WidgetTester tester) async {
  const name = 'tls13-only';
  if (_tlsPort == 0) {
    _skip(name, 'no TLS port (run.sh serves one)');
    return;
  }
  if (_tlsTrust == 'none') {
    _skip(
      name,
      'no trust: only the iOS simulator, Android emulators up to 13 and the VMs '
      'trust the test CA',
    );
    return;
  }
  await _control(tester, 'reset', {'kbps': '30000'});
  final since = _serverNowMs();
  final (opened, why) = await _openOrWhy(
    tester,
    'prog.mp4',
    minutes: 10,
    sources: [
      StreamResult(
        url: 'https://$_host:$_tlsPort/r/$_tag/prog.mp4?qoe=$_tag',
        source: 'TLS 1.3',
        providerName: 'QoE',
      ),
    ],
    timeout: const Duration(minutes: 1),
  );
  final played = <String, Object?>{};
  if (opened case (:final playback, :final trace, ttff: _)?) {
    await _watch(tester, trace, const Duration(seconds: 20));
    final position = playback.value.position.inMilliseconds;
    final jump = await _seekStep(
      tester,
      trace,
      300000 - position,
      hls: false,
      settledAt: position,
    );
    await _watch(tester, trace, const Duration(seconds: 10));
    played['jump'] = jump.result;
    played['leaveMs'] = await _leave(tester);
    trace.dispose();
  }
  final answer = await _control(tester, 'tls', {'since': '$since'});
  final shakes = answer['handshakes'];
  final way = (QoeLog.latest?.events ?? const <QoeEvent>[])
      .where((e) => e.kind == QoeEventKind.engine)
      .lastOrNull
      ?.fields;
  _report(name, {
    'ttffMs': opened?.ttff,
    'played': opened != null,
    'failed': why,
    'via': way?['via'],
    'proxyReason': way?['reason'],
    'trust': _tlsTrust,
    'handshakes': [if (shakes is List) ...shakes.take(10)],
    ...played,
  });
}

/// 127.0.0.1:8090 held before the app's first torrent (P2 Part 1), as another
/// app's TorrServer would hold it: `/echo` answered as one, the rest refused,
/// and a note of any request that brought this app's token. A provisional
/// line says the app died, 2 s before the torrent opens: when it does die,
/// that line is the row's (`report.py` keeps a row's last line).
Future<void> _torrentPortRow(WidgetTester tester) async {
  const name = 'torrent-8090-taken';
  if (!Platform.isAndroid && !Platform.isIOS) {
    _skip(name, 'Android and iOS only: the desktop server moves off 8090');
    return;
  }
  HttpServer? holder;
  try {
    holder = await tester.runAsync(
      () => HttpServer.bind(InternetAddress.loopbackIPv4, 8090),
    );
  } on Object catch (error) {
    _skip(name, '8090 was taken before the row: ${smokeFailure(error)}');
    return;
  }
  var sawToken = false;
  final paths = <String>{};
  holder?.listen((request) {
    paths.add(request.uri.path);
    final token = request.headers.value(FlutterTorrentServer.authTokenHeader);
    if (token != null && token.isNotEmpty) sawToken = true;
    if (request.uri.path == '/echo') {
      request.response.write('MatriX.999 (another app)');
    } else {
      request.response.statusCode = HttpStatus.unauthorized;
    }
    unawaited(request.response.close());
  });
  try {
    print(
      'QOE ${asciiJson({'scenario': name, 'platform': Platform.operatingSystem, 'tag': _tag, 'died': true, 'provisional': true})}',
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await _control(tester, 'reset', {'kbps': '0'});
    final (opened, why) = await _openOrWhy(
      tester,
      'prog.mp4',
      minutes: 15,
      sources: const [
        StreamResult(
          url: _sintelMagnet,
          source: 'Sintel · 1080p · Torrent',
          providerName: 'QoE',
        ),
      ],
      timeout: const Duration(minutes: 3),
    );
    final server = TorrentService().serverUrl;
    int? leave;
    if (opened != null) {
      await _watch(tester, opened.trace, const Duration(seconds: 20));
      leave = await _leave(tester);
      opened.trace.dispose();
    }
    _report(name, {
      'died': false,
      'ttffMs': opened?.ttff,
      'played': opened != null,
      'failed': why,
      'serverPort': server == null ? null : Uri.parse(server).port,
      'holderSawToken': sawToken,
      'holderPaths': paths.take(10).toList(),
      'leaveMs': leave,
    });
  } finally {
    await tester.runAsync(() => holder!.close(force: true));
  }
}

/// [name]'s steps in the scenario server's trigger log since
/// [serverEpochMs] (its clock), once the trigger's `done` step is there:
/// read every 2 s on real time, for [secs] and a minute more of this
/// device's clock, which stands still while a VM is paused. Never pumps: the
/// app may be away.
Future<List<TriggerStep>> _triggerSteps(
  WidgetTester tester,
  String name,
  int serverEpochMs,
  int secs,
) async {
  final waited = Stopwatch()..start();
  var steps = const <TriggerStep>[];
  while (waited.elapsed < Duration(seconds: secs + 60)) {
    await Future<void>.delayed(const Duration(seconds: 2));
    final body = await tester.runAsync(
      () => fetchJson(
        Uri.parse(_url('_control/triggerlog'))
            .replace(queryParameters: {'since': '$serverEpochMs'}),
      ),
    );
    steps = [
      for (final s in triggerStepsOf(body))
        if (s.trigger == name) s,
    ];
    if (steps.any((s) => s.step == 'done')) break;
  }
  return steps;
}

/// Whether the app draws again after a trigger's return: its frames on
/// (resumed, or only inactive, as in PiP) within 15 s, and a frame drawn
/// within 10 s more. It waits on real time, never on a pump, so it can't
/// wait for ever.
Future<bool> _drawingAgain() async {
  final binding = WidgetsBinding.instance;
  final waited = Stopwatch()..start();
  while (!binding.framesEnabled) {
    if (waited.elapsed > const Duration(seconds: 15)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  try {
    await binding.endOfFrame.timeout(const Duration(seconds: 10));
    return true;
  } on TimeoutException {
    return false;
  }
}

/// The controls' own picture-in-picture button, as a viewer presses it; null
/// where they offer none (a television, a desktop).
VoidCallback? _pipButton(WidgetTester tester) =>
    playerHas(tester, PlayerStop.pip)
    ? () => playerControls(tester)!.press(PlayerStop.pip)
    : null;

/// What a trigger row reports of its trigger: each step's name and its time
/// from [cut], the player around it ([awayMeasures], from the `leave` step,
/// or the cut, to the `return` step), and where the device lists them in its
/// `state` steps, the app's process id before and after and whether it was in
/// picture-in-picture.
Map<String, Object?> _triggerFields(
  _Trace trace,
  String name,
  List<TriggerStep> steps, {
  required int cut,
}) {
  int onTrace(int serverMs) =>
      serverMs - _serverClockOffsetMs - trace.startEpochMs;
  final left = steps.where((s) => s.step == 'leave').firstOrNull;
  final back = steps.where((s) => s.step == 'return').firstOrNull;
  final returnAt = back == null ? trace.now : onTrace(back.atMs);
  final events = _timedEvents(trace);
  final pids = [
    for (final s in steps)
      if (s.step == 'state')
        if (s.detail case {'pid': final num pid}) pid.round(),
  ];
  final pinned = [
    for (final s in steps)
      if (s.step == 'state')
        if (s.detail case {'pinned': final bool inPip}) inPip,
  ];
  return {
    'trigger': name,
    'steps': [
      for (final s in steps)
        {'step': s.step, 'afterCutMs': onTrace(s.atMs) - cut},
    ],
    ...awayMeasures(
      samples: trace.published,
      pictures: trace.pictures,
      events: events,
      cut: cut,
      leaveAt: left == null ? cut : onTrace(left.atMs),
      returnAt: returnAt,
      end: trace.now,
      shownAtEnd: trace.playback.value.position.inMilliseconds,
    ),
    if (pids.isNotEmpty) 'pid': {'before': pids.first, 'after': pids.last},
    if (pinned.isNotEmpty) 'pinned': pinned,
  };
}

/// A real-life trigger that sends the app away, or interrupts it, while the
/// HLS ladder plays (research B 2.2, 3.1, 3.3): the scenario server runs
/// [name]'s device steps (`/_control/trigger`), away for [secs], with [query]
/// passed on (`drop`: how long a trigger's own drop of the source's server
/// lasts). Where the app does the leaving itself, picture-in-picture or a
/// minimized window, the row does it here, at the moment the server's log
/// says it.
///
/// While the app may be away the row waits on real time and never pumps: an
/// app that is away draws no frames, and a pump would wait for one for ever.
/// It pumps again only once the trigger log says the device brought it back
/// and the app draws again. A return that never comes fails the row with
/// what the device said, and the run goes on (Review Focus 5); a device that
/// kills the app ends the test process with it, which the runner's watchdogs
/// report.
///
/// - [viewerPause] pauses first, as a viewer does; [playAfter] plays once
///   back;
/// - [pip] puts the player in picture-in-picture as the trigger acts, and
///   [goesSmall] leaves that to the system;
/// - [outage] reports the outage rows' fields as well, the outage counted
///   from the trigger's own drop;
/// - [kbps] is the link's rate; [after] is watched once back.
Future<void> _triggerRow(
  WidgetTester tester,
  String name, {
  required int secs,
  bool viewerPause = false,
  bool playAfter = false,
  bool pip = false,
  bool goesSmall = false,
  bool outage = false,
  String kbps = '8000',
  Map<String, String> query = const {},
  Duration after = const Duration(seconds: 25),
}) async {
  final row = 'trigger-$name';
  // A film that plays goes along in the small window when the app is left, and
  // the other rows are about one that is out of sight.
  await tester.runAsync(
    () => _playerSettings(tester).setShowPip(pip || goesSmall),
  );
  await _control(tester, 'reset', {'kbps': kbps});
  final (playback, trace, ttff) = await _open(tester, 'hls/master.m3u8');
  trace.watchPictures();
  // Past the step-down verdict the emulators' decoders bring on 9-11 s after
  // the first picture: a trigger 10 s in landed in one (research B, finding
  // 5).
  await _watch(tester, trace, const Duration(seconds: 16));
  // Looked for before the trigger is asked: a device without one skips.
  final enterPip = pip ? _pipButton(tester) : null;
  if (pip && enterPip == null) {
    await _leave(tester);
    trace.dispose();
    _skip(row, 'no picture-in-picture on this device');
    return;
  }
  if (viewerPause) {
    unawaited(playback.pause());
    await _watch(tester, trace, const Duration(seconds: 3));
  }
  final cut = trace.now;
  final viewsAtCut = trace.startupViews;
  final asked = await _control(tester, 'trigger', {
    'name': name,
    'secs': '$secs',
    ...query,
  });
  if (asked['ok'] == false) {
    await _leave(tester);
    trace.dispose();
    _skip(row, '${asked['why']}');
    return;
  }
  final askedAt = ((asked['epochMs'] as num?) ?? 0).round();
  final delayMs = ((asked['delayMs'] as num?) ?? 1000).round();
  // The server acts delayMs after its answer, and logs the app's own part of
  // the trigger then: the row does that part at the same moment.
  Object? ownPart;
  if (enterPip != null || name == 'minimize') {
    await Future<void>.delayed(Duration(milliseconds: delayMs));
    try {
      if (enterPip != null) {
        enterPip();
      } else {
        await windowManager.minimize();
        await Future<void>.delayed(Duration(seconds: secs));
        await windowManager.restore();
      }
    } on Object catch (error) {
      ownPart = error;
    }
  }
  final steps = await _triggerSteps(tester, name, askedAt - 2000, secs);
  final back = ownPart == null && triggerReturned(steps);
  if (!back || !await _drawingAgain()) {
    // Nothing more pumps: the app may still be away.
    trace.dispose();
    final why = ownPart != null
        ? 'the app could not do its part: $ownPart'
        : back
        ? 'the app did not draw again'
        : 'the device never brought the app back';
    _report(row, {
      ..._triggerFields(trace, name, steps, cut: cut),
      'secs': secs,
      'ttffMs': ttff,
      'failed': why,
    });
    throw TestFailure('$row: $why: ${describeSteps(steps)}');
  }
  // The row's own play, once the device's steps are done: report.py counts
  // a moving-again limit from it, not from the return.
  final playedAt = playAfter ? trace.now : null;
  if (playAfter) unawaited(playback.play());
  await _watch(tester, trace, after);
  final value = playback.value;
  final end = trace.now;
  final seen = {
    for (final x in trace.statuses)
      if (x.t >= cut) x.label,
  };
  // What the return did, when its numbers say nothing did (the TV's
  // trigger-home-paused, P2 Part 2's Task 21).
  _printAfterCut(row, trace, _timedEvents(trace), cut);
  final fields = <String, Object?>{
    ..._triggerFields(trace, name, steps, cut: cut),
    // The HLS ladder: how far off its spot a return may land goes by it.
    'media': 'hls',
    'secs': secs,
    'ttffMs': ttff,
    ...trace.stallFields(from: cut),
    'startupViews': trace.startupViews - viewsAtCut,
    'statusSeen': [...seen]..sort(),
    'playingAtEnd': value.isPlaying && !value.stalled,
    'finalState': value.phase.name,
    'endPosMs': value.position.inMilliseconds,
    if (playedAt != null) 'playedAfterCutMs': playedAt - cut,
  };
  if (outage) {
    final requests = await _servedSince(
      tester,
      trace.startEpochMs + _serverClockOffsetMs,
    );
    final drop = triggerDrop(steps);
    fields.addAll({
      'requestsRead': requests != null,
      ...outageMeasures(
        pictures: trace.pictures,
        statusSeen: seen,
        events: _timedEvents(trace),
        requests: requests ?? const <ServedRequest>[],
        cut: cut,
        end: end,
        traceEpochMs: trace.startEpochMs,
        serverOffsetMs: _serverClockOffsetMs,
        outageStartMs: drop?.atMs ?? askedAt + delayMs,
        outageMs: drop?.ms ?? secs * 1000,
        media: 'hls',
        pathPrefix: _mediaPrefix('hls/master.m3u8'),
      ),
    });
  }
  final leave = await _leave(tester);
  trace.dispose();
  _report(row, {...fields, 'leaveMs': leave});
}

/// A live smoke source's seek (spec 8), as `live-hls-seek` makes it: 30 s
/// back in its window through the controls, then LIVE; or why the window
/// allowed none.
Future<Map<String, Object?>> _liveStepBack(
  WidgetTester tester,
  _Trace trace,
) async {
  final playback = trace.playback;
  // The live streams the smoke knows list segments of 2-10 s.
  const segment = Duration(seconds: 6);
  final window = LiveWindow.of(playback.value);
  if (window == null) return {'step': -30, 'skipped': 'no live window'};
  final back = window.step(const Duration(seconds: -30));
  final controls = playerControls(tester);
  if (back == null || controls == null) {
    return {'step': -30, 'skipped': 'no room 30 s back'};
  }
  final target =
      playback.value.position + window.length * (back - window.fraction);
  final at = trace.now;
  controls.controller.seekInLiveWindow(back);
  await _watch(tester, trace, const Duration(seconds: 15));
  final landed = trace.landing(
    at,
    target.inMilliseconds,
    early: segment.inMilliseconds,
  );
  final liveAt = trace.now;
  controls.press(PlayerStop.goLive);
  await _watch(tester, trace, const Duration(seconds: 15));
  return {
    'step': -30,
    'resumeMs': landed?.$1,
    'landedOffMs': landed == null ? null : landed.$2 - target.inMilliseconds,
    'liveMs': trace.now - liveAt,
    'behindAfterLiveMs': LiveWindow.of(playback.value)?.behind.inMilliseconds,
  };
}

/// One smoke source (research B 3.4): its links ([smokeLinks]) opened for an
/// address of its own on the scenario server, never played, so no history
/// resumes a later run; 10 s of play; seeks of +10, +60 and -30 s, or for a
/// live window 30 s back and LIVE; an audio switch when the engine lists two
/// tracks or more; two minutes of play; the leave. Its line names the link
/// by its host alone, and a failure by its first line; nothing it does fails
/// the row.
Future<void> _smokeOne(
  WidgetTester tester,
  ProviderContainer container,
  SmokeSource source,
) async {
  final name = 'smoke-${source.id}';
  _tag = '$name-${DateTime.now().millisecondsSinceEpoch}';
  _lastTrace = null;
  _lastLeaveBlockMs = null;
  final fields = <String, Object?>{'kind': source.kind.name};
  Future<void> Function()? undo;
  try {
    // A local source plays the scenario server's HLS film, at this source's
    // own address.
    final (links, undoInstalls) = await smokeLinks(
      tester,
      container,
      source,
      media: Uri.parse(_url('hls/master.m3u8')),
    );
    undo = undoInstalls;
    if (links.isEmpty) throw StateError('no links');
    final torrent = links.first.url.startsWith('magnet:');
    final (playback, trace, ttff) = await _open(
      tester,
      'smoke/${source.id}',
      live: source.live,
      sources: links,
      timeout: Duration(minutes: torrent ? 3 : 2),
    );
    // The link that played: the open the first picture came from.
    final opened = (QoeLog.latest?.events ?? const <QoeEvent>[])
        .where((e) => e.kind == QoeEventKind.open)
        .lastOrNull;
    final index = opened?.fields['sourceIndex'];
    final link = links[index is int && index < links.length ? index : 0];
    fields['host'] = smokeHost(link.url);
    final handed = (QoeLog.latest?.events ?? const <QoeEvent>[])
        .where((e) => e.kind == QoeEventKind.engine)
        .lastOrNull;
    fields['proxied'] = handed?.fields['via'] != null;
    fields['ttffMs'] = ttff;
    await _watch(tester, trace, const Duration(seconds: 10));
    if (source.live) {
      fields['seeks'] = [await _liveStepBack(tester, trace)];
    } else {
      final seeks = <Map<String, Object?>>[];
      var settledAt = playback.value.position.inMilliseconds;
      for (final step in const [10000, 60000, -30000]) {
        // The public streams' segments run 6-11 s.
        final taken = await _seekStep(
          tester,
          trace,
          step,
          hls: link.quality == 0 || link.url.toLowerCase().contains('.m3u8'),
          settledAt: settledAt,
          segmentMs: 12000,
        );
        seeks.add(taken.result);
        settledAt = taken.settledAt;
      }
      fields['seeks'] = seeks;
    }
    final audio = _tracksOf(playback, TrackType.audio);
    final subtitles = _tracksOf(playback, TrackType.text);
    fields['audioTracks'] = audio.length;
    fields['subtitleTracks'] = subtitles.length;
    fields['switch'] = audio.length < 2
        ? {'tracks': audio.length}
        : {
            'tracks': audio.length,
            ...await _switchOnce(tester, trace, audio: true),
          };
    final playFrom = trace.now;
    await _watch(tester, trace, const Duration(minutes: 2));
    fields.addAll({
      'heights': {
        'seen': [
          ...{
            for (final x in trace.samples)
              if (x.h > 0) x.h.round(),
          },
        ],
        'end': playback.value.videoSize?.height.round(),
      },
      ...trace.stallFields(from: playFrom),
      'events': smokeEvents(_timedEvents(trace)),
      'plan': _plan(),
      'maxRssMb': trace.maxRss ~/ (1 << 20),
    });
    fields['leaveMs'] = await _leave(tester);
    trace.dispose();
    // Read after the leave: the screen's end says whether it gave up.
    final verdict = smokeVerdict([
      for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
        (kind: e.kind.name, fields: e.fields),
    ]);
    _report(name, {...fields, 'verdict': verdict});
  } on Object catch (error) {
    if (_player.evaluate().isNotEmpty) {
      try {
        await _leave(tester);
      } on Object {
        // The line says what failed first.
      }
    }
    final trace = _lastTrace;
    trace?.dispose();
    final verdict = 'failed: ${smokeFailure(error)}';
    if (trace == null) {
      // Nothing opened: the last source's open fields would mislead.
      print(
        'QOE ${asciiJson({'scenario': name, 'platform': Platform.operatingSystem, 'engine': _engineName(), 'tag': _tag, ...fields, 'verdict': verdict})}',
      );
    } else {
      _report(name, {
        ...fields,
        // What the screen did before the failure, so the line can be read:
        // the heights it showed and its reopens, waits and errors.
        'heights': {
          'seen': [
            ...{
              for (final x in trace.samples)
                if (x.h > 0) x.h.round(),
            },
          ],
        },
        'events': smokeEvents(_timedEvents(trace)),
        'verdict': verdict,
      });
    }
  } finally {
    // What the app reported while this source ran is in its line, not a
    // failure of the row.
    tester.takeException();
    await undo?.call();
  }
}

/// The real-world smoke (spec 7.2; research B 1, 3.4): the public streams,
/// then the day's sources the scenario server serves from its git-ignored
/// file (`/_control/smoke`), one `smoke-<id>` line each. Recorded, not gated.
Future<void> _smoke(WidgetTester tester) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final body = await tester.runAsync(
    () => fetchJson(Uri.parse(_url('_control/smoke'))),
  );
  final day = parseSmokeSources(body);
  for (final skipped in day.skipped) {
    _skip('smoke-${skipped.id}', skipped.why);
  }
  for (final source in [...publicSmokeStreams, ...day.sources]) {
    await _smokeOne(tester, container, source);
  }
}

/// How long a live stream plays until the player shows a window to go back in.
/// mpv goes back only in what it has read, so there the window grows meanwhile.
final _untilWindow = Duration(seconds: filmHasItsWindow ? 45 : 6);

Future<void> main() async {
  _asked = _only == 'ask';
  if (_run && _asked && !await _askForRows()) {
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();
    testWidgets('the rows', (_) async {
      fail('The scenario server never said which rows to run.');
    });
    return;
  }

  // Frames as the app gets them outside a test. The default policy draws only
  // when the test pumps (every 250 ms here), which made every step that waits
  // for a frame look up to 250 ms slower.
  bindForFilms();
  if (filmHasItsWindow) {
    MpvWithLog.keep();
    // mpv's engine takes no more than the largest screen needs. A VM that nobody
    // has touched has 1024 x 768, where 480 lines are enough: no row could tell
    // whether the best quality plays, or step down from it.
    withScreen(const ui.Size(1920, 1080));
  }
  // For the whole run, and so ahead of every player it opens.
  debugEngineReportTap = (report) => _lastTrace?.onReport(report);

  // The first open after the app starts pays for cold code paths, so it is
  // measured on its own and kept out of the warm numbers.
  _scenario('warmup', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final attempts = <Object?>[];
    for (var i = 0; i < 3; i++) {
      _tag = 'warmup$i-${DateTime.now().millisecondsSinceEpoch}';
      try {
        final (_, trace, ttff) = await _open(tester, 'prog.mp4');
        await _watch(tester, trace, const Duration(seconds: 5));
        await _leave(tester);
        trace.dispose();
        attempts.add(ttff);
        break;
      } on TestFailure catch (e) {
        attempts.add('failed: ${e.message?.split('On screen: ').last}');
        await _leave(tester);
      }
    }
    _report('warmup', {
      'attempts': attempts,
      'ttffMs': attempts.last is int ? attempts.last : null,
    });
  });

  _scenario(
    'start-mp4-8M',
    (t) => _startup(t, 'start-mp4-8M', 'prog.mp4', '8000'),
  );
  _scenario(
    'start-mkv-8M',
    (t) => _startup(t, 'start-mkv-8M', 'prog.mkv', '8000'),
  );
  _scenario(
    'start-hls-8M',
    (t) => _startup(t, 'start-hls-8M', 'hls/master.m3u8', '8000'),
  );
  _scenario(
    'start-mp4-30M',
    (t) => _startup(t, 'start-mp4-30M', 'prog.mp4', '30000'),
  );
  // An IPTV-style channel: every connection gets its own live encoder.
  _scenario(
    'live-ts-start',
    (t) => _startup(t, 'live-ts-start', 'live.ts', '30000', live: true),
  );

  for (final (name, path, kbps, host) in const [
    ('resume-mp4-8M', 'prog.mp4', '8000', <String, String>{}),
    ('resume-hls-8M', 'hls/master.m3u8', '8000', <String, String>{}),
    // Its host ignores Range once the place is stored: the film has to play
    // all the same, from its start.
    ('resume-norange-mp4', 'prog.mp4', '30000', {'norange': '1'}),
  ]) {
    _scenario(name, (tester) async {
      await _control(tester, 'reset', {'kbps': '30000'});
      final (first, firstTrace, _) = await _open(tester, path);
      final seekAt = firstTrace.now;
      unawaited(first.seekTo(const Duration(seconds: 180)));
      // Until the seek has landed and played a little, so the history holds
      // 3 min.
      await pumpUntil(
        tester,
        () => first.value.position >= const Duration(seconds: 183),
        what: 'the seek to 3 min',
        timeout: const Duration(seconds: 60),
      );
      final seekMs = firstTrace.now - seekAt;
      final savedAt = first.value.position.inMilliseconds;
      await _leave(tester);
      firstTrace.dispose();
      await _control(tester, 'reset', {'kbps': kbps});
      if (host.isNotEmpty) await _control(tester, 'host', host);
      final (_, trace, ttff) = await _open(tester, path);
      await _watch(tester, trace, const Duration(seconds: 8));
      final leave = await _leave(tester);
      trace.dispose();
      _report(name, {
        'ttffMs': ttff,
        'savedAtMs': savedAt,
        'seekTo180Ms': seekMs,
        'stalls': trace.stalls().count,
        'leaveMs': leave,
      });
    });
  }

  _scenario(
    'seeks-mp4-30M',
    (t) => _seeks(t, 'seeks-mp4-30M', 'prog.mp4', '30000', dwellBack: true, [
      10000,
      60000,
      -10000,
      -60000,
    ]),
  );
  _scenario(
    'seeks-mp4-8M',
    (t) => _fromElsewhere(
      () => _seeks(t, 'seeks-mp4-8M', 'prog.mp4', '8000', dwellBack: true, [
        10000,
        60000,
        -10000,
        -60000,
      ]),
    ),
  );
  _scenario(
    'seeks-hls-8M',
    (t) => _seeks(t, 'seeks-hls-8M', 'hls/master.m3u8', '8000', [
      10000,
      60000,
      -60000,
    ]),
  );
  // Spec 7.2's seeks at 30 Mbit/s for HLS, with the -10 s step the 8 Mbit/s
  // row never took (research A 5.2).
  _scenario(
    'seeks-hls-30M',
    (t) => _seeks(t, 'seeks-hls-30M', 'hls/master.m3u8', '30000', [
      10000,
      60000,
      -10000,
      -60000,
    ]),
  );

  for (final (name, kbps) in const [
    ('storm-mp4-30M', '30000'),
    ('storm-mp4-8M', '8000'),
  ]) {
    _scenario(name, (tester) => _storm(tester, name, kbps));
  }

  _scenario('weak-hls-3500', (tester) async {
    await _control(tester, 'reset', {'kbps': '3500'});
    final (playback, trace, ttff) = await _open(tester, 'hls/master.m3u8');
    final from = trace.now;
    await _watch(tester, trace, const Duration(seconds: 90));
    // 75 s is the baseline's window; 90 s is the spec's target's.
    final s75 = trace.stalls(from: from, until: from + 75000);
    final s90 = trace.stalls(from: from, until: from + 90000);
    final leave = await _leave(tester);
    trace.dispose();
    _report('weak-hls-3500', {
      'ttffMs': ttff,
      'stalls': s75.count,
      'stalledMs': s75.ms,
      'stalls90': s90.count,
      'stalledMs90': s90.ms,
      // The spec's target is a stall in 90 s: the stalls as seen count there.
      ...trace.stallFields(from: from, until: from + 90000),
      'height': playback.value.videoSize?.height,
      'leaveMs': leave,
    });
  });

  // 30 s at 3 Mbit/s, under the 720p rung with its audio (3.1), then back
  // to 30.
  _scenario('collapse-hls', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (playback, trace, ttff) = await _open(tester, 'hls/master.m3u8');
    await _watch(tester, trace, const Duration(seconds: 15));
    final cut = trace.now;
    await _control(tester, 'schedule', {'steps': '0:3000,30:30000'});
    await _watch(tester, trace, const Duration(seconds: 75));
    final s = trace.stalls(from: cut);
    final heights = [
      for (final x in trace.samples)
        if (x.t >= cut && x.t <= cut + 30000 && x.h > 0) x.h,
    ];
    final leave = await _leave(tester);
    trace.dispose();
    _report('collapse-hls', {
      'ttffMs': ttff,
      'stalls': s.count,
      'stalledMs': s.ms,
      ...trace.stallFields(from: cut),
      'minHeight': heights.isEmpty
          ? null
          : heights.reduce((a, b) => a < b ? a : b),
      'heightAtEnd': playback.value.videoSize?.height,
      'leaveMs': leave,
    });
  });

  // The spec's 20 s outages (7.2). A 20 s drop must be over well inside the
  // window: the file plays some 51 s of read-ahead first.
  for (final (name, path, cmd) in const [
    ('drop20-mp4', 'prog.mp4', 'drop'),
    ('stall20-hls', 'hls/master.m3u8', 'stall'),
    ('drop20-hls', 'hls/master.m3u8', 'drop'),
  ]) {
    _scenario(name, (t) => _outage(t, name, path, cmd: cmd, secs: 20));
  }

  // The spec's longer outages (7.2): past the buffer, so recovery waits over
  // the picture, and two minutes with no source used up.
  for (final (name, path, secs, after) in const [
    ('drop60-mp4', 'prog.mp4', 60, Duration(seconds: 120)),
    ('drop60-hls', 'hls/master.m3u8', 60, Duration(seconds: 120)),
    ('outage120-hls', 'hls/master.m3u8', 120, Duration(seconds: 180)),
  ]) {
    _scenario(
      name,
      (t) => _outage(t, name, path, cmd: 'drop', secs: secs, after: after),
    );
  }

  // Two minutes offline (spec 7.2): the server takes the phone emulator off
  // its cellular link through adb. A Mac, a simulator or a VM shares its
  // network with the server, so only Android can be cut off alone.
  _scenario('offline-120', (tester) async {
    if (!Platform.isAndroid) {
      _skip('offline-120', 'Android only: this device shares the network');
      return;
    }
    await _outage(
      tester,
      'offline-120',
      'hls/master.m3u8',
      cmd: 'offline',
      secs: 120,
      after: const Duration(seconds: 180),
    );
  });

  // Spec 2's other answers, on a device: a source that refuses a film which has
  // played is asked for up to a minute before the next one's turn; a busy one is
  // waited out as Retry-After asks; a host that stays down while another answers
  // is left after 30 s; a live stream reconnects over its picture.
  // The first three on a 10 Mbit/s link: an engine that loads minutes ahead
  // would play the row out on what a faster one had brought by the cut.
  _scenario(
    'gone403-2src',
    (t) => _outage(
      t,
      'gone403-2src',
      'hls/master.m3u8',
      cmd: 'status',
      secs: 150,
      query: {'code': '403'},
      // It goes over a minute after the picture stands, and not after the cut.
      after: const Duration(seconds: 120),
      twoSources: true,
      kbps: '10000',
    ),
  );
  _scenario(
    'busy503-ra',
    (t) => _outage(
      t,
      'busy503-ra',
      'hls/master.m3u8',
      cmd: 'status',
      // Longer than an engine waits for a single part, and long enough for one
      // check of recovery's. The film has something loaded, and may stand for a
      // minute behind that: this is its only source.
      secs: 55,
      query: {'code': '503', 'retryAfter': '4'},
      kbps: '10000',
    ),
  );
  _scenario(
    'hostdown-2src',
    (t) => _outage(
      t,
      'hostdown-2src',
      'hls/master.m3u8',
      cmd: 'drop',
      secs: 120,
      after: const Duration(seconds: 100),
      twoSources: true,
      kbps: '10000',
    ),
  );
  _scenario(
    'live-drop20',
    (t) => _outage(
      t,
      'live-drop20',
      'live/index.m3u8',
      cmd: 'drop',
      secs: 20,
      live: true,
    ),
  );

  _scenario(
    'switch-audio-mkv',
    (t) => _switch(t, 'switch-audio-mkv', 'prog.mkv', audio: true),
  );
  _scenario(
    'switch-audio-hls',
    (t) => _switch(t, 'switch-audio-hls', 'hls/master.m3u8', audio: true),
  );
  _scenario(
    'switch-subs-mkv',
    (t) => _switch(t, 'switch-subs-mkv', 'prog.mkv', audio: false),
  );

  _scenario('memory-mp4-30M', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (playback, trace, ttff) = await _open(tester, 'prog.mp4');
    await _watch(tester, trace, const Duration(seconds: 60));
    final end = await _memoryEnd(trace);
    final leave = await _leave(tester);
    trace.dispose();
    _printEvents('memory-mp4-30M', trace);
    _report('memory-mp4-30M', {
      ...end,
      'ttffMs': ttff,
      'maxRssMb': trace.maxRss ~/ (1 << 20),
      'rssAtOpenMb': trace.rssAtOpen ~/ (1 << 20),
      'growthMb': (trace.maxRss - trace.rssAtOpen) ~/ (1 << 20),
      'plan': _plan(),
      'leaveMs': leave,
    });
  });

  // A film played to its end (P1 Part 3 review, finding 1): every backend
  // follows the end with a stop, which must leave the ended card up and
  // reopen nothing.
  _scenario('end-mp4', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (playback, trace, ttff) = await _open(
      tester,
      'prog.mp4',
      minutes: 10,
    );
    unawaited(playback.seekTo(const Duration(seconds: 594)));
    bool carded() => _endedCardIsUp(tester);
    await _watch(tester, trace, const Duration(seconds: 30), until: carded);
    final cardedAtEnd = carded();
    // What follows the end: nothing may reopen it.
    await pumpFor(tester, const Duration(seconds: 15));
    final afterEnd = [
      for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (e.kind == QoeEventKind.reopen ||
            e.kind == QoeEventKind.failover ||
            e.kind == QoeEventKind.error)
          e.kind.name,
    ];
    final stillCarded = carded();
    final leave = await _leave(tester);
    trace.dispose();
    _report('end-mp4', {
      'ttffMs': ttff,
      'endedCard': cardedAtEnd && stillCarded,
      'afterEnd': afterEnd,
      'finalState': playback.value.phase.name,
      'leaveMs': leave,
    });
  });

  // The 4K-class file, with its runtime known (3 minutes), so the buffer rule
  // works from its real bitrate. The link outruns the file.
  _scenario('memory-4k', (tester) async {
    await _control(tester, 'reset', {'kbps': '60000'});
    final (playback, trace, ttff) = await _open(
      tester,
      'big4k.mp4',
      minutes: 3,
    );
    await _watch(tester, trace, const Duration(seconds: 60));
    final end = await _memoryEnd(trace);
    final leave = await _leave(tester);
    trace.dispose();
    _printEvents('memory-4k', trace);
    _report('memory-4k', {
      ...end,
      'ttffMs': ttff,
      'maxRssMb': trace.maxRss ~/ (1 << 20),
      'rssAtOpenMb': trace.rssAtOpen ~/ (1 << 20),
      'growthMb': (trace.maxRss - trace.rssAtOpen) ~/ (1 << 20),
      'plan': _plan(),
      'height': playback.value.videoSize?.height,
      'stalls': trace.stalls().count,
      'leaveMs': leave,
    });
  });

  // A 4K film from a host that holds each connection to 8 Mbit/s (P2 Part 2,
  // Task 9): one read can't keep up with its 21 Mbit/s, several at once can
  // (decision D1). Opened as memory-4k opens it, and watched 90 s: the player
  // finds out about the host, in the one wait it may have. Then the film is
  // opened once more, at an address of its own, so that it starts at 0. By then
  // the host is known. report.py counts the reads at once from the server's
  // log, those of the second open by its `again`.
  _scenario('connrate-4k', (tester) async {
    await _control(tester, 'reset', {'kbps': '0'});
    await _control(tester, 'host', {'connrate': '8000'});
    final (playback, trace, ttff) = await _fromElsewhere(
      () => _open(tester, 'big4k.mp4', minutes: 3),
    );
    final firstFrame = trace.now;
    await _watch(tester, trace, const Duration(seconds: 90));
    final waits = trace.waits(from: firstFrame);
    final height = playback.value.videoSize?.height;
    final leave = await _leave(tester);
    trace.dispose();
    _printEvents('connrate-4k', trace);
    final row = _rowOf('connrate-4k', {
      'ttffMs': ttff,
      'visibleStallsAfterStart': waits.count,
      'stalledAfterStartMs': waits.ms,
      'height': height,
      'leaveMs': leave,
    });
    final (_, again, againTtff) = await _fromElsewhere(
      () => _open(tester, 'big4k.mp4?again=1', minutes: 3),
    );
    final againFrom = again.now;
    await _watch(tester, again, const Duration(seconds: 45));
    final againWaits = again.waits(from: againFrom);
    await _leave(tester);
    again.dispose();
    _printEvents('connrate-4k again', again);
    _line(
      asciiJson({
        ...row,
        'againTtffMs': againTtff,
        'againStalls': againWaits.count,
        'againStalledMs': againWaits.ms,
      }),
    );
  });

  // The two hosts that connrate-4k's isn't: one that answers late and gives
  // each request little at first, as some file hosts do, and one that gives all
  // it can at once. Neither has a limit for each connection, so the film has to
  // stay on the one it plays from ([_narrowOnce]).
  _scenario(
    'slowstart-4k',
    whenAsked: true,
    (tester) => _narrowOnce(tester, 'slowstart-4k', {
      'ttfb': '1000',
      'ramp': '0-0.4-2-4.5-9.9-13.6MB',
    }),
  );
  _scenario(
    'plain-4k',
    whenAsked: true,
    (tester) => _narrowOnce(tester, 'plain-4k', const {}),
  );
  // A host that gives each connection its speed for life, by lot: one in eight
  // 35 MB/s, the others 0.4, which is a sixth of what the film needs. The first
  // eight are slow, or the first eleven.
  for (final (row, seed) in const [('lot-4k', '4'), ('lotlate-4k', '1')]) {
    _scenario(
      row,
      whenAsked: true,
      (tester) => _badDraw(tester, row, seed: seed),
    );
  }
  for (final (row, dead) in const [
    ('rested-4k', false),
    ('resteddead-4k', true),
  ]) {
    _scenario(
      row,
      whenAsked: true,
      (tester) => _longPause(tester, row, dead: dead),
    );
  }

  // The TV's UI while the player loads as fast as it can (P2 Part 2, Task 9):
  // a seek far past anything fetched, on a link with no limit, and the longest
  // the Dart event loop then went without a timer over 15 s; prog.mp4 and
  // big4k.mp4. The TV only: its CPU is the weakest. report.py judges the row by
  // this name, in saved runs too.
  _scenario('loader-burst-ui', (tester) async {
    final profile = await _container!.read(deviceProfileProvider.future);
    if (!profile.isTv) {
      _skip('loader-burst-ui', 'the television only');
      return;
    }
    final pauses = <String, int>{};
    for (final (file, minutes) in const [('prog.mp4', 10), ('big4k.mp4', 3)]) {
      await _control(tester, 'reset', {'kbps': '0'});
      final (playback, trace, _) = await _open(tester, file, minutes: minutes);
      await _watch(tester, trace, const Duration(seconds: 3));
      final clock = Stopwatch()..start();
      var last = 0, longest = 0;
      final ticker = Timer.periodic(const Duration(milliseconds: 8), (_) {
        final now = clock.elapsedMilliseconds;
        if (now - last > longest) longest = now - last;
        last = now;
      });
      // Three quarters in: nothing there is fetched yet.
      unawaited(playback.seekTo(playback.value.duration * 3 ~/ 4));
      await _watch(tester, trace, const Duration(seconds: 15));
      ticker.cancel();
      pauses[file] = longest;
      await _leave(tester);
      trace.dispose();
    }
    _report('loader-burst-ui', {
      'uiPauseMs': pauses.values.reduce(max),
      'pauses': pauses,
    });
  });

  _scenario('live-hls-start', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    await _startLiveFeed(tester, 'hls', 6);
    final (playback, trace, ttff) = await _open(
      tester,
      'live/index.m3u8',
      live: true,
    );
    final behind = await _behindRealTime(tester, _pushEpochMs + ttff);
    await _watch(tester, trace, const Duration(seconds: 20));
    final windowMs = playback.value.duration.inMilliseconds;
    final fraction = playback.value.windowFraction;
    final leave = await _leave(tester);
    trace.dispose();
    _report('live-hls-start', {
      'liveDelayMs': kLiveDelayMs,
      'ttffMs': ttff,
      'behindRealTimeMs': behind,
      'stalls': trace.stalls().count,
      'height': playback.value.videoSize?.height,
      'windowMs': windowMs,
      'fraction': fraction,
      'leaveMs': leave,
    });
  });

  // What the live delay (spec 1.9) is chosen on: a link that dips to
  // 1.5 Mbit/s for 2 s in every 6, and stops for 3 s once.
  _scenario('live-hls-jitter', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    await _startLiveFeed(tester, 'hls', 6);
    await _control(tester, 'schedule', {
      'steps': [for (var i = 0; i < 25; i++) '${i * 6}:6000,${i * 6 + 4}:1500']
          .join(','),
    });
    final (playback, trace, ttff) = await _open(
      tester,
      'live/index.m3u8',
      live: true,
    );
    final behind = await _behindRealTime(tester, _pushEpochMs + ttff);
    final from = trace.now;
    await _watch(tester, trace, const Duration(seconds: 40));
    await _control(tester, 'stall', {'secs': '3'});
    await _watch(tester, trace, const Duration(seconds: 50));
    final s = trace.stalls(from: from);
    final after = trace.statesAfter(from);
    final playingAtEnd = playback.value.isPlaying && !playback.value.stalled;
    final leave = await _leave(tester);
    trace.dispose();
    _report('live-hls-jitter', {
      'liveDelayMs': kLiveDelayMs,
      'ttffMs': ttff,
      'behindRealTimeMs': behind,
      'stalls': s.count,
      'stalledMs': s.ms,
      ...trace.stallFields(from: from),
      'endedOrError': after.endedOrError,
      'startupViews': trace.startupViews,
      'playingAtEnd': playingAtEnd,
      'leaveMs': leave,
    });
  });

  // Android only, and only when asked: the host kills the codec service 12 s
  // after this scenario's first request (Task 12 of the P1 plan), and the
  // screen reopens decoding in software.
  _scenario('codec-death', whenAsked: true, (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (playback, trace, ttff) = await _open(tester, 'prog.mp4');
    final from = trace.now;
    await _watch(tester, trace, const Duration(seconds: 75));
    final reopens = [
      for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (e.kind == QoeEventKind.reopen) e.fields['reason'],
    ];
    var lastMove = -1;
    final after = trace.samples.where((x) => x.t >= from).toList();
    for (var i = 1; i < after.length; i++) {
      if (after[i].pos > after[i - 1].pos) lastMove = after[i].t - from;
    }
    final playingAtEnd = playback.value.isPlaying && !playback.value.stalled;
    final leave = await _leave(tester);
    trace.dispose();
    _report('codec-death', {
      'ttffMs': ttff,
      'reopens': reopens,
      'playingAtEnd': playingAtEnd,
      'lastMoveMs': lastMove,
      'height': playback.value.videoSize?.height,
      'leaveMs': leave,
    });
  });

  // Spec section 8, through the screen's own path (the controls' callbacks):
  // 30 s back in a two-minute window, then LIVE.
  _scenario('live-hls-seek', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    // A minute of window, so 30 s back has room behind the start delay.
    await _startLiveFeed(tester, 'hls-long', 15);
    final (playback, trace, ttff) = await _open(
      tester,
      'live/index.m3u8',
      live: true,
    );
    await _watch(tester, trace, _untilWindow);
    const segment = Duration(seconds: 4);
    final window = LiveWindow.of(playback.value);
    if (window == null) throw TestFailure('no live window was reported');
    final controls = playerControls(tester)!;
    final back = window.step(const Duration(seconds: -30));
    if (back == null) throw TestFailure('no room 30 s back');
    final target =
        playback.value.position + window.length * (back - window.fraction);
    final at = trace.now;
    controls.controller.seekInLiveWindow(back);
    await _watch(tester, trace, const Duration(seconds: 15));
    final landed = trace.landing(
      at,
      target.inMilliseconds,
      early: segment.inMilliseconds,
    );
    final behindAfterSeek = LiveWindow.of(playback.value)?.behind;

    final liveAt = trace.now;
    playerControls(tester)!.press(PlayerStop.goLive);
    await _watch(tester, trace, const Duration(seconds: 15));
    final behindAfterLive = LiveWindow.of(playback.value)?.behind;
    final reopens = [
      for (final e in QoeLog.latest?.events ?? const <QoeEvent>[])
        if (e.kind == QoeEventKind.reopen) e.fields['reason'],
    ];
    final leave = await _leave(tester);
    trace.dispose();
    _report('live-hls-seek', {
      'ttffMs': ttff,
      'windowMs': window.length.inMilliseconds,
      'stepMs': (window.length * (back - window.fraction)).inMilliseconds,
      'resumeMs': landed?.$1,
      'landedOffMs': landed == null ? null : landed.$2 - target.inMilliseconds,
      'behindAfterSeekMs': behindAfterSeek?.inMilliseconds,
      'liveMs': trace.now - liveAt,
      'behindAfterLiveMs': behindAfterLive?.inMilliseconds,
      'reopens': reopens,
      'stalls': trace.stalls().count,
      'leaveMs': leave,
    });
  });

  // Spec section 8: how far behind live a stream is before and after a pause.
  _scenario('live-hls-pause', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    // Half a minute of list: a shorter one is no window for the player, and
    // then nothing says how far behind live it is.
    await _startLiveFeed(tester, 'hls-long', 8);
    final (playback, trace, ttff) = await _open(
      tester,
      'live/index.m3u8',
      live: true,
    );
    await _watch(tester, trace, _untilWindow);
    final before = LiveWindow.of(playback.value)?.behind;
    unawaited(playback.pause());
    await _watch(tester, trace, const Duration(seconds: 15));
    final resumeAt = trace.now;
    unawaited(playback.play());
    await _watch(tester, trace, const Duration(seconds: 10));
    final after = LiveWindow.of(playback.value)?.behind;
    final leave = await _leave(tester);
    trace.dispose();
    _report('live-hls-pause', {
      'ttffMs': ttff,
      'behindBeforeMs': before?.inMilliseconds,
      'behindAfterMs': after?.inMilliseconds,
      'stalls': trace.stalls(from: resumeAt).count,
      ...trace.stallFields(from: resumeAt),
      'leaveMs': leave,
    });
  });

  // Users' reports of v2.9.0 (2026-10-21): live streams and DASH played a low
  // rendition on Auto, and a DASH stream had no Quality tab.
  _scenario(
    'live-hls-ladder',
    (tester) => _ladderRow(
      tester,
      'live-hls-ladder',
      'live/master.m3u8',
      feed: 'hls-ladder',
    ),
  );
  _scenario(
    'live-dash-ladder',
    (tester) => _ladderRow(
      tester,
      'live-dash-ladder',
      'live/manifest.mpd',
      feed: 'dash-ladder',
    ),
  );
  _scenario(
    'dash-ladder',
    (tester) => _ladderRow(tester, 'dash-ladder', 'dash/manifest.mpd'),
  );

  // Spec 7.2's Pause row: three minutes paused, then play, the picture moving
  // again within 0.3 s and no false end. HLS with its audio apart, the case
  // where the video once stayed away after minutes paused (research B,
  // finding 12): the decoder's count tells a frozen picture under sound.
  _scenario('pause-180', (tester) async {
    await _control(tester, 'reset', {'kbps': '8000'});
    final (playback, trace, ttff) = await _open(tester, 'hls/master.m3u8');
    trace.watchPictures();
    await _watch(tester, trace, const Duration(seconds: 12));
    unawaited(playback.pause());
    await _watch(tester, trace, const Duration(minutes: 3));
    final pausedAt = playback.value.position.inMilliseconds;
    final playAt = trace.now;
    unawaited(playback.play());
    await _watch(tester, trace, const Duration(seconds: 60));
    final resumed = trace.landing(playAt, pausedAt, early: 7000);
    final native = trace.heard(playAt, pausedAt, segmentMs: 6000);
    final after = trace.statesAfter(playAt);
    final motion = pictureMotion(trace.pictures, from: playAt, end: trace.now);
    final leave = await _leave(tester);
    trace.dispose();
    _report('pause-180', {
      'ttffMs': ttff,
      'pausedAtMs': pausedAt,
      'resumeMs': resumed?.$1,
      'nativeResumeMs': native?.resumeMs,
      'endedOrError': after.endedOrError,
      'states': after.states.take(12).toList(),
      'pictureFrozenMs': motion.frozenMs,
      'pictureMovingAtEnd': motion.movingAtEnd,
      'stalls': trace.stalls(from: playAt).count,
      ...trace.stallFields(from: playAt),
      'leaveMs': leave,
    });
  });

  // The phase-5 real torrent (spec 5), only when named: it needs the
  // internet and a public swarm.
  _scenario(
    'torrent-sintel',
    (tester) => _torrentRow(tester, 'torrent-sintel', '1080p'),
    whenAsked: true,
    timeout: const Duration(minutes: 12),
  );
  _scenario(
    'torrent-sintel-again',
    (tester) => _torrentRow(tester, 'torrent-sintel-again', '1080p'),
    whenAsked: true,
    timeout: const Duration(minutes: 12),
  );
  // TorrServer's cache under the suite's seeder (P2 Part 2, Task 20), only
  // when named: the run's seeder must be serving QOE_SEED_HASH.
  _scenario(
    'torrent-cache',
    (tester) => _torrentCacheRow(tester, 'torrent-cache'),
    whenAsked: true,
    timeout: const Duration(minutes: 8),
  );
  _scenario(
    'torrent-sintel-720p',
    (tester) => _torrentRow(tester, 'torrent-sintel-720p', '720p'),
    whenAsked: true,
    timeout: const Duration(minutes: 12),
  );

  // The real-life triggers (spec 7.2; research B 2.2; tool/qoe/triggers.md),
  // only when named: the scenario server runs each one's device steps through
  // the backend run.sh gives it, and a target that can't do one says why,
  // which the row reports as skipped.
  for (final (name, secs) in const [
    ('home', 20),
    ('recents', 20),
    ('screen', 20),
    ('call', 15),
    ('standby', 20),
    ('tv-home', 20),
    ('ios-background', 20),
    ('vm-pause', 30),
    ('minimize', 20),
  ]) {
    _scenario(
      'trigger-$name',
      (t) => _triggerRow(t, name, secs: secs),
      whenAsked: true,
    );
  }
  _scenario(
    'trigger-home-paused',
    (t) => _triggerRow(t, 'home-paused', secs: 20, viewerPause: true),
    whenAsked: true,
  );
  _scenario(
    'trigger-pip',
    (t) => _triggerRow(t, 'pip', secs: 20, pip: true),
    whenAsked: true,
  );
  _scenario(
    'trigger-pip-home',
    (t) => _triggerRow(t, 'pip-home', secs: 20, goesSmall: true),
    whenAsked: true,
  );
  // Doze itself ends a flutter test run (research B, finding 6): its effect,
  // a connection that died while paused, stands in. The server drops the
  // source while the screen is off.
  _scenario(
    'trigger-doze-standin',
    (t) => _triggerRow(
      t,
      'doze-standin',
      secs: 60,
      viewerPause: true,
      playAfter: true,
    ),
    whenAsked: true,
  );
  // The outage-like triggers, judged as the outage rows are. The server drops
  // the source itself for vm-pause-drop and pip-drop.
  for (final (name, secs, after) in const [
    ('airplane', 90, Duration(seconds: 150)),
    ('vm-unplug', 90, Duration(seconds: 150)),
    ('vm-blackhole', 60, Duration(seconds: 120)),
    ('vm-pause-drop', 30, Duration(seconds: 90)),
  ]) {
    _scenario(
      'trigger-$name',
      (t) => _outage(
        t,
        'trigger-$name',
        'hls/master.m3u8',
        cmd: 'trigger',
        secs: secs,
        query: {'name': name},
        after: after,
      ),
      whenAsked: true,
    );
  }
  // A handover is only seen if a connection is read after it: the file at
  // 8 Mbit/s, played two minutes past Wi-Fi's return (research B 2.3).
  _scenario(
    'trigger-handover',
    (t) => _outage(
      t,
      'trigger-handover',
      'prog.mp4',
      cmd: 'trigger',
      secs: 30,
      query: {'name': 'handover'},
      kbps: '8000',
      after: const Duration(seconds: 160),
    ),
    whenAsked: true,
  );
  // PiP for 150 s with the source's server dropped for 90 of them: recovery
  // counts PiP as on screen. Never pumped while the small window is up.
  _scenario(
    'trigger-pip-drop',
    (t) => _triggerRow(
      t,
      'pip-drop',
      secs: 150,
      pip: true,
      outage: true,
      kbps: '30000',
      query: {'drop': '90'},
      after: const Duration(seconds: 40),
    ),
    whenAsked: true,
  );
  // Last of the triggers: away past the minute after which Android freezes a
  // cached app, and back through Recents (research B, finding 2); watched for
  // 100 s after the return, where a starved video or a silent stream shows
  // (finding 12).
  _scenario(
    'trigger-frozen',
    (t) => _triggerRow(
      t,
      'frozen',
      secs: 120,
      after: const Duration(seconds: 100),
    ),
    whenAsked: true,
  );

  // The real-world smoke (spec 7.2), only when named: it needs the internet.
  // One test for every source, each bounded on its own.
  _scenario(
    'smoke',
    _smoke,
    whenAsked: true,
    timeout: const Duration(minutes: 120),
  );

  // P2 Part 1's rows (its spec, section 7). A stream that needs its headers
  // on every request: HLS, DASH, and a playlist known by its content alone.
  _scenario(
    'header-cookie-hls',
    (t) => _headerRow(t, 'header-cookie-hls', 'hls/master.m3u8'),
  );
  _scenario(
    'header-dash',
    (t) => _headerRow(t, 'header-dash', 'dash/manifest.mpd'),
  );
  _scenario(
    'php-playlist',
    (t) => _headerRow(t, 'php-playlist', 'hls/master.php'),
  );
  _scenario(
    'login-hls',
    (t) => _headerRow(
      t,
      'login-hls',
      'hls/master.m3u8',
      headers: const {'Authorization': 'Bearer made-up'},
      setsCookie: false,
    ),
  );
  // Hosts that send a film only as a whole, whatever part they are asked for.
  for (final (name, host) in const [
    ('norange-mp4', {'norange': '1'}),
    ('chunked-mp4', {'chunked': '1'}),
  ]) {
    _scenario(name, (tester) => _wholeRow(tester, name, host));
  }
  // Hosts that play by rules of their own, each played to the end.
  for (final (name, path, host) in const [
    ('onecon-mp4', 'prog.mp4', {'maxconns': '1'}),
    ('etagflip-mp4', 'prog.mp4', {'etagflip': '1'}),
    (
      'burst503-hls',
      'hls/master.m3u8',
      {'errrate': '0.2', 'errstatus': '503', 'errpaths': r'\.ts$'},
    ),
  ]) {
    _scenario(
      name,
      (t) => _hostileRow(t, name, path, host),
      timeout: const Duration(minutes: 12),
    );
  }
  // One part in the middle is gone for good, at every quality: the row that says
  // whether the film goes on behind it.
  _scenario(
    'lostpart-hls',
    (t) => _hostileRow(t, 'lostpart-hls', 'hls/master.m3u8', const {
      'errrate': '1',
      'errstatus': '404',
      'errpaths': r'/v[0-9]*/seg050\.ts$',
    }, lostPart: const Duration(minutes: 5)),
    timeout: const Duration(minutes: 12),
  );
  _scenario('tls13-only', _tlsRow);
  // Only when asked, in a process of its own (matrix.sh): today the app may
  // die at its first torrent.
  _scenario('torrent-8090-taken', _torrentPortRow, whenAsked: true);
  // The local proxy's rows (plan NP-05).
  _proxyRows();
  _hostRows();
  // What a player leaves behind (plan NP-06, Task 35): one file opened, played
  // for three seconds and left, ten times over, and the process's memory after
  // each. The first two warm up. Only when named.
  _scenario('open-close-10', whenAsked: true, (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final after = <int>[];
    for (var i = 0; i < 10; i++) {
      // An address of its own each time: a film store would hand the engine all
      // that the opens before have fetched, and more memory with each.
      final (_, trace, _) = await _open(tester, 'prog.mp4?n=$i');
      await _watch(tester, trace, const Duration(seconds: 3));
      await _leave(tester);
      trace.dispose();
      // The native player goes after its screen, and nothing says when.
      await pumpFor(tester, const Duration(seconds: 3));
      after.add(ProcessInfo.currentRss ~/ (1 << 20));
    }
    _report('open-close-10', {
      'rssAfter2Mb': after[1],
      'rssAfter10Mb': after[9],
      'growthMb': after[9] - after[1],
      'rssAfterMb': after,
    });
  });

  _engineRows();

  // Spec 7.2's UI row, its other half: a Quality pick during a stall reopens
  // the stream, and the event loop must not stop for 100 ms or more. Near
  // the end, as the leave below: it leaves during the stall too.
  _scenario('pick-during-stall', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (playback, trace, ttff) = await _open(tester, 'hls/master.m3u8');
    await _watch(tester, trace, const Duration(seconds: 12));
    await _control(tester, 'stall', {'secs': '150'});
    await _watch(tester, trace, const Duration(seconds: 20));
    final stalledAtPick = playback.value.stalled;
    final pick = await _pickQuality(tester, '480p');
    await _watch(tester, trace, const Duration(seconds: 5));
    final leave = await _leave(tester);
    trace.dispose();
    _report('pick-during-stall', {
      'ttffMs': ttff,
      'stalledAtPick': stalledAtPick,
      'pickBlockMs': pick.blockMs,
      'pickClosedMs': pick.closedMs,
      'pickRetries': pick.retries,
      'leaveMs': leave,
    });
  });

  // Last: on iOS and Ubuntu today, leaving freezes the app for 130 s.
  _scenario('leave-during-stall-hls', (tester) async {
    await _control(tester, 'reset', {'kbps': '30000'});
    final (_, trace, ttff) = await _open(tester, 'hls/master.m3u8');
    await _watch(tester, trace, const Duration(seconds: 6));
    await _control(tester, 'stall', {'secs': '150'});
    await _watch(tester, trace, const Duration(seconds: 20));
    final leave = await _leave(tester);
    trace.dispose();
    _report('leave-during-stall-hls', {
      'ttffMs': ttff,
      'leaveMs': leave,
      'leaveBlockMs': _lastLeaveBlockMs,
    });
  });
}
