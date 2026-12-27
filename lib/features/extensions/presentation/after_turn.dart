import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/scheduler.dart' show SchedulerBinding;

/// Calls [told] once a page that takes the place of one that has just gone would
/// stand, for whoever has to know whether the person left.
///
/// A window that turns takes no page away from anybody. From one pane to two the
/// new page is there in the frame in which the old one goes. From two to one the
/// old one goes with its pane, and only then the router opens the page over the
/// list: one frame later.
void afterTurn(VoidCallback told) {
  final scheduler = SchedulerBinding.instance;
  unawaited(
    // The frame that is being made, and the one after it.
    scheduler.endOfFrame.then((_) => scheduler.endOfFrame).then((_) => told()),
  );
}
