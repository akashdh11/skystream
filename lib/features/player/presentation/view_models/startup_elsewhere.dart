/// The way out where this device's engine can't play a link: another maker's
/// player, the one that the viewer has chosen in Settings. Which players are
/// installed isn't known before one is started, so no other is offered.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:sky_core/sky_core.dart';

import '../../../../common/downloads/link_problem.dart' show isProtectedLink;
import '../../../../common/playback/external_call.dart';
import '../../../../common/playback/external_players.dart';
import '../../application/player_notice.dart' show PlayerFailure;
import 'startup_model.dart';

/// A player that takes the link, and what starts it.
typedef Elsewhere = ({StartupPlayer player, ExternalCall call});

/// The row of the link that is worth trying there: the last one that failed of
/// those that aren't dead. [failures] go by the row, in the order in which they
/// came.
///
/// Not one of the [links] whose extension has a hand in every request for it
/// ([StreamResult.interceptorHandle]): elsewhere it would go out without that.
/// Not a protected one: no other player gets what opens it.
/// And none that [endsWithPlayer]: a file that this player's hold on the torrent
/// server gives.
int? rowForElsewhere(
  Map<int, PlayerFailure> failures, {
  required List<StreamResult> links,
  required bool Function(StreamResult link) endsWithPlayer,
}) {
  for (final MapEntry(key: row, value: failure)
      in failures.entries.toList().reversed) {
    final link = links.elementAtOrNull(row);
    if (!StartupModel.othersMayPlay(failure)) continue;
    if (link == null ||
        link.interceptorHandle == null &&
            !isProtectedLink(link) &&
            !endsWithPlayer(link)) {
      return row;
    }
  }
  return null;
}

/// Whether [link] is an address that another program may open. A path may be
/// anything on this device, whoever wrote it: only a copy that the app saved
/// itself goes out.
bool isAddressForElsewhere(String link) => _address.hasMatch(link.trimLeft());

final _address = RegExp(
  '^(https?|rtmps?|rtsp|rtp|mms|ftp)://',
  caseSensitive: false,
);

/// [video] in the player that the settings name with [chosen], on [platform].
/// Null when none is chosen, or that one can't take it here.
///
/// [sent] is what a request for the link goes out with here. What of it the
/// player doesn't get, it may miss.
Elsewhere? elsewhereFor(
  ExternalVideo video, {
  required String? chosen,
  required TargetPlatform platform,
  required Map<String, String> sent,
  StartupRefusal? refused,
}) {
  final player = chosen == null ? null : externalPlayerById(chosen);
  final start = player?.starts[platform];
  if (player == null || start == null) return null;
  final call = externalCallOf(start, video);
  if (call == null) return null;
  final own = {
    for (final MapEntry(key: name, :value) in video.headers.entries)
      name.toLowerCase(): value,
  };
  return (
    player: StartupPlayer(
      id: player.id,
      name: player.name,
      preferred: true,
      goesOn: start.takesPlace || (video.at ?? Duration.zero) == Duration.zero,
      lostHeaders: [
        ...{
          ...headersLostBy(start, video.headers),
          for (final MapEntry(key: name, :value) in sent.entries)
            if (own[name.toLowerCase()] != value) name,
        },
      ],
      refused: refused,
    ),
    call: call,
  );
}
