import 'dart:async';

import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter/widgets.dart';

import '../application/player_controller.dart';

/// Leaves the player whose page [context] is in.
void leavePlayer(BuildContext context, PlayerController controller) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    controller.handBack();
    navigator.pop();
  } else {
    // Nothing is below it, as after a link that led straight into it: Back
    // leaves the app then.
    unawaited(SystemNavigator.pop());
  }
}

/// Closes the player for somebody outside it. What has come up over its page goes
/// first, such as a panel. [leave] is what takes the page itself away, where the
/// film's controls have a way of their own.
void closePlayer(
  BuildContext context,
  PlayerController controller, {
  VoidCallback? leave,
}) {
  if (ModalRoute.of(context) case final page?) {
    // On its way out already: this would take the page below.
    if (!page.isActive) return;
    Navigator.of(context).popUntil((route) => route == page);
  }
  leave == null ? leavePlayer(context, controller) : leave();
}

/// Leaves it for another page of the app, which [open] shows. Not by Back, which
/// may only close what stands over the film.
void leavePlayerFor(
  BuildContext context,
  PlayerController controller,
  VoidCallback open,
) {
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    controller.handBack();
    navigator.pop();
  }
  open();
}
