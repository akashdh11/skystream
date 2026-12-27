/// What one playback session did, in the order it did it: the record the
/// QoE suite reads and the developer option writes to the app log.
///
/// Times are milliseconds since the player screen opened, from a monotonic
/// stopwatch, so a clock change mid-session can't bend them. Addresses are
/// reduced to their host: signed links carry tokens in the path and query, and
/// the app log is exported verbatim with bug reports.
library;

import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Every kind of event the screen records.
enum QoeEventKind {
  open,
  buffer,
  engine,
  firstFrame,
  stall,
  stallEnd,
  seek,
  seekDone,
  track,
  reopen,
  failover,
  error,
  memory,
  end,

  /// Recovery waiting over the picture, and its end (spec 7.1).
  wait,
  waitEnd,

  /// What a recovery check of a source's server found.
  check,

  /// Recovery gave up: the failed screen.
  gaveUp,

  /// A torrent server's start: what it did to the buffer settings.
  torrent,

  /// The app's lifecycle changed: it went away, came back, or lost focus.
  lifecycle,

  /// The device's network changed, as connectivity reports it.
  network,

  /// An error or an end the engine reported while the next media was being
  /// handed over: the previous media's, not acted on.
  lateEngine,

  /// The decoder an engine chose, for the picture or for the sound.
  decoder,
}

/// One event: what happened, when, and what it carries.
@immutable
class QoeEvent {
  const QoeEvent(this.kind, this.atMs, this.fields);

  final QoeEventKind kind;
  final int atMs;
  final Map<String, Object?> fields;

  Map<String, Object?> toJson() => <String, Object?>{
    'event': kind.name,
    'atMs': atMs,
    ...fields,
  };
}

/// The log of one player screen.
class QoeLog {
  QoeLog({int Function()? nowMs, void Function(String line)? sink})
    : _sink = sink {
    if (nowMs != null) {
      _nowMs = nowMs;
    } else {
      final watch = Stopwatch()..start();
      _nowMs = () => watch.elapsedMilliseconds;
    }
    latest = this;
  }

  /// Whether events also go to the app log, as one `QOE {json}` line each.
  /// Set by the developer option, and read on every event.
  static bool writeToAppLog = false;

  /// The newest log, for the device suite: it runs in the app's process and
  /// reads the session the screen it opened recorded.
  @visibleForTesting
  static QoeLog? latest;

  /// How many events a session keeps. A long session drops its oldest; the
  /// suite's scenarios stay far below this.
  static const int capacity = 200;

  late final int Function() _nowMs;
  final void Function(String line)? _sink;
  final Queue<QoeEvent> _events = Queue<QoeEvent>();

  int? _engineAt;
  int? _waitAt;
  int _waits = 0;
  int _waitedMs = 0;
  int? _firstFrameAt;
  int? _stallAt;
  int? _seekAt;
  int _stalls = 0;
  int _stalledMs = 0;

  List<QoeEvent> get events => List<QoeEvent>.unmodifiable(_events);

  /// The host of [url], or empty when it has none. The path of a file on another
  /// machine has one too, for [Uri], but that is the viewer's own.
  static String hostOf(String url) =>
      url.startsWith(r'\\') ? '' : Uri.tryParse(url)?.host ?? '';

  /// A media opening. [keptPicture] when the last picture stays on screen
  /// through it (spec 2, *The reopen*): only then is the field written.
  /// [autoPlay] false when it opens paused, waiting for the viewer's play: a
  /// reopen after the viewer paused, during a recovery; only then is that
  /// field written. [ahead] when the links were asked for before anybody
  /// wanted them, and only then.
  void open({
    required int sourceIndex,
    required String kind,
    required String url,
    required int startAtMs,
    required String reason,
    bool keptPicture = false,
    bool autoPlay = true,
    bool ahead = false,
    bool preloaded = false,
    String? fallback,
  }) => _record(QoeEventKind.open, <String, Object?>{
    'sourceIndex': sourceIndex,
    'kind': kind,
    'host': hostOf(url),
    'startAtMs': startAtMs,
    'reason': reason,
    if (keptPicture) 'keptPicture': true,
    if (!autoPlay) 'autoPlay': false,
    if (ahead) 'ahead': true,
    if (preloaded) 'preloaded': true,
    'fallback': ?fallback,
  });

  /// The engine said [state] (`error` or `ended`) while the next media was
  /// being handed over.
  void lateEngine(String state) =>
      _record(QoeEventKind.lateEngine, <String, Object?>{'state': state});

  /// The buffer rule's answer for the media about to open.
  void buffer(Map<String, Object?> plan) => _record(QoeEventKind.buffer, plan);

  /// The engine gets the media now, [via] the app's proxy for that [reason], and
  /// may hold [budgetMb] of it. The first two are written only for that way.
  void engine({String? via, String? reason, int? budgetMb}) {
    _engineAt = _nowMs();
    _record(QoeEventKind.engine, <String, Object?>{
      'via': ?via,
      'reason': ?reason,
      'budgetMb': ?budgetMb,
    }, at: _engineAt);
  }

  /// The first frame showed: the engine's first report of the position
  /// moving, [firstPositionMs] into media opened at [startAtMs].
  ///
  /// `appMs` is the screen's part, from its start to [engine]; `reportMs`
  /// runs from [engine] to this first report, and `engineMs` from [engine]
  /// to the start of motion. The report can come up to a second after the
  /// first picture, so it is late by what has played since,
  /// `firstPositionMs - startAtMs`. With no position, or one short of the
  /// start (an HLS reopen lands on its segment's start), the two are the
  /// same; motion never starts before the engine did.
  void firstFrame({int? firstPositionMs, int startAtMs = 0}) {
    final at = _nowMs();
    _firstFrameAt ??= at;
    final engineAt = _engineAt ?? 0;
    final played = firstPositionMs == null || firstPositionMs < startAtMs
        ? 0
        : firstPositionMs - startAtMs;
    final motionAt = at - played;
    _record(QoeEventKind.firstFrame, <String, Object?>{
      'appMs': engineAt,
      'engineMs': motionAt > engineAt ? motionAt - engineAt : 0,
      'reportMs': at - engineAt,
    }, at: at);
  }

  /// The clock stood still while playback was expected.
  void stall(int positionMs) {
    _stallAt = _nowMs();
    _stalls += 1;
    _record(QoeEventKind.stall, <String, Object?>{
      'positionMs': positionMs,
    }, at: _stallAt);
  }

  void stallEnd() {
    final at = _nowMs();
    final since = _stallAt;
    _stallAt = null;
    final ms = since == null ? 0 : at - since;
    _stalledMs += ms;
    _record(QoeEventKind.stallEnd, <String, Object?>{'ms': ms}, at: at);
  }

  void seek({required int fromMs, required int toMs}) {
    _seekAt = _nowMs();
    _record(QoeEventKind.seek, <String, Object?>{
      'fromMs': fromMs,
      'toMs': toMs,
    }, at: _seekAt);
  }

  void seekDone() {
    final at = _nowMs();
    final since = _seekAt;
    _seekAt = null;
    _record(QoeEventKind.seekDone, <String, Object?>{
      'ms': since == null ? 0 : at - since,
    }, at: at);
  }

  void track({required String kind, required Object id}) =>
      _record(QoeEventKind.track, <String, Object?>{'kind': kind, 'id': id});

  void decoder({
    required String kind,
    required String name,
    required bool hardware,
  }) => _record(QoeEventKind.decoder, <String, Object?>{
    'kind': kind,
    'name': name,
    'hardware': hardware,
  });

  void reopen({
    required String reason,
    required int positionMs,
    bool keptPicture = false,
  }) => _record(QoeEventKind.reopen, <String, Object?>{
    'reason': reason,
    'positionMs': positionMs,
    if (keptPicture) 'keptPicture': true,
  });

  void failover({required int from, required int to, required String reason}) =>
      _record(QoeEventKind.failover, <String, Object?>{
        'from': from,
        'to': to,
        'reason': reason,
      });

  /// Something failed. [sign] is the recovery policy's name for how it was
  /// noticed, when it was.
  void error(String detail, {String? sign, Map<String, Object?>? torrent}) =>
      _record(QoeEventKind.error, <String, Object?>{
        'detail': detail,
        'sign': ?sign,
        'torrent': ?torrent,
      });

  /// Recovery is waiting over the picture: [label] is `reconnecting` or
  /// `waitingForNetwork`. A wait already open is the same wait under another
  /// label: counted once and timed from its start, the switch stamped when
  /// it came.
  void wait({required String label, required int positionMs}) {
    final now = _nowMs();
    if (_waitAt == null) {
      _waitAt = now;
      _waits += 1;
    }
    _record(QoeEventKind.wait, <String, Object?>{
      'label': label,
      'positionMs': positionMs,
    }, at: now);
  }

  /// The wait is over. Nothing when none is open.
  void waitEnd() {
    final since = _waitAt;
    if (since == null) return;
    _waitAt = null;
    final at = _nowMs();
    _waitedMs += at - since;
    _record(QoeEventKind.waitEnd, <String, Object?>{'ms': at - since}, at: at);
  }

  /// What a recovery check found: [kind] is the check's class, with the
  /// server's [status] or the [fault] when there was no answer.
  void check({
    required int sourceIndex,
    required String kind,
    int? status,
    String? fault,
    required int ms,
  }) => _record(QoeEventKind.check, <String, Object?>{
    'sourceIndex': sourceIndex,
    'kind': kind,
    'status': ?status,
    'fault': ?fault,
    'ms': ms,
  });

  /// What the torrent server's start did to its buffer settings (the
  /// service's `TorrentSettings.toJson`), or `serverUp` when it was already
  /// running for an earlier torrent.
  void torrent(Map<String, Object?>? settings) => _record(
    QoeEventKind.torrent,
    settings ?? const <String, Object?>{'settings': 'serverUp'},
  );

  /// Recovery gave up, for [cause]: no source left, or the session cap.
  void gaveUp({required String cause}) =>
      _record(QoeEventKind.gaveUp, <String, Object?>{'cause': cause});

  void memory(int residentMb) =>
      _record(QoeEventKind.memory, <String, Object?>{'residentMb': residentMb});

  /// The app's lifecycle changed to [state], an `AppLifecycleState` name:
  /// `resumed`, `inactive`, `hidden`, `paused` or `detached`.
  void lifecycle(String state) =>
      _record(QoeEventKind.lifecycle, <String, Object?>{'state': state});

  /// The device's network changed: [online], over the connectivity [kinds]
  /// it reports, by name (`wifi`, `mobile`, `ethernet`, `vpn`, `none`, …).
  void network({required bool online, required List<String> kinds}) =>
      _record(QoeEventKind.network, <String, Object?>{
        'online': online,
        'kinds': List<String>.unmodifiable(kinds),
      });

  /// The session's end.
  void end(String why) {
    final at = _nowMs();
    final openStall = _stallAt;
    final stalledMs = _stalledMs + (openStall == null ? 0 : at - openStall);
    final openWait = _waitAt;
    final first = _firstFrameAt;
    _record(QoeEventKind.end, <String, Object?>{
      'why': why,
      'playedMs': first == null ? 0 : at - first,
      'stalls': _stalls,
      'stalledMs': stalledMs,
      if (_waits > 0) 'waits': _waits,
      if (_waits > 0)
        'waitedMs': _waitedMs + (openWait == null ? 0 : at - openWait),
    }, at: at);
  }

  void _record(QoeEventKind kind, Map<String, Object?> fields, {int? at}) {
    final event = QoeEvent(kind, at ?? _nowMs(), fields);
    _events.addLast(event);
    while (_events.length > capacity) {
      _events.removeFirst();
    }
    final sink = _sink;
    if (writeToAppLog && sink != null) {
      sink('QOE ${jsonEncode(event.toJson())}');
    }
  }
}
