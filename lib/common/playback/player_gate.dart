import 'dart:async' show FutureOr, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'player_gate.g.dart';

/// The app's one [PlayerGate].
@Riverpod(keepAlive: true)
PlayerGate playerGate(Ref ref) => PlayerGate(ref);

/// How the log names a play that is refused: the page that asked, `by`, and
/// `what` it asked for, as in "Title page: ignored a pick while a player opens".
///
/// It names no title and no source, whose address can hold a key.
typedef PlayName = ({String by, String what});

/// Opens the player, for every page that plays something: the one caller of
/// `AppNavigator.openPlayer` in `lib/common` and `lib/features` (plan 4A, Task
/// 4A-4; R6 and 4A-R9).
///
/// ## One player at a time
///
/// A second player is a second engine, which a TV stick may not survive
/// (1E Rulings 46 and 61). So a play opens nothing while the player is up
/// (`playerUpProvider`), one that is leaving included, or while another launch
/// opens: from its press until its player is up. The gate is one object for the
/// app, so this holds whatever pages ask, two pages of one title among them.
///
/// It is asked at the press, and again after every wait, right before the
/// player opens: a player that did not come through the gate, a device suite's
/// say, may be up by then. A refusal is said in the log, so a report shows how
/// the play was made ([PlayName]).
///
/// ## A page that goes cancels its launch
///
/// A play is given its page's scope, and opens under a child of it. When the
/// page goes, a launch that still waits opens nothing, and holds no other page
/// back.
///
/// ## Nothing of a play is kept
///
/// The gate hears the player-up signal, which lives as long as the app, only
/// from the push until the player is up, the page has gone, or the player has
/// closed, whichever comes first. A push's future completes only when its route
/// is popped, and a `go`, as a warm link while the player is up makes, removes
/// the player and the page with no pop: a listener left for that completion
/// would hold the gone page, its title and every episode, for the rest of the
/// session (plan 2J's final review, M2).
final class PlayerGate {
  PlayerGate(this._ref);

  /// Read at each call, and never watched: a gate built again would have
  /// forgotten the launch that opens.
  final Ref _ref;

  /// The last launch's own scope, a child of its page's. The launch opens until
  /// this is cancelled: by its player coming up, by its page going, or by its
  /// end.
  CallScope? _opening;

  /// Whether [play] may open the player now: none is up, and none opens. A
  /// refusal is said in the log.
  ///
  /// It is for a page that asks for something before it plays, a source or a
  /// file, so that it asks for nothing under a player. [open] asks it too.
  bool mayOpen(PlayName play) {
    if (_playerIsUp(play)) return false;
    if (_opening?.isCancelled ?? true) return true;
    talker.info('${play.by}: ignored ${play.what} while a player opens');
    return false;
  }

  /// Opens the player on the launch [prepare] gives, unless a player is up or
  /// opens: at once, within the press, when it gives one without a wait, and
  /// not at all when it gives none. [page] is the scope of the page that asks,
  /// cancelled when the page goes.
  ///
  /// A [prepare] that goes on after a wait asks `mayGoOn` first: it is false
  /// once the page has gone, or a player has come up, which it says in the log.
  /// After the last wait the gate asks by itself.
  ///
  /// It completes when the player is popped, or at once when it opens none. After a
  /// `go` that removes the player it never does: whoever has to know of that too
  /// follows `playerUpProvider`.
  Future<void> open(
    PlayName play, {
    required CallScope page,
    required FutureOr<PlayerLaunch?> Function(bool Function() mayGoOn) prepare,
  }) async {
    if (!mayOpen(play)) return;
    final opening = _opening = CallScope(parent: page);
    bool mayGoOn() => !opening.isCancelled && !_playerIsUp(play);
    final up = _ref.read(playerUpProvider);
    void heard() {
      if (up.value) opening.cancel();
    }

    unawaited(opening.whenCancelled.then((_) => up.removeListener(heard)));
    try {
      final prepared = prepare(mayGoOn);
      final launch = prepared is Future<PlayerLaunch?>
          ? await prepared
          : prepared;
      if (launch == null || !mayGoOn()) return;
      // Heard only from here on: a player that came up and went during the wait
      // was another's, and ended no wait of this launch.
      up.addListener(heard);
      await _ref.read(appNavigatorProvider).openPlayer(launch);
    } finally {
      opening.cancel();
    }
  }

  /// Whether the player is up, for which [play] is refused, and said in the
  /// log.
  bool _playerIsUp(PlayName play) {
    if (!_ref.read(playerUpProvider).value) return false;
    talker.info('${play.by}: ignored ${play.what} while the player is up');
    return true;
  }
}
