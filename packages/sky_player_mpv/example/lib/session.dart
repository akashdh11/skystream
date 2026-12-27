import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'behind_player.dart';
import 'two_windows.dart';
import 'words.dart';

/// What a line of the log is.
enum LogKind {
  /// Something was asked of the engine.
  call,

  /// What came back, for the calls that answer something.
  answer,

  /// A call that failed: the engine can't do it, or is disposed.
  refused,

  /// The engine's state changed.
  state,

  /// The engine, or its window, told of something.
  event,
  window,

  /// This app did something of its own, or couldn't.
  app,
}

/// The engine on trial. All that is asked of it goes through [call], and all it
/// says arrives here, so [log] reads as the protocol of the session.
final class PlayerSession extends ChangeNotifier {
  PlayerSession(this._create, {this.appWindow}) : _engine = _create() {
    _listen();
  }

  /// The window this app is drawn in, where the player has one of its own.
  final AppWindow? appWindow;

  static const logLength = 200;

  final PlayerEngineFactory _create;

  /// To read from. What is asked of it goes through [call].
  PlayerEngine get engine => _engine;
  PlayerEngine _engine;

  /// Counts the engines. The controls start anew with each.
  int get engineNumber => _engineNumber;
  int _engineNumber = 1;

  bool get isEngineDisposed => _isEngineDisposed;
  bool _isEngineDisposed = false;

  late List<StreamSubscription<Object>> _subscriptions;

  void _listen() {
    _snapshot = engine.current;
    _capabilities = engine.capabilities;
    _subscriptions = [
      engine.snapshots.listen(_onSnapshot),
      engine.events.listen(_onEvent),
      ?engine.window?.events.listen(_onWindowEvent),
    ];
  }

  void _stopListening() {
    readStats(false);
    if (_windows case final windows?) unawaited(windows.leave());
    _windows = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  // What is asked.

  /// Whether the controls for what the engine can't do are on as well.
  bool get asksAnyway => _asksAnyway;
  bool _asksAnyway = false;

  void askAnyway(bool on) {
    _asksAnyway = on;
    notifyListeners();
  }

  /// Whether a control is on that needs [capability].
  bool can(bool capability) => asksAnyway || capability && !isEngineDisposed;

  /// Asks the engine for something. [what] is how the log names it: a call of
  /// the port with what it is given, and nothing secret in it. [answer] puts what
  /// comes back into words. A [quiet] call is written down only if it fails.
  ///
  /// Null when it failed.
  Future<T?> call<T>(
    String what,
    Future<T> Function(PlayerEngine engine) ask, {
    String Function(T answer)? answer,
    bool quiet = false,
  }) async {
    if (!quiet) _write(LogKind.call, what);
    final name = what.split('(').first;
    try {
      final result = await ask(engine);
      if (answer != null && !quiet) {
        _write(LogKind.answer, '$name: ${answer(result)}');
      }
      return result;
    } on Object catch (error) {
      // An engine refuses with an Error, not with an Exception (rules 7 and 12).
      _write(LogKind.refused, '$name: ${_withoutSecrets('$error')}');
      return null;
    }
  }

  /// Runs [ask]. If something typed is wrong, the log says what.
  void orNote(void Function() ask) {
    try {
      ask();
    } on FormatException catch (error) {
      note(error.message);
    }
  }

  /// Opens [source]. The log counts its time from here.
  Future<void> open(
    PlaybackSource source, {
    required Duration? start,
    required bool autoPlay,
    required BufferBudget budget,
    required TrackPreferences preferences,
  }) {
    _openedAt = _stateSince = skyMonotonicMicros();
    _failure = null;
    _decoders.clear();
    _opened = nameOf(source);
    final how = [
      _opened,
      if (start != null) 'from ${time(start)}',
      if (!autoPlay) 'paused',
      'buffer ${budget.maxBuffer.inSeconds} s',
      if (preferences != const TrackPreferences())
        describePreferences(preferences),
    ];
    return call(
      'open(${how.join(', ')})',
      (engine) => engine.open(
        source,
        start: start,
        autoPlay: autoPlay,
        budget: budget,
        preferences: preferences,
      ),
    );
  }

  /// Puts the player's window in the place of the app's, for the films opened
  /// from now on, until the viewer closes it.
  ///
  /// False when that has ended before it began.
  Future<bool> takeAppsPlace() async {
    final windows = _windows ??= TwoWindows(
      appWindow!,
      engine,
      system: Platform.isWindows
          ? WindowSystem.windows
          : Platform.environment['WAYLAND_DISPLAY']?.isNotEmpty ?? false
          ? WindowSystem.wayland
          : WindowSystem.x11,
      onError: (error) => note("The app's window: $error"),
    );
    if (WidgetsBinding.instance case final BehindPlayer binding) {
      binding.isBehindPlayer = () => windows.isAppAway;
    }
    note("The player's window takes the place of the app's");
    return windows.begin(title: 'sky_player_mpv');
  }

  TwoWindows? _windows;

  /// [source] as the log may name it. From now on its headers and keys stay out
  /// of what the engine says, too.
  String nameOf(PlaybackSource source) {
    if (source case RemoteSource(:final headers, :final clearKeys)) {
      _secrets.addAll(
        [
          ...headers.values,
          ...clearKeys.keys,
          ...clearKeys.values,
          // A shorter one hides nothing, and may be a part of any word.
        ].where((secret) => secret.length > 3),
      );
    }
    return describeSource(source);
  }

  final _secrets = <String>{};

  /// [text] of the engine without them. They go before its addresses do: one can
  /// be an address itself. The longest goes first: one can be a part of another.
  String _withoutSecrets(String text) => withoutAddresses(
    (_secrets.toList()..sort((a, b) => b.length - a.length)).fold(
      text,
      (text, secret) => text.replaceAll(secret, '…'),
    ),
  );

  Future<void> disposeEngine() {
    _isEngineDisposed = true;
    readStats(false);
    return call('dispose()', (engine) => engine.dispose());
  }

  /// Puts a new engine in the place of this one.
  Future<void> startAnew() async {
    final old = engine;
    if (!isEngineDisposed) await disposeEngine();
    // A second click can have been faster.
    if (engine != old) return;
    _stopListening();
    try {
      _engine = _create();
    } on Object catch (error) {
      return note('There is no new engine: ${_withoutSecrets('$error')}');
    }
    _engineNumber++;
    _isEngineDisposed = false;
    _failure = null;
    _decoders.clear();
    _opened = null;
    _listen();
    note('Engine $engineNumber');
  }

  /// Whether [stats] are read, once a second.
  bool get readsStats => _statsTimer != null;
  Timer? _statsTimer;

  PlaybackStats? get stats => _stats;
  PlaybackStats? _stats;

  void readStats(bool on) {
    if (on == readsStats) return;
    _statsTimer?.cancel();
    _statsTimer = null;
    _stats = null;
    if (on) {
      _statsTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_readStats(quiet: true)),
      );
      unawaited(_readStats());
    }
    notifyListeners();
  }

  Future<void> _readStats({bool quiet = false}) async {
    final stats = await call(
      'stats(), once a second',
      (engine) => engine.stats(),
      quiet: quiet,
    );
    // Once is enough to see that it can't.
    if (stats == null) return readStats(false);
    if (!readsStats) return;
    _stats = stats;
    notifyListeners();
  }

  /// Whether the controls are drawn on the engine's picture as well.
  bool get draws => _draws;
  bool _draws = false;

  /// This is where a drawing on `engine.osd` starts and ends. There is none yet:
  /// it comes with the plan's Task 18.
  void draw(bool on) {
    _draws = on;
    notifyListeners();
  }

  // What the engine says.

  late PlayerSnapshot _snapshot;
  int _stateSince = skyMonotonicMicros();
  late EngineCapabilities _capabilities;
  final Map<TrackType, DecoderSelected> _decoders = {};
  String? _opened;
  Failed? _failure;

  /// Why what is open doesn't play, unless the engine has got over it.
  String? get failure => switch (_failure) {
    final failure? => _withoutSecrets(describeEvent(failure)),
    null => null,
  };

  void _onSnapshot(PlayerSnapshot now) {
    final before = _snapshot;
    _snapshot = now;
    if (now.state != before.state) _stateSince = skyMonotonicMicros();
    final failure = _failure;
    if (now.state == PlaybackState.ready && (failure?.recoverable ?? false)) {
      _failure = null;
    }
    // These the port sends at once. The rest changes with every snapshot.
    List<Object> told(PlayerSnapshot it) => [
      it.state,
      it.paused,
      it.volume,
      it.clock.playing,
      it.clock.rate,
    ];
    if (!listEquals(told(before), told(now))) {
      _write(LogKind.state, describeSnapshot(now, before));
    }
    notifyListeners();
  }

  void _onEvent(PlayerEvent event) {
    var words = _withoutSecrets(describeEvent(event));
    switch (event) {
      case Failed():
        _failure = event;
      case DecoderSelected():
        _decoders[event.type] = event;
      case CapabilitiesChanged(:final capabilities):
        final news = describeCapabilities(capabilities, before: _capabilities);
        words = '$words: ${news.replaceAll('\n', ', ')}';
        _capabilities = capabilities;
      default:
    }
    _write(LogKind.event, words);
  }

  void _onWindowEvent(EngineWindowEvent event) {
    _write(LogKind.window, describeWindowEvent(event));
    // The app decides what happens. This one does what a viewer expects.
    if (event is! WindowCloseRequested) return;
    if (_windows case final windows? when windows.takesPlace) {
      note("The app's window comes back");
      unawaited(windows.leave());
    } else {
      unawaited(call('window.hide()', (engine) => engine.window!.hide()));
    }
  }

  // For the screen.

  final _log = Queue<String>();
  int _openedAt = skyMonotonicMicros();

  /// The last [logLength] lines, the newest first: the milliseconds since [open]
  /// was called, a [LogKind], and what happened.
  String get log => _log.join('\n');

  /// Writes down something about this app itself.
  void note(String text) => _write(LogKind.app, text);

  void _write(LogKind kind, String text) {
    final at = (skyMonotonicMicros() - _openedAt) ~/ 1000;
    _log.addFirst('${'$at'.padLeft(7)} ${kind.name.padRight(7)} $text');
    if (_log.length > logLength) _log.removeLast();
    notifyListeners();
  }

  /// Whether something in [state] changes without a snapshot.
  bool get isMoving =>
      !isEngineDisposed && (_snapshot.clock.playing || _isWaiting);

  bool get _isWaiting =>
      _snapshot.state == PlaybackState.opening ||
      _snapshot.state == PlaybackState.buffering;

  /// The state as of now, by name.
  List<(String, String)> state() {
    final open = ('open', _opened ?? 'nothing yet');
    if (isEngineDisposed) return [open, ('state', 'the engine is disposed')];
    final now = engine.current;
    final position = now.clock.now;
    final waits = Duration(microseconds: skyMonotonicMicros() - _stateSince);
    return [
      open,
      (
        'state',
        [
          now.state.name,
          if (now.paused) 'paused',
          if (_isWaiting) 'for ${time(waits)}',
        ].join(', '),
      ),
      ('clock', time(position)),
      ('position', '${time(now.clock.anchor)}, as last told'),
      (
        'duration',
        now.duration == Duration.zero ? 'not known' : time(now.duration),
      ),
      (
        'buffered',
        '${time(now.buffered)}, ${time(now.buffered - position)} ahead',
      ),
      (
        'seekable',
        [
          now.isSeekable ? 'yes' : 'no',
          if ((now.seekableStart, now.seekableEnd) case (
            final start?,
            final end?,
          ))
            '${time(start)} to ${time(end)}',
        ].join(', '),
      ),
      (
        'live',
        [
          now.isLive ? 'yes' : 'no',
          if (now.atLiveEdge) 'at the edge',
          if (now.liveOffset case final offset?) '${time(offset)} behind',
        ].join(', '),
      ),
      (
        'picture',
        switch ((now.videoWidth, now.videoHeight)) {
          (final width?, final height?) => '$width × $height',
          _ => 'none yet',
        },
      ),
      ('volume', percent(now.volume)),
      ('rate', '${now.clock.rate}'),
      (
        'engine',
        [
          engine.capabilities.name,
          if (now.route.isNotEmpty) 'route ${now.route}',
          if (engineNumber > 1) 'number $engineNumber',
        ].join(', '),
      ),
      for (final MapEntry(key: type, value: decoder) in _decoders.entries)
        ('${type.name} decoder', describeDecoder(decoder)),
      if (engine.window case final window?)
        (
          'window',
          [
            window.isVisible ? 'up' : 'hidden',
            if (window.isFullscreen) 'fullscreen',
            if (window.isMaximized) 'maximized',
            window.hasTitleBar ? 'with a title bar' : 'without a title bar',
          ].join(', '),
        ),
      if (stats case final stats?)
        for (final (name, value) in describeStats(stats))
          ('stats: $name', value),
    ];
  }

  /// All that is known, as text to send to somebody.
  String report() => [
    'sky_player_mpv_example on ${Platform.operatingSystem} '
        '(${Platform.operatingSystemVersion})',
    ?failure,
    for (final (name, value) in state()) '$name: $value',
    for (final track in engine.tracks) 'track: ${describeTrack(track)}',
    describeCapabilities(engine.capabilities),
    '',
    'ms since open, newest first',
    log,
  ].join('\n');

  @override
  void notifyListeners() {
    if (!_isClosed) super.notifyListeners();
  }

  /// A call can still be on its way when the app closes.
  bool _isClosed = false;

  @override
  void dispose() {
    _isClosed = true;
    _stopListening();
    if (!isEngineDisposed) unawaited(engine.dispose());
    super.dispose();
  }
}
