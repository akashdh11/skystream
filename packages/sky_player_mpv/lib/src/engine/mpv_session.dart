import 'dart:async';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'running_mpv.dart';

/// The mpv behind an engine: one at a time. It starts with the session, and
/// another one starts when the engine needs it after that one was lost.
final class MpvSession {
  /// [start] starts an mpv, which then tells the values of [watched].
  MpvSession({
    required this.start,
    required this.watched,
    required this.onStarted,
    required this.onEvent,
    required this.onLost,
    required this.log,
  }) {
    // Whoever needs an mpv hears of a failure.
    (_starting = _begin()).ignore();
  }

  final Future<MpvClient> Function() start;
  final Iterable<String> watched;

  /// An mpv is up. It has the settings of [keep] by then.
  final void Function(RunningMpv mpv) onStarted;

  /// Gets everything mpv tells, in order.
  final void Function(MpvEvent event) onEvent;

  /// This one was lost. Nothing more comes of it.
  final void Function(RunningMpv mpv) onLost;

  /// Gets a line for whoever looks for a fault.
  final void Function(String line) log;

  /// The settings that outlive a film: mpv's properties, each with its value.
  final Map<String, Object> _lasting = {};

  /// The one that is up, or null.
  RunningMpv? get running => _starting == null ? _mpv : null;

  /// The one there is, or null. It is up when its start is over.
  RunningMpv? _mpv;

  /// The start under way, or one that failed and that nobody has asked for yet.
  Future<RunningMpv>? _starting;

  /// Runs for as long as somebody waits for an mpv to come.
  Timer? _patience;

  /// The mpv that runs. Starts one if there is none, and fails with an
  /// [MpvStartException] when that fails.
  Future<RunningMpv> mpv() async {
    if (running case final running?) return running;
    final starting = _starting ??= _begin();
    try {
      return await starting;
    } finally {
      // The next one who asks has it tried again.
      if (identical(_starting, starting)) _starting = null;
    }
  }

  /// Has mpv follow [settings] from now on, and every later mpv as well. It gets
  /// them in their order.
  Future<void> keep(Map<String, Object> settings) async {
    settings.keys.forEach(_lasting.remove);
    _lasting.addAll(settings);
    await running?.follow(_lasting);
  }

  /// Ends mpv, also one that has yet to come. That takes at most the five seconds
  /// its client gives it.
  Future<void> end() async {
    _patience?.cancel();
    await _mpv?.end();
    _mpv = null;
  }

  /// Starts an mpv. One that comes too late, or after the [end], is ended at once.
  Future<RunningMpv> _begin() {
    final isUp = Completer<RunningMpv>();
    final patience = _patience = Timer(
      _longestStart,
      () => isUp.completeError(
        const MpvStartException('The player does not start.'),
      ),
    );
    start().then(
      (client) {
        if (!patience.isActive) return unawaited(client.destroy());
        patience.cancel();
        isUp.complete(_bringUp(client));
      },
      onError: (Object failure, StackTrace stack) {
        if (!patience.isActive) return;
        patience.cancel();
        final isKnown = failure is MpvStartException;
        if (!isKnown) log('mpv did not start: $failure');
        isUp.completeError(isKnown ? failure : _noStart, stack);
      },
    );
    return isUp.future;
  }

  Future<RunningMpv> _bringUp(MpvClient client) async {
    final refused = client.refusedOptions.keys;
    if (refused.where(_needed.contains).firstOrNull case final option?) {
      unawaited(client.destroy());
      throw MpvStartException('The player library refused "$option".');
    }
    if (refused.isNotEmpty) log('mpv has no ${refused.join(', ')}');

    late final RunningMpv mpv;
    mpv = _mpv = RunningMpv(
      client,
      onEvent: onEvent,
      onLost: () {
        final wasUp = running != null;
        _mpv = null;
        if (wasUp) onLost(mpv);
      },
      log: log,
    );
    // What is set meanwhile belongs to it too.
    while (!mpv.isGone && mpv.lacks(_lasting)) {
      await mpv.follow(_lasting);
    }
    if (mpv.isGone) throw _noStart;
    _starting = null;
    onStarted(mpv);
    mpv.observe(watched);
    return mpv;
  }

  static const _noStart = MpvStartException('The player could not start.');

  /// Without these there is no window, or no second film.
  static const _needed = {'force-window', 'idle', 'vo'};

  /// A slow disk and a virus scanner have to fit in.
  static const _longestStart = Duration(seconds: 30);
}
