import 'dart:async' show Completer;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:sky_core/sky_core.dart' show Episode, StreamResult;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/common/playback/external_torrent.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/player.dart'
    show
        TorrentFile,
        fileToPlay,
        isTorrentSource,
        playableUrlFor,
        torrentServiceProvider;

/// [ExternalTorrent] over the player's torrent service, which counts who holds
/// the server. Our own player lets this hold go as it opens (`TorrentWatch`).
final class ExternalTorrentServer implements ExternalTorrent {
  ExternalTorrentServer(this._ref);

  final Ref _ref;

  /// Moved on by every [serve] and [release]: an answer that comes after another
  /// one began is nobody's.
  int _asked = 0;

  /// Not on an iPhone or iPad: the system takes the server's socket away seconds
  /// after the app is left. Android would freeze the app about 80 seconds after
  /// another one came to the front (Android 16, 23 December 2026), but for the
  /// service with a notification that stands as long as the hold does.
  @override
  bool get canServe => defaultTargetPlatform != TargetPlatform.iOS;

  @override
  Future<TorrentAnswer> serve(StreamResult link, {Episode? episode}) async {
    // An address of our own server's, say, names a torrent it may not have now.
    if (!canServe || !isTorrentSource(link)) return TorrentNotServed.failed;
    final ask = ++_asked;
    var why = TorrentNotServed.failed;
    try {
      final torrents = _ref.read(torrentServiceProvider);
      final isHeld = await torrents.holdExternal();
      if (ask != _asked) return TorrentNotServed.failed;
      if (isHeld) {
        final address = await playableUrlFor(
          read: _ref.read,
          stream: link,
          choose: (videos) async {
            final file = fileToPlay([
              for (final video in videos) TorrentFile.of(video),
            ], episode: episode);
            if (file == null) why = TorrentNotServed.unclear;
            return file?.index;
          },
        );
        if (address != null) await _untilInFront();
        if (ask != _asked) return TorrentNotServed.failed;
        if (address != null && torrents.holdsExternal) {
          return TorrentServed(Uri.parse(address));
        }
        talker.info('Other player: no video of the torrent could be prepared');
      } else {
        why = TorrentNotServed.refused;
        talker.info('Other player: the app may not go on behind it');
      }
    } on Object catch (error) {
      talker.warning(
        'Other player: the torrent server failed (${error.runtimeType})',
      );
    }
    if (ask != _asked) return TorrentNotServed.failed;
    await release();
    return why;
  }

  /// The person may have left the app over the wait. Android opens no player from
  /// behind another app then, and doesn't say so.
  Future<void> _untilInFront() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final front = _ref.read(appLifecycleControllerProvider).foreground;
    if (front.value) return;
    final isBack = Completer<void>();
    void look() {
      if (front.value && !isBack.isCompleted) isBack.complete();
    }

    front.addListener(look);
    await isBack.future;
    front.removeListener(look);
  }

  @override
  Future<void> release() async {
    _asked++;
    try {
      await _ref.read(torrentServiceProvider).releaseExternal();
    } on Object catch (error) {
      // Nobody can help it, and whoever asked goes on without it.
      talker.warning(
        'Other player: the torrent stays held (${error.runtimeType})',
      );
    }
  }
}
