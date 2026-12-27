/// What one player tells the QoE log: each open, each stall, each seek.
library;

import 'dart:async';
import 'dart:io' show ProcessInfo;
import 'dart:ui' show AppLifecycleState;

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:sky_core/sky_core.dart';

import '../domain/hls_video_length.dart' show looksLikeHls;
import '../domain/playback_value.dart';
import '../domain/qoe_log.dart';
import '../domain/stream_resolver.dart'
    show isFilePath, isLiveSource, isTorrentSource;

/// Records what happens to one player in [log], each change once.
class PlayerQoe {
  PlayerQoe(this.log);

  final QoeLog log;

  // What [observe] and [positionChanged] last saw, so they record edges rather
  // than reports.
  bool _stalled = false;
  bool _tracksKnown = false;
  String? _audio;
  String? _subtitle;
  Duration? _seekTarget;
  int _seekRequests = 0;
  Duration _position = Duration.zero;

  /// The source that opened last.
  int? _index;

  /// Where the open [opened] last recorded started: its first frame's motion
  /// counts from there.
  int get startAtMs => _startAtMs;
  int _startAtMs = 0;

  /// The first picture belongs at [place], which was found after the open.
  void startsAt(Duration place) => _startAtMs = place.inMilliseconds;

  // What the log last recorded of the app's lifecycle and the network, so each
  // is recorded once per change.
  AppLifecycleState? _lifecycle;
  List<String>? _network;
  Timer? _memory;

  /// Samples resident memory every 10 s, until [dispose], where the log is
  /// written ([QoeLog.writeToAppLog]). Nobody reads it elsewhere, and in half an
  /// hour the samples would have pushed out all else that the log keeps.
  void startMemoryTimer() {
    if (!QoeLog.writeToAppLog) return;
    _memory = Timer.periodic(
      const Duration(seconds: 10),
      (_) => log.memory(ProcessInfo.currentRss ~/ (1 << 20)),
    );
  }

  /// Records the open of [stream] at [index], and whether it is a reopen of
  /// the same source or a move to another. [autoPlay] false for one opened
  /// paused, [ahead] for one whose links were there before anybody wanted them,
  /// [preloaded] for one that the engine was told to get ready.
  void opened(
    int index,
    StreamResult stream,
    Duration startAt,
    String reason, {
    required MultimediaItem item,
    required bool torrentFile,
    bool keptPicture = false,
    bool autoPlay = true,
    bool ahead = false,
    bool preloaded = false,
  }) {
    final previous = _index;
    _index = index;
    _startAtMs = startAt.inMilliseconds;
    _tracksKnown = false;
    log.open(
      sourceIndex: index,
      kind: _kindOf(stream, item, torrentFile: torrentFile),
      url: stream.url,
      startAtMs: startAt.inMilliseconds,
      reason: reason,
      keptPicture: keptPicture,
      autoPlay: autoPlay,
      ahead: ahead,
      preloaded: preloaded,
    );
    if (reason == 'first') return;
    if (previous != null && previous != index) {
      log.failover(from: previous, to: index, reason: reason);
    } else {
      log.reopen(
        reason: reason,
        positionMs: startAt.inMilliseconds,
        keptPicture: keptPicture,
      );
    }
  }

  /// What kind of media [stream] is. [torrentFile] is whether it is a file the
  /// viewer picked out of a torrent, which the server hands out over http.
  static String _kindOf(
    StreamResult stream,
    MultimediaItem item, {
    required bool torrentFile,
  }) {
    final url = stream.url;
    if (isTorrentSource(stream) || torrentFile) return 'torrent';
    if (isFilePath(url)) return 'local';
    if (isLiveSource(item, url)) return 'live';
    final uri = Uri.tryParse(url);
    if (uri != null && looksLikeHls(uri)) return 'hls';
    if (uri != null && uri.path.toLowerCase().endsWith('.mpd')) return 'dash';
    return 'file';
  }

  /// Records stalls and track changes as they begin and end.
  void observe(PlaybackValue value) {
    if (value.stalled != _stalled) {
      _stalled = value.stalled;
      if (_stalled) {
        log.stall(value.position.inMilliseconds);
      } else {
        log.stallEnd();
      }
    }
    final audio = value.activeAudioId;
    final subtitle = value.activeTextId;
    if (_tracksKnown) {
      if (audio != _audio) log.track(kind: 'audio', id: _trackId(audio));
      if (subtitle != _subtitle) {
        log.track(kind: 'subtitle', id: _trackId(subtitle));
      }
    }
    _audio = audio;
    _subtitle = subtitle;
    _tracksKnown = _tracksKnown || audio != null;
  }

  /// A track's id in the log: a number where it is one, and -1 is off.
  static Object _trackId(String? id) =>
      id == null ? -1 : int.tryParse(id) ?? id;

  /// Records a seek when one is asked for, and when it has landed. An engine
  /// names its target as its position at once, and hasn't [arrived] until it
  /// plays or stands there. [seeks] is how many have been asked for; one more to
  /// where it is going already, only more exactly, is still the same.
  void positionChanged(
    Duration position, {
    required int seeks,
    required bool arrived,
  }) {
    if (seeks != _seekRequests) {
      _seekRequests = seeks;
      if (position == _seekTarget) return;
      _seekTarget = position;
      log.seek(fromMs: _position.inMilliseconds, toMs: position.inMilliseconds);
    } else if (arrived && _seekTarget != null) {
      _seekTarget = null;
      log.seekDone();
    }
    _position = position;
  }

  /// Records the app coming and going, once per change: the binding hands its
  /// observers repeats too.
  void lifecycle(AppLifecycleState state) {
    if (state == _lifecycle) return;
    _lifecycle = state;
    log.lifecycle(state.name);
  }

  /// Records the network [results] describe, unless it is the one recorded
  /// last: connectivity_plus repeats itself, and lists links in any order.
  void network(List<ConnectivityResult> results, {required bool online}) {
    final kinds = [for (final result in results) result.name]..sort();
    if (listEquals(kinds, _network)) return;
    _network = kinds;
    log.network(online: online, kinds: kinds);
  }

  void dispose() => _memory?.cancel();
}
