import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, StreamResult;

part 'external_torrent.g.dart';

/// What became of a torrent that another player was to have
/// ([ExternalTorrent.serve]).
sealed class TorrentAnswer {
  const TorrentAnswer();
}

/// It is ready, and held for that player, which reads it at [address].
final class TorrentServed extends TorrentAnswer {
  const TorrentServed(this.address);

  final Uri address;
}

/// Our own player is to play it, or nobody waits for it any more. Nothing is held.
enum TorrentNotServed implements TorrentAnswer {
  /// The system doesn't let the app run on behind another one now.
  refused,

  /// It has several videos, and their names don't tell which one is wanted. Our
  /// own player asks.
  unclear,

  /// It couldn't be got ready, or [ExternalTorrent.release] or another
  /// [ExternalTorrent.serve] came meanwhile.
  failed,
}

/// Our own torrent server, for a play in another player (plan 4E, 4E-R13): that
/// player reads the film from this app, which has to go on running behind it.
///
/// The app fills it over the player's torrent service
/// (`lib/app/platform/external_torrent_server.dart`). Without that no torrent is
/// served.
abstract interface class ExternalTorrent {
  /// Whether the server answers another app at all while that one is in front:
  /// not where the system puts ours to sleep.
  bool get canServe;

  /// Gets [link], a torrent, ready for another player, or says why it can't have
  /// it.
  ///
  /// Of several videos it is the one that is [episode], or, with none, the film
  /// among its trailers.
  ///
  /// The server is held from before it is asked, in place of the torrent served
  /// before, until [release] or until our own player opens. It lets go by itself
  /// when it isn't served. It may take minutes, and can't be stopped: whoever
  /// gives up calls [release], and what comes after that is dropped.
  Future<TorrentAnswer> serve(StreamResult link, {Episode? episode});

  /// Lets the server go. Nothing happens when nobody holds it.
  Future<void> release();
}

/// The app's one [ExternalTorrent].
@Riverpod(keepAlive: true)
ExternalTorrent externalTorrent(Ref ref) => const _NoServer();

final class _NoServer implements ExternalTorrent {
  const _NoServer();

  @override
  bool get canServe => false;

  @override
  Future<TorrentAnswer> serve(StreamResult link, {Episode? episode}) async =>
      TorrentNotServed.failed;

  @override
  Future<void> release() async {}
}
