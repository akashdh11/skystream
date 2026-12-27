/// The torrent server, while a player plays from it.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/models/torrent_status.dart';
import '../../../core/services/torrent_service.dart' show TorrentHold;
import '../data/torrent_service_provider.dart';
import '../domain/stream_resolver.dart' show ProviderReader;
import '../domain/torrent_files.dart' show TorrentFile;

/// How far the torrent is, which of its files plays, and this player's hold on
/// the server. Tells its listeners at each answer of the server.
class TorrentWatch extends ChangeNotifier {
  TorrentWatch({
    required ProviderReader read,
    this.every = const Duration(seconds: 3),
  }) : _read = read;

  final ProviderReader _read;
  final Duration every;

  /// This session's hold on the torrent server, taken at its first torrent
  /// and let go in [dispose]: the server stops when its last holder lets go
  /// (an external player may still hold it).
  Future<TorrentHold>? _hold;
  bool get started => _hold != null;

  /// Live torrent statistics, polled only while a torrent is actually playing.
  TorrentStatus? get status => _status;
  TorrentStatus? _status;
  Timer? _poll;

  /// Guards against a slow poll overlapping the next tick, which would queue
  /// requests against the torrent server rather than skipping a beat.
  bool _polling = false;

  /// The files the viewer picked out of a torrent, by the address the server
  /// gives them at. Each took the place of its torrent in the list of sources,
  /// and only that row is a file: the others are opened as what they are.
  final Map<String, TorrentFile> _picked = {};

  /// The picked file that is at [url], or null.
  TorrentFile? pickedAt(String? url) => _picked[url];

  /// The viewer picked [file], which the server gives at [url].
  void picked(TorrentFile file, {required String url}) => _picked[url] = file;

  /// A torrent is about to be prepared: not the last one's numbers until the
  /// server has said something of this one, which can take three seconds.
  void forgetStatus() => _status = null;

  /// Holds the server and asks it how the torrent is doing, every [every].
  ///
  /// The status is only meaningful while the engine is seeding, so polling
  /// starts with playback rather than with the screen, and stops with it.
  void start() {
    if (_poll != null) return;
    final torrents = _read(torrentServiceProvider);
    // Held before an external player's hold goes, so the server isn't
    // stopped and started again between the two.
    _hold ??= torrents.hold('player')
      ..then((_) => torrents.releaseExternal()).ignore();
    _poll = Timer.periodic(every, (_) => _ask());
  }

  Future<void> _ask() async {
    if (_polling) return;
    _polling = true;
    try {
      final status = await _read(torrentServiceProvider).getCurrentStatus();
      // Stopped meanwhile: the answer is about a torrent that has gone.
      if (_poll == null) return;
      _status = status;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('Torrent status poll failed: $e');
    } finally {
      _polling = false;
    }
  }

  void stop() {
    _poll?.cancel();
    _poll = null;
  }

  /// The picked torrent files, and the pack they came from, belonged to the
  /// finished episode. Left standing, a direct-HTTP next episode still
  /// offers a file picker built from the old pack - and picking from it
  /// overwrites a perfectly good candidate with the old torrent's URL.
  /// The hold deliberately survives: [dispose] still has to let go of it.
  void clearForNewEpisode() {
    stop();
    _picked.clear();
    _status = null;
  }

  /// The torrent server seeds in the background: this session's hold goes, and
  /// the server stops when no one else holds it.
  @override
  void dispose() {
    stop();
    final hold = _hold;
    if (hold != null) {
      unawaited(hold.then(_read(torrentServiceProvider).release));
    }
    super.dispose();
  }
}
