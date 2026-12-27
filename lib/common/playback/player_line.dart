import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'player_line.g.dart';

/// The app's one [PlayerLine].
@Riverpod(keepAlive: true)
PlayerLine playerLine(Ref ref) {
  final line = PlayerLine();
  ref.onDispose(line.dispose);
  return line;
}

/// What the player and the downloads tell each other about the line they share.
///
/// The player asks for it while what it plays runs low, and the downloads rest
/// until it has enough. They answer with [downloadRests]: only once they have
/// rested in vain does the player look for the fault at the film's server.
final class PlayerLine {
  /// For how long [needed] holds after the last [ask].
  static const Duration holds = Duration(minutes: 1);

  final ValueNotifier<bool> _needed = ValueNotifier(false);
  Timer? _ends;

  /// Whether the player needs the line for itself. From the first [ask] until
  /// it [giveBack]s, or until it hasn't asked for a minute.
  ///
  /// It can turn false while the player's page is taken down. So whoever listens
  /// changes no provider and no widget at once, but a moment later.
  ValueListenable<bool> get needed => _needed;

  /// Whether a download rests because of [needed]. The downloads set it: true
  /// once one has stopped reading, false again as the first goes on.
  ///
  /// False just after an [ask] may only mean that they haven't answered yet.
  final ValueNotifier<bool> downloadRests = ValueNotifier(false);

  /// What plays runs low. Said again for as long as it does.
  void ask() {
    _ends?.cancel();
    _ends = Timer(holds, giveBack);
    _tell(needed: true);
  }

  /// What plays has enough, or nothing plays any more.
  void giveBack() {
    _ends?.cancel();
    _ends = null;
    _tell(needed: false);
  }

  void _tell({required bool needed}) {
    if (_needed.value == needed) return;
    talker.info(
      needed
          ? 'Player: what plays runs low, downloads may rest'
          : 'Player: the line is free for downloads again',
    );
    _needed.value = needed;
  }

  void dispose() {
    _ends?.cancel();
    _needed.dispose();
    downloadRests.dispose();
  }
}
