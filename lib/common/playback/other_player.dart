/// The other maker's player that a person has chosen for everything they play,
/// and its start: for the title's page and for Library.
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/playback/external_call.dart'
    show ExternalVideo, externalCallOf, headersLostBy;
import 'package:skystream/common/playback/external_players.dart'
    show ExternalPlayer, ExternalStart, externalPlayerById;
import 'package:skystream/common/playback/external_start.dart'
    show ExternalOutcome, externalStarterProvider;
import 'package:skystream/common/playback/external_torrent.dart'
    show externalTorrentProvider;
import 'package:skystream/common/settings/setting_value.dart' show PrefValue;

part 'other_player.g.dart';

/// Another maker's player that a person has chosen, and how it is started on
/// this system.
@immutable
final class OtherPlayer {
  const OtherPlayer(this.player, this.start);

  final ExternalPlayer player;
  final ExternalStart start;

  /// Its name, the same in every language: "VLC".
  String get name => player.name;

  /// Whether it goes on at a place it is given. For one that doesn't, Play says
  /// "Play" and not "Resume": it will start at 0:00.
  bool get takesPlace => start.takesPlace;

  @override
  bool operator ==(Object other) =>
      other is OtherPlayer &&
      identical(other.player, player) &&
      identical(other.start, start);

  @override
  int get hashCode => Object.hash(player, start);
}

/// The player that every play goes to (plan 4E, 4E-R12), or null for the app's
/// own. The settings say which. One that doesn't exist on this system, as after
/// a backup from another one, counts as none.
///
/// It reads that one preference, not the player's settings: those come later,
/// and bring the subtitle accounts' passwords from the system's keychain.
@riverpod
OtherPlayer? otherPlayer(Ref ref) {
  final id = ref.watch(const PrefValue(PrefKeys.playerPreferred).current);
  final player = id == null ? null : externalPlayerById(id);
  final start = player?.starts[defaultTargetPlatform];
  return start == null ? null : OtherPlayer(player!, start);
}

/// What a person is told once a play went to another player, or didn't.
enum OtherPlayerNote {
  /// It isn't installed, so the app's own player plays.
  notInstalled,

  /// It couldn't open the link, so the app's own player plays.
  failed,

  /// It was started, but doesn't send on for certain what the link needs.
  mayNotPlay,

  /// The link is a torrent, which only the app's own player can play here: the
  /// system lets our server answer nobody while another app is in front.
  torrentStays,

  /// The same, for this one torrent: the system doesn't let the app run on behind
  /// another one now.
  torrentRefused,

  /// The same: it has several videos, and only the app's own player can ask which
  /// one is meant.
  torrentUnclear,
}

/// Hears a [note] about [player], for the person.
typedef OtherPlayerTold = void Function(
  OtherPlayerNote note,
  OtherPlayer player,
);

/// Starts another player, for every page that plays something there.
///
/// It lives as long as the app: a page may go while the other player still
/// starts, and what is to be let go then is let go all the same.
@Riverpod(keepAlive: true)
OtherPlayerStart otherPlayerStart(Ref ref) => OtherPlayerStart(ref);

/// The start of [otherPlayerStartProvider].
final class OtherPlayerStart {
  const OtherPlayerStart(this._ref);

  final Ref _ref;

  /// Whether [other] has started with [video]. Else [told] has heard why not.
  ///
  /// The torrent that our own server hands to another player is let go when it
  /// plays anything else than that, which [isServed] says.
  Future<bool> call(
    OtherPlayer other,
    ExternalVideo video,
    OtherPlayerTold told, {
    bool isServed = false,
  }) async {
    final call = externalCallOf(other.start, video);
    final outcome = call == null
        ? ExternalOutcome.failed
        : await _ref.read(externalStarterProvider).start(call);
    if (outcome != ExternalOutcome.started) {
      told(
        outcome == ExternalOutcome.notInstalled
            ? OtherPlayerNote.notInstalled
            : OtherPlayerNote.failed,
        other,
      );
      return false;
    }
    if (headersLostBy(other.start, video.headers).isNotEmpty) {
      told(OtherPlayerNote.mayNotPlay, other);
    }
    // It plays this now, and nobody the torrent before it.
    if (!isServed) unawaited(_ref.read(externalTorrentProvider).release());
    return true;
  }
}
