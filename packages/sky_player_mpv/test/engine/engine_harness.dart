import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/engine/line_speed.dart';
import 'package:sky_player_mpv/src/engine/memory_share.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../osd_host/inputs.dart';
import '../window/fake_win32_window.dart';
import '../window/windowed_mpv.dart';
import 'fake_clock.dart';
import 'made_up_controls.dart';
import 'made_up_sleep.dart';

/// What an mpv refuses that reads the film again for another quality. Ours plays
/// the old one until the new one is there.
const goesOverAtOnce = {'track-change-ahead': MpvError.optionNotFound};

/// An engine whose every mpv is a fake, on a clock that stands until the test
/// moves it. It keeps what the engine tells.
final class EngineUnderTest {
  EngineUnderTest._(
    this.clock, {
    required this._isQuick,
    required this._platform,
    required this._isWayland,
    this._cacheDir,
    this._setUp,
  });

  /// Runs [body] with an engine whose mpv is up. Afterwards nothing may be left
  /// of it, and nothing may have gone wrong unnoticed.
  ///
  /// On a Mac the engine has no window, so mpv is asked for nothing but what the
  /// film needs. On any other [platform] it has one. It keeps nothing for the
  /// next start of the app, unless it has a [cacheDir]. [isWayland] is for a
  /// Linux whose session is one of Wayland's.
  static void run(
    void Function(EngineUnderTest it) body, {
    required bool isQuick,
    MpvPlatform platform = MpvPlatform.macos,
    bool isWayland = false,
    String? cacheDir,
    void Function(FakeMpvClient fake)? setUp,
  }) => onFakeClock((clock) {
    LineSpeed.shared = LineSpeed();
    final faults = <Object>[];
    final report = FlutterError.onError;
    FlutterError.onError = (details) => faults.add(details.exception);
    try {
      final it = EngineUnderTest._(
        clock,
        isQuick: isQuick,
        platform: platform,
        isWayland: isWayland,
        cacheDir: cacheDir,
        setUp: setUp,
      ).._listen();
      body(it);
      if (!it._isDisposed) it.dispose();
      expect(clock.timers, 0, reason: 'No timer is left.');
      expect(faults, isEmpty);
    } finally {
      FlutterError.onError = report;
    }
  });

  final FakeClock clock;
  final bool _isQuick;
  final MpvPlatform _platform;
  final bool _isWayland;
  final String? _cacheDir;
  final void Function(FakeMpvClient fake)? _setUp;

  /// Every mpv that was started.
  final List<FakeMpvClient> fakes = [];

  /// The one that was started last.
  FakeMpvClient get fake => fakes.last;

  /// The window of each, and that of the last one. None on a Mac.
  final List<WindowedMpv> windows = [];
  WindowedMpv get window => windows.last;

  /// The Windows that the engine asks, if it runs on one.
  final win32 = FakeWin32Window();

  /// The media controls of the desktop, if it runs on Linux.
  late final MadeUpControls controls;

  late final MpvPlayerEngine engine = switch (_platform) {
    MpvPlatform.windows => MpvPlayerEngine.onWindows(
      _config,
      win32: win32,
      keyboard: german,
    ),
    MpvPlatform.linux => MpvPlayerEngine.withControls(
      _config,
      controls: ({required onCommand, required onRaise}) =>
          controls = MadeUpControls(onCommand: onCommand, onRaise: onRaise),
    ),
    MpvPlatform.macos => MpvPlayerEngine(_config),
  };
  late final _config = MpvEngineConfig(
    clientFactory: _start,
    host: MpvHostInfo(
      platform: _platform,
      programFolder: '/app',
      hasNetwork: () async {
        networkQuestions++;
        return isOnline;
      },
      addresses: () async => addresses,
      time: () =>
          DateTime(2026)
              .add(Duration(microseconds: skyMonotonicMicros()) + slept),
      memory: () => memory,
      sleep: ({required appName, required onSleep, required log}) =>
          sleep = MadeUpSleep(onSleep),
      environment: {if (_isWayland) 'WAYLAND_DISPLAY': 'wayland-0'},
      screens: () => screens,
    ),
    cacheDir: _cacheDir,
  );
  bool _isDisposed = false;

  /// Whether the computer has a network, and how often it was asked for that.
  bool isOnline = true;
  int networkQuestions = 0;

  /// Its addresses, and for how long it has slept.
  Set<String> addresses = {'192.0.2.7'};
  Duration slept = Duration.zero;

  /// Who says that it goes to sleep.
  late final MadeUpSleep sleep;

  /// How much memory it has.
  HostMemory? memory;

  /// The computer's screens. Nobody knows of one at first.
  List<HostScreen> screens = const [];

  /// Whether the films have a picture, and not sound alone.
  bool hasPicture = true;

  /// What the engine told, snapshots and events in one row.
  final List<Object> told = [];
  Iterable<PlayerSnapshot> get snapshots => told.whereType<PlayerSnapshot>();
  Iterable<PlayerEvent> get events => told.whereType<PlayerEvent>();
  PlayerSnapshot get current => engine.current;
  PlaybackState get state => current.state;

  /// Where the film is now, in seconds.
  double get position => current.clock.now.inMicroseconds / 1e6;

  /// What the window told, and what the viewer did in it.
  final List<EngineWindowEvent> windowEvents = [];
  final List<OsdInput> inputs = [];

  /// For each mpv that was lost, whether that was silent.
  final List<bool> losses = [];

  /// Until this ends, every mpv that was started since it is here hangs.
  Completer<void>? gate;

  /// The mpv that is at a film, and which of those it was told to open.
  FakeMpvClient? _busy;
  int _film = 0;

  Future<MpvClient> _start(Map<String, String> options) async {
    final fake = FakeMpvClient()
      ..isQuick = _isQuick
      ..refusedOptions = {...goesOverAtOnce}
      ..properties.addAll({
        'mpv-version': 'mpv v0.42.0',
        'ffmpeg-version': 'n9.1',
        'option-info/open-ahead/name': 'open-ahead',
        'pause': false,
        'speed': 1.0,
        'volume': 100.0,
        'core-idle': true,
      });
    fakes.add(fake);
    if (_platform != MpvPlatform.macos) {
      final window = WindowedMpv(client: fake, window: 41 + fakes.length)
        ..size = (1280, 720);
      windows.add(window);
      win32.frames[window.window] = const WindowFrame(
        x: 320,
        y: 156,
        width: 1280,
        height: 720,
      );
    }
    _setUp?.call(fake);
    await gate?.future;
    return fake.factory(options);
  }

  void _listen() {
    var last = PlaybackState.idle;
    engine.snapshots.listen((snapshot) {
      told.add(snapshot);
      if (snapshot.state != last) _checkWindow(snapshot.state);
      last = snapshot.state;
    });
    engine.events.listen(told.add);
    engine.window?.events.listen(windowEvents.add);
    engine.osd?.input.listen(inputs.add);
    engine.playback.onLost = ({required isSilent}) => losses.add(isSilent);
    clock.settle();
  }

  /// The app hears that a film plays only once its window is there.
  void _checkWindow(PlaybackState state) {
    final window = engine.window;
    const plays = {PlaybackState.ready, PlaybackState.ended};
    if (window == null || !plays.contains(state)) return;
    expect(window.isVisible, isTrue, reason: 'The window of what is $state.');
  }

  // What the app does.

  /// Makes a call, and lets everything arrive that comes of it.
  void ask(Future<void> Function(MpvPlayerEngine engine) call) {
    unawaited(call(engine));
    clock.settle();
    // In a pause mpv stands, and at the end of a film.
    final properties = fake.properties;
    if (properties['time-pos'] == null) return;
    final stands =
        properties['pause'] == true || properties['eof-reached'] == true;
    if (stands == properties['core-idle']) return;
    tell((fake) => fake.change('core-idle', stands));
  }

  void open(
    String address, {
    Duration? start,
    bool autoPlay = true,
    bool? isLive,
    BufferBudget budget = BufferBudget.test,
    bool keepPicture = false,
  }) => ask(
    (engine) => engine.open(
      sourceOf(address, isLive: isLive),
      start: start,
      autoPlay: autoPlay,
      budget: budget,
      keepPicture: keepPicture,
    ),
  );

  void seek(double position, {SeekMode mode = SeekMode.exact}) =>
      ask((engine) => engine.seekTo(seconds(position), mode: mode));

  void dispose() {
    _isDisposed = true;
    ask((engine) => engine.dispose());
  }

  // What mpv does.

  /// Has mpv do something, and lets everything arrive.
  void tell(void Function(FakeMpvClient fake) deed) {
    deed(fake);
    clock.settle();
  }

  /// mpv begins with the film it was told to open. It has left the one before.
  void start() => tell((fake) {
    if (identical(_busy, fake)) _leave(MpvEndFileReason.stop);
    _busy = fake;
    _film = _count(fake);
    fake.startFile();
  });

  static int _count(FakeMpvClient fake) =>
      fake.commandNames.where((name) => name == 'loadfile').length;

  /// It loads the file of that film, and begins with it if it hasn't yet.
  void load([Map<String, Object?> facts = const {}]) {
    if (!identical(_busy, fake) || _film != _count(fake)) start();
    tell(
      (fake) => fake
        ..properties.addAll({
          'duration': 600.0,
          'seekable': true,
          'eof-reached': false,
          'paused-for-cache': false,
          'demuxer-cache-state': cacheOf(20),
          'audio-params': const {'samplerate': 48000},
          ...facts,
        })
        ..fileLoaded(),
    );
  }

  /// It shows the first picture, or that of a seek that has landed: at [time].
  /// Then it plays, unless it is paused or has to wait for more.
  void show(double time) => tell((fake) {
    final properties = fake.properties;
    properties['time-pos'] = time;
    properties['core-idle'] =
        properties['pause'] == true || properties['paused-for-cache'] == true;
    if (hasPicture) _windowOf(fake)?.picture();
    fake.playbackRestart();
  });

  /// The app opens a film, and mpv does all that up to the first picture.
  void play(
    String address, {
    double time = 0,
    Duration? start,
    bool? isLive,
    BufferBudget budget = BufferBudget.test,
    Map<String, Object?> facts = const {},
  }) {
    open(address, start: start, isLive: isLive, budget: budget);
    load(facts);
    show(time);
    expect(state, PlaybackState.ready);
  }

  /// It carries out a seek, which lands at [time].
  void land(double time) {
    tell((fake) => fake.emit(const MpvSeek()));
    show(time);
  }

  /// It plays the film to its end, and stands there.
  void playOut() => tell(
    (fake) => fake
      ..properties['time-pos'] = fake.properties['duration']
      ..properties['core-idle'] = true
      ..change('eof-reached', true),
  );

  /// The server of a film that came as a whole answers to a request for a part.
  void answers({required bool sendsPart}) => tell(
    (fake) => fake.emit(
      MpvLogMessage(
        prefix: 'curl',
        level: 'warn',
        text: sendsPart
            ? 'The server sends the file in parts, too'
            : 'The server sends the file only as a whole',
      ),
    ),
  );

  /// It leaves its film.
  void leave(MpvEndFileReason reason, {int error = MpvError.success}) =>
      tell((_) => _leave(reason, error: error));

  void _leave(MpvEndFileReason reason, {int error = MpvError.success}) {
    _busy = null;
    fake
      ..endFile(reason, error: error)
      ..properties.removeWhere((name, _) => !_lasting.contains(name))
      ..properties['core-idle'] = true;
    _windowOf(fake)?.stop();
  }

  WindowedMpv? _windowOf(FakeMpvClient fake) =>
      windows.where((window) => window.client == fake).firstOrNull;

  /// Time passes, and the film plays on if it does.
  void pass(Duration time) {
    const step = Duration(milliseconds: 50);
    for (var left = time; left > Duration.zero; left -= step) {
      final properties = fake.properties;
      if (properties case {
        'time-pos': final double at,
        'speed': final double speed,
        'core-idle': false,
      }) {
        properties['time-pos'] = at + 0.05 * speed;
      }
      clock.pass(step);
    }
  }

  /// What doesn't belong to a film.
  static const _lasting = {
    'mpv-version',
    'ffmpeg-version',
    'option-info/open-ahead/name',
    'pause',
    'speed',
    'volume',
    // Of the window.
    'force-window',
    'fullscreen',
    'window-maximized',
    'window-minimized',
    'window-id',
    'vo-configured',
    'osd-dimensions',
  };
}

Duration seconds(num count) =>
    Duration(microseconds: (count * Duration.microsecondsPerSecond).round());

/// A film on a server.
RemoteSource sourceOf(String address, {bool? isLive}) {
  final uri = Uri.parse(address);
  return RemoteSource(
    uri: uri,
    mediaType: inferMediaType(uri: uri),
    isLiveHint: isLive,
  );
}

/// A film that can go nowhere: mpv says so, and holds nothing of it.
const nowhere = {'seekable': false, 'demuxer-cache-state': <String, Object?>{}};

/// What `demuxer-cache-state` says when the film is there from [start] to [end].
Map<String, Object?> cacheOf(
  double end, {
  double start = 0,
  bool idle = false,
  bool eof = false,
}) => {
  'cache-end': end,
  'seekable-ranges': [
    {'start': start, 'end': end},
  ],
  'idle': idle,
  'eof': eof,
};
